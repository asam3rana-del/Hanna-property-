import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../models/property_models.dart';
import '../services/audit.dart';
import '../services/matcher.dart';
import '../services/perm.dart';
import '../services/session.dart';
import '../sync/device_tag.dart';
import '../utils/fmt.dart';
import 'gym_db.dart';

GymDb get _db => GymDb.instance;

/// Agla number: P-0001. Do device offline hon to number mil sakte hain — asal pehchan UUID hai.
Future<String> _nextCode(String table, String prefix) async {
  final r = await _db.rows('SELECT code FROM $table WHERE code LIKE ?', ['$prefix-%']);
  var maxN = 0;
  for (final row in r) {
    final n = int.tryParse(mStr(row, 'code').substring(prefix.length + 1)) ?? 0;
    if (n > maxN) maxN = n;
  }
  return '$prefix-${(maxN + 1).toString().padLeft(4, '0')}';
}

String _like(String q) => '%${q.trim().replaceAll('%', '').replaceAll('_', '')}%';

// =============================================================== clients

class ClientRepo {
  ClientRepo._();

  static const _sel = 'SELECT c.*, '
      '(SELECT COUNT(*) FROM properties p WHERE p.owner_id = c.id AND p.deleted = 0) AS property_count, '
      "(SELECT COUNT(*) FROM requirements r WHERE r.client_id = c.id AND r.deleted = 0 AND r.status = 'open') AS open_requirements "
      'FROM clients c WHERE c.deleted = 0';

  static Future<List<Client>> list({String query = '', String role = ''}) async {
    var sql = _sel;
    final args = <Object?>[];
    if (query.trim().isNotEmpty) {
      final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
      sql += ' AND (c.name LIKE ? OR c.code LIKE ? OR c.father_name LIKE ?';
      args.addAll([_like(query), _like(query), _like(query)]);
      if (digits.length >= 3) {
        sql += " OR REPLACE(REPLACE(c.phone, '-', ''), ' ', '') LIKE ? OR REPLACE(REPLACE(c.phone2, '-', ''), ' ', '') LIKE ?";
        args.addAll(['%$digits%', '%$digits%']);
      }
      sql += ')';
    }
    if (role.isNotEmpty) {
      sql += " AND (',' || c.roles || ',') LIKE ?";
      args.add('%,$role,%');
    }
    final r = await _db.rows('$sql ORDER BY c.name COLLATE NOCASE', args);
    return r.map(Client.fromMap).toList();
  }

  static Future<Client?> get(String id) async {
    final r = await _db.rows('$_sel AND c.id = ?', [id]);
    return r.isEmpty ? null : Client.fromMap(r.first);
  }

  /// Isi number wala pehle se? (ek hi banda do dafa na bane)
  static Future<Client?> byPhone(String phone, {String exceptId = ''}) async {
    final want = Fmt.whatsAppDigits(phone);
    if (want.length < 10) return null;
    for (final c in await list()) {
      if (c.id == exceptId) continue;
      if (Fmt.whatsAppDigits(c.phone) == want || Fmt.whatsAppDigits(c.phone2) == want) return c;
    }
    return null;
  }

  static Future<String> save(Client c) async {
    if (c.name.trim().isEmpty) throw ArgumentError('Enter the client name');
    if (c.id.isEmpty) return _db.insert('clients', {...c.toMap(), 'code': await _nextCode('clients', 'C')});
    await _db.update('clients', c.id, c.toMap());
    return c.id;
  }

  /// Role khud lag jata hai (malik chuna => seller, talab likhi => buyer).
  static Future<void> addRole(String id, String role) async {
    final c = await get(id);
    if (c == null || c.roles.contains(role)) return;
    await _db.update('clients', id, {'roles': [...c.roles, role].join(',')});
  }

  static Future<void> delete(String id) async {
    Perm.require(Perm.canDelete, 'delete clients');
    final n = await _db.count('SELECT COUNT(*) FROM deals WHERE deleted = 0 AND (seller_id = ? OR buyer_id = ? OR dealer_id = ?)', [id, id, id]);
    if (n > 0) throw ArgumentError('This client is part of $n deal(s), so the record must stay');
    final p = await _db.count('SELECT COUNT(*) FROM properties WHERE deleted = 0 AND owner_id = ?', [id]);
    if (p > 0) throw ArgumentError('This client owns $p listed property(s). Change the owner first');
    final c = await get(id);
    final reqs = await _db.rows('SELECT id FROM requirements WHERE client_id = ? AND deleted = 0', [id]);
    await _db.atomic((tx) async {
      for (final r in reqs) {
        await tx.update('requirements', mStr(r, 'id'), {'deleted': 1});
      }
      await tx.update('clients', id, {'deleted': 1});
    });
    await Audit.log('client_delete', entity: 'clients', entityId: id, summary: c?.name ?? '');
  }
}

// =============================================================== properties

class PropertyRepo {
  PropertyRepo._();

  static const maxPhotos = 6;

  static const _sel = 'SELECT p.*, c.name AS owner_name, c.phone AS owner_phone, '
      '(SELECT COUNT(*) FROM property_photos f WHERE f.property_id = p.id AND f.deleted = 0) AS photo_count '
      'FROM properties p LEFT JOIN clients c ON c.id = p.owner_id WHERE p.deleted = 0';

  static Future<List<Property>> list({String query = '', String purpose = '', String type = '', String status = '', String ownerId = ''}) async {
    var sql = _sel;
    final args = <Object?>[];
    void eq(String col, String v) {
      if (v.isEmpty) return;
      sql += ' AND p.$col = ?';
      args.add(v);
    }

    eq('purpose', purpose);
    eq('type', type);
    eq('status', status);
    eq('owner_id', ownerId);
    if (query.trim().isNotEmpty) {
      sql += ' AND (p.code LIKE ? OR p.title LIKE ? OR p.area LIKE ? OR p.address LIKE ? OR p.city LIKE ? OR c.name LIKE ?)';
      args.addAll(List.filled(6, _like(query)));
    }
    final r = await _db.rows('$sql ORDER BY p.created_at DESC', args);
    return r.map(Property.fromMap).toList();
  }

  static Future<Property?> get(String id) async {
    final r = await _db.rows('$_sel AND p.id = ?', [id]);
    return r.isEmpty ? null : Property.fromMap(r.first);
  }

  static Future<List<String>> knownAreas() async {
    final r = await _db.rows("SELECT area, COUNT(*) AS n FROM properties WHERE deleted = 0 AND area IS NOT NULL AND area != '' "
        'GROUP BY area COLLATE NOCASE ORDER BY n DESC LIMIT 200');
    return r.map((e) => mStr(e, 'area')).toList();
  }

  static Future<String> save(Property p) async {
    if (p.area.trim().isEmpty) throw ArgumentError('Enter the area / society');
    if (p.size < 0 || p.demand < 0 || p.minPrice < 0) throw ArgumentError('Amounts cannot be negative');
    if (p.minPrice > 0 && p.demand > 0 && p.minPrice > p.demand) throw ArgumentError('Lowest price cannot be more than the demand');
    final map = p.toMap();
    // Staff ko kam se kam qeemat dikhti nahi — us ke save se woh mitni nahi chahiye.
    if (!Perm.canSeeMinPrice) map.remove('min_price');
    String id;
    if (p.id.isEmpty) {
      id = await _db.insert('properties', {...map, 'code': await _nextCode('properties', 'P'), 'status': 'available', 'listed_on': Fmt.todayYmd()});
      await Audit.log('property_add', entity: 'properties', entityId: id, summary: '${p.heading} · ${p.place}', amount: p.demand);
    } else {
      id = p.id;
      final old = await get(id);
      await _db.update('properties', id, map);
      final priceChanged = old != null && old.demand != p.demand;
      await Audit.log('property_edit',
          entity: 'properties',
          entityId: id,
          summary: '${old?.code ?? ''} ${p.heading}${priceChanged ? ' · demand ${Fmt.lakh(old.demand, en: true)} → ${Fmt.lakh(p.demand, en: true)}' : ''}',
          amount: p.demand);
    }
    if (p.ownerId != null) await ClientRepo.addRole(p.ownerId!, p.isRent ? 'landlord' : 'seller');
    return id;
  }

  /// Haath se sirf available / withdrawn. Token / sold / rented saude se lagte hain. Rented wapas khali ho sakti hai.
  static Future<void> setStatus(String id, String status) async {
    if (status != 'available' && status != 'withdrawn') throw ArgumentError('This status is set by a deal');
    final n = await _db.count("SELECT COUNT(*) FROM deals WHERE deleted = 0 AND status = 'open' AND property_id = ?", [id]);
    if (n > 0) throw ArgumentError('This property has an open deal. Complete or cancel the deal first');
    final p = await get(id);
    await _db.update('properties', id, {'status': status});
    await Audit.log('property_status', entity: 'properties', entityId: id, summary: '${p?.code ?? ''}: ${p?.status ?? ''} → $status');
  }

  static Future<void> delete(String id) async {
    Perm.require(Perm.canDelete, 'delete properties');
    final n = await _db.count('SELECT COUNT(*) FROM deals WHERE deleted = 0 AND property_id = ?', [id]);
    if (n > 0) throw ArgumentError('This property has a deal record, so it cannot be deleted. Mark it withdrawn instead');
    final p = await get(id);
    final ph = await _db.rows('SELECT id FROM property_photos WHERE property_id = ? AND deleted = 0', [id]);
    await _db.atomic((tx) async {
      for (final f in ph) {
        await tx.update('property_photos', mStr(f, 'id'), {'deleted': 1, 'data': ''});
      }
      await tx.update('properties', id, {'deleted': 1});
    });
    await Audit.log('property_delete', entity: 'properties', entityId: id, summary: '${p?.code ?? ''} ${p?.heading ?? ''}');
  }

  // ---- tasveerein

  static Future<String?> coverPhoto(String propertyId) async {
    final r = await _db.rows(
        'SELECT data FROM property_photos WHERE property_id = ? AND deleted = 0 ORDER BY sort, created_at LIMIT 1', [propertyId]);
    return r.isEmpty ? null : mStrN(r.first, 'data');
  }

  static Future<List<String>> photoIds(String propertyId) async {
    final r = await _db.rows('SELECT id FROM property_photos WHERE property_id = ? AND deleted = 0 ORDER BY sort, created_at', [propertyId]);
    return r.map((e) => mStr(e, 'id')).toList();
  }

  static Future<String?> photo(String photoId) async {
    final r = await _db.rows('SELECT data FROM property_photos WHERE id = ? AND deleted = 0', [photoId]);
    return r.isEmpty ? null : mStrN(r.first, 'data');
  }

  static Future<void> addPhoto(String propertyId, String b64) async {
    final n = await _db.rows('SELECT COUNT(*) AS n, COALESCE(MAX(sort), 0) AS m FROM property_photos WHERE property_id = ? AND deleted = 0', [propertyId]);
    if (mInt(n.first, 'n') >= maxPhotos) throw ArgumentError('Up to $maxPhotos photos per property');
    await _db.insert('property_photos', {'property_id': propertyId, 'data': b64, 'sort': mInt(n.first, 'm') + 1});
  }

  /// Sirf manager / owner (staff kuch mita nahi sakta).
  static Future<void> removePhoto(String photoId) async {
    Perm.require(Perm.canDelete, 'delete photos');
    await _db.update('property_photos', photoId, {'deleted': 1, 'data': ''});
  }
}

// =============================================================== talab (requirements) + match

class RequirementRepo {
  RequirementRepo._();

  static const _sel = 'SELECT r.*, c.name AS client_name, c.phone AS client_phone FROM requirements r '
      'JOIN clients c ON c.id = r.client_id AND c.deleted = 0 WHERE r.deleted = 0';

  static Future<List<Requirement>> list({String clientId = '', bool openOnly = false}) async {
    var sql = _sel;
    final args = <Object?>[];
    if (clientId.isNotEmpty) {
      sql += ' AND r.client_id = ?';
      args.add(clientId);
    }
    if (openOnly) sql += " AND r.status = 'open'";
    final r = await _db.rows('$sql ORDER BY r.status DESC, r.created_at DESC', args);
    return r.map(Requirement.fromMap).toList();
  }

  static Future<List<Requirement>> followUpsDue() async {
    final r = await _db.rows(
        "$_sel AND r.status = 'open' AND r.follow_up IS NOT NULL AND r.follow_up != '' AND r.follow_up <= ? ORDER BY r.follow_up", [Fmt.todayYmd()]);
    return r.map(Requirement.fromMap).toList();
  }

  static Future<String> save(Requirement r) async {
    if (r.sizeMin > 0 && r.sizeMax > 0 && r.sizeMin > r.sizeMax) throw ArgumentError('Smallest size is more than the largest size');
    if (r.budgetMin > 0 && r.budgetMax > 0 && r.budgetMin > r.budgetMax) throw ArgumentError('Lowest budget is more than the highest budget');
    String id = r.id;
    if (id.isEmpty) {
      id = await _db.insert('requirements', r.toMap());
    } else {
      await _db.update('requirements', id, r.toMap());
    }
    await ClientRepo.addRole(r.clientId, r.purpose == 'rent' ? 'tenant' : 'buyer');
    return id;
  }

  static Future<void> setStatus(String id, String status) => _db.update('requirements', id, {'status': status});
  static Future<void> setFollowUp(String id, String ymd) => _db.update('requirements', id, {'follow_up': ymd});
}

class MatchRepo {
  MatchRepo._();

  /// Naye / behtar pehle; "pasand nahi" wale nahi aate. [propertyId] / [requirementId] / [clientId] se chhaant.
  static Future<List<Match>> find({String propertyId = '', String requirementId = '', String clientId = ''}) async {
    var ps = await PropertyRepo.list(status: 'available');
    if (propertyId.isNotEmpty) ps = ps.where((p) => p.id == propertyId).toList();
    var rs = await RequirementRepo.list(clientId: clientId, openOnly: true);
    if (requirementId.isNotEmpty) rs = rs.where((r) => r.id == requirementId).toList();
    final log = await _db.rows('SELECT requirement_id, property_id, outcome FROM match_log WHERE deleted = 0 ORDER BY updated_at');
    final outcome = {for (final l in log) '${mStr(l, 'requirement_id')}|${mStr(l, 'property_id')}': mStr(l, 'outcome')};
    final out = [
      for (final m in Matcher.all(ps, rs)) m.withOutcome(outcome['${m.requirement.id}|${m.property.id}'] ?? ''),
    ].where((m) => m.outcome != 'rejected').toList();
    // Jo abhi nahi bheje woh upar.
    out.sort((a, b) {
      final x = (a.outcome.isEmpty ? 0 : 1).compareTo(b.outcome.isEmpty ? 0 : 1);
      return x != 0 ? x : b.score.compareTo(a.score);
    });
    return out;
  }

  static Future<void> mark(Match m, String outcome) => _db.insert('match_log', {
        // Har jore ki ek hi line (do device par bhi).
        'id': '${m.requirement.id}_${m.property.id}',
        'requirement_id': m.requirement.id,
        'property_id': m.property.id,
        'outcome': outcome,
        'at': Fmt.todayYmd(),
        'by_user': Session.displayName,
      });
}

// =============================================================== saude (deals)

class DealRepo {
  DealRepo._();

  static String _sum(String where) => "(SELECT COALESCE(SUM(y.amount), 0) FROM payments y WHERE y.deal_id = d.id AND y.deleted = 0 AND y.status = 'active' AND $where)";

  static final String _sel = 'SELECT d.*, s.name AS seller_name, s.phone AS seller_phone, b.name AS buyer_name, b.phone AS buyer_phone, '
      'x.name AS dealer_name, p.code AS p_code, p.type AS p_type, p.title AS p_title, p.area AS p_area, p.address AS p_address, '
      'p.city AS p_city, p.size AS p_size, p.unit AS p_unit, p.marla_sqft AS p_marla, '
      '(SELECT COUNT(*) FROM property_photos f WHERE f.property_id = p.id AND f.deleted = 0) AS p_photos, '
      "${_sum("y.side = 'price' AND y.held != 'returned'")} AS paid, ${_sum("y.side = 'comm_seller'")} AS comm_seller_got, "
      "${_sum("y.side = 'comm_buyer'")} AS comm_buyer_got, ${_sum("y.side = 'dealer'")} AS dealer_paid, "
      "${_sum("y.side = 'price' AND y.held = 'office'")} AS held_amount "
      'FROM deals d LEFT JOIN clients s ON s.id = d.seller_id LEFT JOIN clients b ON b.id = d.buyer_id '
      'LEFT JOIN clients x ON x.id = d.dealer_id LEFT JOIN properties p ON p.id = d.property_id WHERE d.deleted = 0';

  static Future<List<Deal>> list({String status = '', String query = '', String clientId = '', String propertyId = ''}) async {
    Perm.require(Perm.canDeals, 'see deals');
    var sql = _sel;
    final args = <Object?>[];
    if (status.isNotEmpty) {
      sql += ' AND d.status = ?';
      args.add(status);
    }
    if (clientId.isNotEmpty) {
      sql += ' AND (d.seller_id = ? OR d.buyer_id = ? OR d.dealer_id = ?)';
      args.addAll([clientId, clientId, clientId]);
    }
    if (propertyId.isNotEmpty) {
      sql += ' AND d.property_id = ?';
      args.add(propertyId);
    }
    if (query.trim().isNotEmpty) {
      sql += ' AND (d.code LIKE ? OR s.name LIKE ? OR b.name LIKE ? OR p.area LIKE ? OR p.code LIKE ?)';
      args.addAll(List.filled(5, _like(query)));
    }
    final r = await _db.rows('$sql ORDER BY d.deal_date DESC, d.created_at DESC', args);
    return r.map(Deal.fromMap).toList();
  }

  static Future<Deal?> get(String id) async {
    final r = await _db.rows('$_sel AND d.id = ?', [id]);
    return r.isEmpty ? null : Deal.fromMap(r.first);
  }

  static void _validate(Deal d) {
    for (final v in [d.price, d.security, d.commSeller, d.commBuyer, d.dealerShare]) {
      if (!v.isFinite || v < 0) throw ArgumentError('Enter valid amounts');
    }
    if (d.price <= 0) throw ArgumentError(d.isRent ? 'Enter the monthly rent' : 'Enter the agreed price');
    if (d.sellerId.isEmpty) throw ArgumentError('Choose the owner');
    if (d.buyerId.isEmpty) throw ArgumentError(d.isRent ? 'Choose the tenant' : 'Choose the buyer');
    if (d.sellerId == d.buyerId) throw ArgumentError('Owner and buyer cannot be the same person');
    if (d.dealerShare > 0 && d.dealerId == null) throw ArgumentError('Choose the dealer who gets the share');
    if (d.dealerShare > d.commTotal) throw ArgumentError('Dealer share cannot be more than the total commission');
    if (Fmt.parseYmd(d.dealDate) == null) throw ArgumentError('Enter a valid deal date');
    if (d.transferDate.isNotEmpty && d.transferDate.compareTo(d.dealDate) < 0) throw ArgumentError('Transfer date is before the deal date');
  }

  static Map<String, Object?> _terms(Deal d) => {
        'price': d.price,
        'security': d.isRent ? d.security : 0,
        'deal_date': d.dealDate,
        'transfer_date': d.transferDate,
        'comm_seller': d.commSeller,
        'comm_buyer': d.commBuyer,
        'dealer_id': d.dealerId,
        'dealer_share': d.dealerShare,
        'notes': d.notes.trim(),
      };

  /// Naya sauda: property "token" ho jati hai. Ek property par ek waqt mein ek hi khula sauda (transaction mein jaanch).
  static Future<String> create(Deal d) async {
    Perm.require(Perm.canDeals, 'make deals');
    _validate(d);
    final code = await _nextCode('deals', 'D');
    final id = await _db.atomic((tx) async {
      final p = await tx.rows('SELECT status, purpose FROM properties WHERE id = ? AND deleted = 0', [d.propertyId]);
      if (p.isEmpty) throw ArgumentError('Property not found');
      if (mStr(p.first, 'status') != 'available') throw ArgumentError('This property is not available (${mStr(p.first, 'status')})');
      final id = await tx.insert('deals', {
        ..._terms(d),
        'code': code,
        'purpose': mStr(p.first, 'purpose'),
        'property_id': d.propertyId,
        'seller_id': d.sellerId,
        'buyer_id': d.buyerId,
        'requirement_id': d.requirementId,
        'status': 'open',
      });
      await tx.update('properties', d.propertyId, {'status': 'token'});
      return id;
    });
    await ClientRepo.addRole(d.buyerId, d.isRent ? 'tenant' : 'buyer');
    if (d.dealerId != null) await ClientRepo.addRole(d.dealerId!, 'dealer');
    await Audit.log('deal_add', entity: 'deals', entityId: id, summary: code, amount: d.price);
    return id;
  }

  /// Khule saude ki sharten badlo. Mil chuki raqam se kam nahi ho sakti.
  static Future<void> edit(Deal d) async {
    Perm.require(Perm.canDeals, 'edit deals');
    _validate(d);
    final old = await get(d.id);
    if (old == null) throw ArgumentError('Deal not found');
    if (!old.isOpen) throw ArgumentError('Only an open deal can be changed');
    if (d.total < old.paid - 0.5) throw ArgumentError('${Fmt.money(old.paid)} is already paid — the total cannot be less');
    if (d.commSeller < old.commSellerGot - 0.5 || d.commBuyer < old.commBuyerGot - 0.5) {
      throw ArgumentError('Commission cannot be less than what is already received');
    }
    if (d.dealerShare < old.dealerPaid - 0.5) throw ArgumentError('Dealer share cannot be less than what is already paid');
    if (old.dealerPaid > 0.5 && d.dealerId != old.dealerId) throw ArgumentError('This dealer has already been paid');
    await _db.update('deals', d.id, _terms(d));
    if (d.dealerId != null) await ClientRepo.addRole(d.dealerId!, 'dealer');
    final ch = [
      if (old.price != d.price) 'price ${Fmt.lakh(old.price, en: true)} → ${Fmt.lakh(d.price, en: true)}',
      if (old.commTotal != d.commTotal) 'commission ${Fmt.number(old.commTotal)} → ${Fmt.number(d.commTotal)}',
      if (old.dealerShare != d.dealerShare) 'dealer ${Fmt.number(old.dealerShare)} → ${Fmt.number(d.dealerShare)}',
      if (old.transferDate != d.transferDate) 'transfer ${old.transferDate} → ${d.transferDate}',
    ];
    await Audit.log('deal_edit', entity: 'deals', entityId: d.id, summary: '${old.code}${ch.isEmpty ? '' : ' · ${ch.join(', ')}'}', amount: d.price);
  }

  /// Sauda mukammal: property sold / rented, aur us khareedar ki talab band. Amanat pehle malik ko deni zaroori.
  static Future<void> complete(String id, {String? date}) async {
    Perm.require(Perm.canDeals, 'complete deals');
    final d = await get(id);
    if (d == null || !d.isOpen) throw ArgumentError('Only an open deal can be completed');
    if (d.held > 0.5) throw ArgumentError('${Fmt.money(d.held)} is still held in the office. Hand it over first');
    await _db.atomic((tx) async {
      await tx.update('deals', id, {'status': 'completed', 'closed_on': date ?? Fmt.todayYmd()});
      await tx.update('properties', d.propertyId, {'status': d.isRent ? 'rented' : 'sold'});
      if (d.requirementId != null) await tx.update('requirements', d.requirementId!, {'status': 'closed'});
    });
    await Audit.log('deal_complete', entity: 'deals', entityId: id, summary: d.code, amount: d.price);
  }

  /// Cancel: record rehta hai, property dobara available. Raqam ki entries waisi hi rehti hain.
  static Future<void> cancel(String id, String reason) async {
    Perm.require(Perm.canDeals, 'cancel deals');
    if (reason.trim().isEmpty) throw ArgumentError('Write the reason');
    final d = await get(id);
    if (d == null || !d.isOpen) throw ArgumentError('Only an open deal can be cancelled');
    if (d.held > 0.5) throw ArgumentError('${Fmt.money(d.held)} is still held in the office. Return or hand it over first');
    await _db.atomic((tx) async {
      await tx.update('deals', id, {'status': 'cancelled', 'closed_on': Fmt.todayYmd(), 'cancel_reason': reason.trim()});
      await tx.update('properties', d.propertyId, {'status': 'available'});
    });
    await Audit.log('deal_cancel', entity: 'deals', entityId: id, summary: '${d.code} · ${reason.trim()}', amount: d.price);
  }

  // ---- raqam

  static const _payJoin = 'SELECT y.*, d.code AS deal_code, b.name AS buyer_name, s.name AS seller_name FROM payments y '
      'JOIN deals d ON d.id = y.deal_id LEFT JOIN clients b ON b.id = d.buyer_id LEFT JOIN clients s ON s.id = d.seller_id WHERE y.deleted = 0';

  static Future<List<DealPayment>> payments(String dealId) async {
    final r = await _db.rows('$_payJoin AND y.deal_id = ? ORDER BY y.paid_on, y.created_at', [dealId]);
    return r.map(DealPayment.fromMap).toList();
  }

  /// Har device ka apna silsila: R-7F3A-0001 (do devices ke raseed number kabhi nahi takrate).
  static Future<String> _receiptNo() async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = 'R-${DeviceTag.current}-';
    final rows = await _db.rows('SELECT receipt_no FROM payments WHERE receipt_no LIKE ?', ['$prefix%']);
    var maxN = prefs.getInt('receipt_seq') ?? 0;
    for (final r in rows) {
      final n = int.tryParse(mStr(r, 'receipt_no').substring(prefix.length)) ?? 0;
      if (n > maxN) maxN = n;
    }
    await prefs.setInt('receipt_seq', maxN + 1);
    return '$prefix${(maxN + 1).toString().padLeft(4, '0')}';
  }

  static Future<double> _soFar(GymTx tx, String dealId, String side) => tx.sum(
      "SELECT COALESCE(SUM(amount), 0) FROM payments WHERE deal_id = ? AND side = ? AND deleted = 0 AND status = 'active' AND COALESCE(held, '') != 'returned'", [dealId, side]);

  /// Raqam darj karo. [refund] = commission wapas ki (manfi entry). Baqi se zyada nahi le sakte — jaanch transaction ke andar.
  static Future<DealPayment> pay({
    required String dealId,
    required String side,
    required double amount,
    String label = '',
    String method = 'Cash',
    String? paidOn,
    bool heldInOffice = false,
    bool refund = false,
    String note = '',
  }) async {
    Perm.require(Perm.canDeals, 'record payments');
    if (!amount.isFinite || amount <= 0) throw ArgumentError('Enter the amount');
    if (!const {'price', 'comm_seller', 'comm_buyer', 'dealer'}.contains(side)) throw ArgumentError('Unknown payment');
    if (refund && !side.startsWith('comm_')) throw ArgumentError('Only commission can be refunded here');
    final on = paidOn ?? Fmt.todayYmd();
    if (on.compareTo(Fmt.todayYmd()) > 0) throw ArgumentError('Payment date cannot be in the future');
    final d = await get(dealId);
    if (d == null) throw ArgumentError('Deal not found');
    if (d.cancelled && !refund) throw ArgumentError('This deal is cancelled');
    if (side == 'price' && !d.isOpen) throw ArgumentError('This deal is already closed');
    final no = await _receiptNo();
    final id = await _db.atomic((tx) async {
      final done = await _soFar(tx, dealId, side);
      if (refund) {
        if (amount > done + 0.5) throw ArgumentError('Only ${Fmt.money(done)} was received');
      } else {
        final limit = switch (side) {
          'price' => d.total,
          'comm_seller' => d.commSeller,
          'comm_buyer' => d.commBuyer,
          _ => d.dealerShare,
        };
        final left = limit - done;
        if (amount > left + 0.5) throw ArgumentError('Only ${Fmt.money(left < 0 ? 0 : left)} is left to pay');
      }
      return tx.insert('payments', {
        'deal_id': dealId,
        'side': side,
        'label': label.trim(),
        'amount': refund ? -amount : amount,
        'method': method,
        'paid_on': on,
        'receipt_no': no,
        'held': side == 'price' ? (heldInOffice ? 'office' : 'seller') : '',
        'note': note.trim(),
        'received_by': Session.displayName,
        'status': 'active',
      });
    });
    await Audit.log(refund ? 'refund' : 'payment', entity: 'payments', entityId: id, summary: '${d.code} · $side · $no', amount: amount);
    return (await payments(dealId)).firstWhere((p) => p.id == id);
  }

  /// Ghalat entry: mitti nahi, void hoti hai (wajah ke saath) aur hisaab se nikal jati hai.
  static Future<void> voidPayment(DealPayment p, String reason) async {
    Perm.require(Perm.canVoidPayment(p.paidOn), 'void this payment');
    if (reason.trim().isEmpty) throw ArgumentError('Write the reason');
    if (p.isVoid) return;
    final d = await get(p.dealId);
    if (d != null && !d.isOpen && p.isPrice) throw ArgumentError('This deal is closed, so its price payments cannot be changed');
    await _db.atomic((tx) async {
      // Aamdani void karne se wapsi zyada na reh jaye.
      if (p.side.startsWith('comm_') && p.amount > 0 && await _soFar(tx, p.dealId, p.side) - p.amount < -0.5) {
        throw ArgumentError('This commission was refunded. Void the refund first');
      }
      await tx.update('payments', p.id, {'status': 'void', 'void_reason': reason.trim()});
    });
    await Audit.log('payment_void', entity: 'payments', entityId: p.id, summary: '${p.receiptNo} · ${reason.trim()}', amount: p.amount);
  }

  /// Amanat: malik ko de di (seller) ya khareedar ko wapas (returned). Wapas ki hui raqam "ada shuda" nahi rehti.
  static Future<void> releaseHeld(DealPayment p, {required bool toSeller}) async {
    Perm.require(Perm.canDeals, 'hand over money');
    if (!p.isPrice || p.held != 'office' || p.isVoid) throw ArgumentError('This money is not held in the office');
    await _db.update('payments', p.id, {
      'held': toSeller ? 'seller' : 'returned',
      'handed_on': Fmt.todayYmd(),
    });
    await Audit.log('held',
        entity: 'payments', entityId: p.id, summary: '${p.dealCode} · ${p.receiptNo} · ${toSeller ? 'to owner' : 'returned to buyer'}', amount: p.amount);
  }

  static Future<List<Deal>> transfersDue(int days) async {
    if (!Perm.canDeals) return [];
    final to = Fmt.ymd(Fmt.today().add(Duration(days: days)));
    final r = await _db.rows("$_sel AND d.status = 'open' AND d.transfer_date IS NOT NULL AND d.transfer_date != '' AND d.transfer_date <= ? ORDER BY d.transfer_date", [to]);
    return r.map(Deal.fromMap).toList();
  }
}

// =============================================================== kharche

class ExpenseRepo {
  ExpenseRepo._();

  static const categories = <String>[
    'Office rent', 'Salaries', 'Fuel / Travel', 'Advertising', 'Electricity', 'Internet / Phone', 'Tea / Guests', 'Paperwork', 'Repairs', 'Other',
  ];

  static Future<List<Expense>> between(String fromYmd, String toYmd) async {
    Perm.require(Perm.canExpenses, 'see expenses');
    final r = await _db.rows('SELECT * FROM expenses WHERE deleted = 0 AND date >= ? AND date <= ? ORDER BY date DESC, created_at DESC', [fromYmd, toYmd]);
    return r.map(Expense.fromMap).toList();
  }

  static void _validate(Expense e) {
    if (e.category.trim().isEmpty) throw ArgumentError('Choose an expense category');
    if (!e.amount.isFinite || e.amount <= 0) throw ArgumentError('Enter the amount');
    if (Fmt.parseYmd(e.date) == null) throw ArgumentError('Enter a valid date');
  }

  static Future<String> create(Expense e) async {
    Perm.require(Perm.canExpenses, 'expenses');
    _validate(e);
    final id = await _db.insert('expenses', e.toMap());
    await Audit.log('expense', entity: 'expenses', entityId: id, summary: '${e.category}${e.note.isEmpty ? '' : ' · ${e.note}'}', amount: e.amount);
    return id;
  }

  static Future<void> save(Expense e) async {
    Perm.require(Perm.canExpenses, 'expenses');
    _validate(e);
    await _db.update('expenses', e.id, e.toMap());
    await Audit.log('expense_edit', entity: 'expenses', entityId: e.id, summary: e.category, amount: e.amount);
  }

  static Future<void> delete(String id) async {
    Perm.require(Perm.canExpenses, 'expenses');
    final r = await _db.byId('expenses', id);
    await _db.softDelete('expenses', id);
    await Audit.log('expense_delete', entity: 'expenses', entityId: id, summary: r == null ? '' : mStr(r, 'category'), amount: r == null ? 0 : mDbl(r, 'amount'));
  }
}

// =============================================================== report

/// Cash ke hisaab se: munafa = mili hui commission - sub-dealer ko diya - kharche. (Price ki raqam aamdani NAHI.)
class ProfitReport {
  final double commission, dealerPaid, expenses, dealValue;
  final int dealsMade, dealsDone, dealsCancelled;
  final List<(String, double)> byCategory;
  const ProfitReport({
    this.commission = 0,
    this.dealerPaid = 0,
    this.expenses = 0,
    this.dealValue = 0,
    this.dealsMade = 0,
    this.dealsDone = 0,
    this.dealsCancelled = 0,
    this.byCategory = const [],
  });
  double get profit => commission - dealerPaid - expenses;
}

class DashboardStats {
  final int available, onSale, onRent, openRequirements, openDeals;
  final double pendingCommission, dealerDue, held;
  const DashboardStats({
    this.available = 0,
    this.onSale = 0,
    this.onRent = 0,
    this.openRequirements = 0,
    this.openDeals = 0,
    this.pendingCommission = 0,
    this.dealerDue = 0,
    this.held = 0,
  });
}

class ReportRepo {
  ReportRepo._();

  static Future<ProfitReport> between(String from, String to) async {
    Perm.require(Perm.canReports, 'see reports');
    Future<double> pay(String side) => _db.sum(
        "SELECT COALESCE(SUM(amount), 0) FROM payments WHERE deleted = 0 AND status = 'active' AND side $side AND paid_on >= ? AND paid_on <= ?", [from, to]);
    final cats = await _db.rows(
        'SELECT category, SUM(amount) AS t FROM expenses WHERE deleted = 0 AND date >= ? AND date <= ? GROUP BY category ORDER BY t DESC', [from, to]);
    return ProfitReport(
      commission: await pay("IN ('comm_seller', 'comm_buyer')"),
      dealerPaid: await pay("= 'dealer'"),
      expenses: cats.fold<double>(0, (a, e) => a + mDbl(e, 't')),
      byCategory: [for (final c in cats) (mStr(c, 'category'), mDbl(c, 't'))],
      dealsMade: await _db.count('SELECT COUNT(*) FROM deals WHERE deleted = 0 AND deal_date >= ? AND deal_date <= ?', [from, to]),
      dealsDone: await _db.count("SELECT COUNT(*) FROM deals WHERE deleted = 0 AND status = 'completed' AND closed_on >= ? AND closed_on <= ?", [from, to]),
      dealsCancelled: await _db.count("SELECT COUNT(*) FROM deals WHERE deleted = 0 AND status = 'cancelled' AND closed_on >= ? AND closed_on <= ?", [from, to]),
      dealValue: await _db.sum(
          "SELECT COALESCE(SUM(price), 0) FROM deals WHERE deleted = 0 AND status = 'completed' AND purpose = 'sale' AND closed_on >= ? AND closed_on <= ?", [from, to]),
    );
  }

  /// Jin saudon mein abhi commission leni ya dealer ko deni baqi hai.
  static Future<List<Deal>> pending() async => (await DealRepo.list()).where((d) => d.commDue > 0 || d.dealerDue > 0).toList();

  static Future<DashboardStats> dashboard() async {
    final av = await _db.rows("SELECT purpose, COUNT(*) AS n FROM properties WHERE deleted = 0 AND status = 'available' GROUP BY purpose");
    var sale = 0, rent = 0;
    for (final r in av) {
      mStr(r, 'purpose') == 'rent' ? rent = mInt(r, 'n') : sale = mInt(r, 'n');
    }
    final reqs = await _db.count("SELECT COUNT(*) FROM requirements WHERE deleted = 0 AND status = 'open'");
    if (!Perm.canDeals) return DashboardStats(available: sale + rent, onSale: sale, onRent: rent, openRequirements: reqs);
    final deals = await DealRepo.list();
    return DashboardStats(
      available: sale + rent,
      onSale: sale,
      onRent: rent,
      openRequirements: reqs,
      openDeals: deals.where((d) => d.isOpen).length,
      pendingCommission: deals.fold(0, (a, d) => a + d.commDue),
      dealerDue: deals.fold(0, (a, d) => a + d.dealerDue),
      held: deals.fold(0, (a, d) => a + d.held),
    );
  }
}
