import '../models/property_models.dart';

/// Ek property aur ek talab kitni milti hain.
class Match {
  final Property property;
  final Requirement requirement;

  /// 0–100. 100 = ilaqa, raqba aur budget teeno andar.
  final int score;
  final bool areaOk, budgetOk, sizeOk;

  /// Pehle bhej chuke? ('' / sent / rejected)
  final String outcome;

  const Match(this.property, this.requirement, this.score,
      {this.areaOk = true, this.budgetOk = true, this.sizeOk = true, this.outcome = ''});

  Match withOutcome(String o) =>
      Match(property, requirement, score, areaOk: areaOk, budgetOk: budgetOk, sizeOk: sizeOk, outcome: o);
}

/// Milane ke usool (sirf hisaab — DB nahi, is liye test aasan):
///  * Sale / rent aur type lazmi ek ho.
///  * Demand budget se 10% tak upar ho to bhi dikhao (mol-bhao), us se upar nahi.
///  * Raqba mange hue se 10% tak kam / zyada chalega.
///  * Ilaqa na mile to bhi dikhao magar kam number par (hijje alag ho sakte hain).
///  * Malik ki apni property usi ko nahi.
class Matcher {
  Matcher._();

  static const slack = 0.10;

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF]+'), '');

  static Match? check(Property p, Requirement r) {
    if (!p.isAvailable || !r.isOpen) return null;
    if (p.purpose != r.purpose) return null;
    if (r.type != 'any' && r.type != p.type) return null;
    if (p.ownerId != null && p.ownerId == r.clientId) return null;
    if (r.beds > 0 && p.beds > 0 && p.beds < r.beds) return null;

    var score = 100;

    var budgetOk = true;
    if (r.budgetMax > 0) {
      if (p.demand <= 0) {
        score -= 15; // demand likhi hi nahi
        budgetOk = false;
      } else if (p.demand > r.budgetMax * (1 + slack)) {
        return null;
      } else if (p.demand > r.budgetMax) {
        score -= 15;
        budgetOk = false;
      }
    }
    if (r.budgetMin > 0 && p.demand > 0 && p.demand < r.budgetMin * (1 - slack)) score -= 10;

    var sizeOk = true;
    if (r.sizeMin > 0 || r.sizeMax > 0) {
      if (p.size <= 0) {
        score -= 15;
        sizeOk = false;
      } else {
        // Sirf ek hindsa likha ("5 marla") = us ke aas paas; sirf kam se kam likha = us se upar sab.
        final lo = r.sizeMin > 0 ? r.sizeMin : r.sizeMax;
        final (have, min) = LandSize.comparable(p.size, p.unit, p.marlaSqft, lo, r.unit, r.marlaSqft);
        if (have < min * (1 - slack) - 1e-9) return null;
        var inside = have >= min - 1e-9;
        if (r.sizeMax > 0) {
          final (h2, max) = LandSize.comparable(p.size, p.unit, p.marlaSqft, r.sizeMax, r.unit, r.marlaSqft);
          if (h2 > max * (1 + slack) + 1e-9) return null;
          inside = inside && h2 <= max + 1e-9;
        }
        if (!inside) {
          score -= 10;
          sizeOk = false;
        }
      }
    }

    var areaOk = true;
    final want = r.areaList.map(_norm).where((e) => e.isNotEmpty).toList();
    if (want.isNotEmpty) {
      final have = [p.area, p.address, p.city, p.title].map(_norm).where((e) => e.isNotEmpty).toList();
      final a = _norm(p.area);
      areaOk = want.any((w) => have.any((h) => h.contains(w)) || (a.length >= 4 && w.contains(a)));
      if (!areaOk) score -= 40;
    }
    return Match(p, r, score, areaOk: areaOk, budgetOk: budgetOk, sizeOk: sizeOk);
  }

  static List<Match> all(Iterable<Property> ps, Iterable<Requirement> rs) {
    final out = <Match>[];
    for (final p in ps) {
      for (final r in rs) {
        final m = check(p, r);
        if (m != null) out.add(m);
      }
    }
    return out..sort((a, b) => b.score.compareTo(a.score));
  }
}
