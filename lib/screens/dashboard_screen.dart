import 'package:flutter/material.dart';

import '../db/property_repo.dart';
import '../db/user_repository.dart';
import '../models/property_models.dart';
import '../services/matcher.dart';
import '../services/perm.dart';
import '../services/session.dart';
import '../utils/fmt.dart';
import '../utils/loc.dart';
import '../widgets/common.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import '../widgets/watermark.dart';
import 'clients_screen.dart';
import 'deals_screen.dart';
import 'home_shell.dart';
import 'license_screen.dart';
import 'matches_screen.dart';
import 'properties_screen.dart';
import 'reports_screen.dart';

/// Aaj kya karna hai: naye match, transfer ki tareekhein, rabte, baqi commission.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with AutoRefresh {
  DashboardStats? _s;
  ProfitReport? _month;
  List<Match> _matches = [];
  List<Requirement> _follow = [];
  List<Deal> _transfers = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    final s = await ReportRepo.dashboard();
    final m = (await MatchRepo.find()).where((e) => e.outcome.isEmpty).toList();
    final f = await RequirementRepo.followUpsDue();
    final t = await DealRepo.transfersDue(7);
    final now = Fmt.today();
    final r = Perm.canReports ? await ReportRepo.between(Fmt.ymd(DateTime.utc(now.year, now.month, 1)), Fmt.ymd(now)) : null;
    if (!mounted) return;
    setState(() {
      _s = s;
      _matches = m;
      _follow = f;
      _transfers = t;
      _month = r;
    });
  }

  Future<void> _addRequirement() async {
    final c = await pickClient(context, title: Loc.t('Who is looking?', 'کس کو چاہیے؟'), newRole: 'buyer');
    if (c != null && mounted) await showRequirementForm(context, clientId: c.id);
  }

  Widget _action(IconData i, String t, VoidCallback f) => Material(
        color: pal.goldFill,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(i, size: 18, color: pal.onGold),
              const SizedBox(width: 6),
              Text(t, style: TextStyle(color: pal.onGold, fontWeight: FontWeight.w800, fontSize: 13)),
            ]),
          ),
        ),
      );

  Widget _num(String v, String label) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: TextStyle(color: pal.onHeader, fontSize: 26, fontWeight: FontWeight.w900))),
          Text(label, style: TextStyle(color: pal.onHeader.withValues(alpha: 0.7), fontSize: 12)),
        ]),
      );

  Widget _hero(DashboardStats s) => HeroHeader(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(GymSettings.agencyName,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.onHeader, fontSize: 22, fontWeight: FontWeight.w900)),
                Text('${Session.displayName} · ${Fmt.dateOf(DateTime.now())}', style: TextStyle(color: pal.onHeader.withValues(alpha: 0.7), fontSize: 12.5)),
              ]),
            ),
            const SyncBadge(),
          ]),
          const SizedBox(height: 18),
          Row(children: [
            _num('${s.available}', Loc.t('Available', 'دستیاب')),
            _num('${s.openRequirements}', Loc.t('Clients looking', 'مانگ')),
            if (Perm.canDeals) _num('${s.openDeals}', Loc.t('Open deals', 'جاری سودے')),
          ]),
          const SizedBox(height: 18),
          Wrap(spacing: 10, runSpacing: 10, children: [
            _action(Icons.add_home_outlined, Loc.t('Property', 'پراپرٹی'), () => push(context, const PropertyFormScreen())),
            _action(Icons.person_search_outlined, Loc.t('Client wants', 'کلائنٹ کی مانگ'), _addRequirement),
          ]),
        ]),
      );

  Widget _todo(IconData i, Color c, String title, String sub, VoidCallback f, {String trailing = ''}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: PCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          onTap: f,
          child: Row(children: [
            Icon(i, color: c),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w800)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.muted, fontSize: 12.5)),
              ]),
            ),
            if (trailing.isNotEmpty) Text(trailing, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12.5)),
          ]),
        ),
      );

  Widget _money(DashboardStats s) {
    final m = _month;
    final cards = [
      if (m != null)
        StatCard(
            icon: Icons.trending_up,
            label: Loc.t('Profit this month', 'اس مہینے منافع'),
            value: Fmt.price(m.profit),
            color: m.profit >= 0 ? pal.green : pal.red,
            soft: m.profit >= 0 ? pal.greenSoft : pal.redSoft,
            onTap: () => push(context, const ReportsScreen())),
      StatCard(
          icon: Icons.hourglass_bottom,
          label: Loc.t('Commission due', 'باقی کمیشن'),
          value: Fmt.price(s.pendingCommission),
          color: pal.amber,
          soft: pal.amberSoft,
          onTap: () => push(context, const DealsScreen(initialStatus: 'due'))),
      if (s.held > 0)
        StatCard(icon: Icons.lock_clock_outlined, label: Loc.t('Held for owners', 'مالکان کی امانت'), value: Fmt.price(s.held), color: pal.blue, soft: pal.blueSoft),
      if (s.dealerDue > 0)
        StatCard(
            icon: Icons.group_outlined,
            label: Loc.t('We owe dealers', 'ڈیلروں کو دینا ہے'),
            value: Fmt.price(s.dealerDue),
            color: pal.red,
            soft: pal.redSoft,
            onTap: () => push(context, const DealsScreen(initialStatus: 'due'))),
    ];
    return LayoutBuilder(builder: (context, box) {
      final cols = box.maxWidth >= 700 ? cards.length.clamp(2, 4) : 2;
      final w = (box.maxWidth - (cols - 1) * 10) / cols;
      return Wrap(spacing: 10, runSpacing: 10, children: [for (final c in cards) SizedBox(width: w, child: c)]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      backgroundColor: pal.bg,
      body: Stack(children: [
        SafeArea(
          child: s == null
              ? Center(child: CircularProgressIndicator(color: pal.gold))
              : RefreshIndicator(
                  color: pal.gold,
                  onRefresh: _load,
                  child: PageList(children: [
                    const SizedBox(height: 10),
                    const LicenseBanner(),
                    _hero(s),
                    if (Perm.canDeals) ...[const SizedBox(height: 12), _money(s)],
                    if (_transfers.isNotEmpty || _follow.isNotEmpty) ...[
                      SectionTitle(Loc.t('To do', 'کرنے کے کام')),
                      for (final d in _transfers.take(8))
                        _todo(Icons.event_available_outlined, Fmt.daysLeft(d.transferDate) < 0 ? pal.red : pal.amber,
                            d.isRent ? Loc.t('Handover: ${d.property.area}', 'قبضہ: ${d.property.area}') : Loc.t('Transfer: ${d.property.area}', 'ٹرانسفر: ${d.property.area}'),
                            '${d.sellerName} → ${d.buyerName}', () => push(context, DealDetailScreen(d.id)),
                            trailing: dueText(d.transferDate)),
                      for (final r in _follow.take(8))
                        _todo(Icons.phone_callback_outlined, pal.blue, Loc.t('Call ${r.clientName}', '${r.clientName} کو کال'), '${r.heading} · ${r.budgetText}',
                            () => push(context, ClientDetailScreen(r.clientId)),
                            trailing: dueText(r.followUp)),
                    ],
                    SectionTitle(Loc.t('New matches (${_matches.length})', 'نئے میچ (${_matches.length})'),
                        trailing: _matches.length <= 3
                            ? null
                            : TextButton(onPressed: () => push(context, const MatchesScreen()), child: Text(Loc.t('See all', 'سب دیکھیں'), style: TextStyle(color: pal.gold)))),
                    if (_matches.isEmpty)
                      PCard(
                        child: Text(
                            Loc.t('Add properties and what your clients want. The app will pair them here, ready to send on WhatsApp.',
                                'پراپرٹیز اور کلائنٹ کی مانگ لکھیں۔ ایپ یہاں جوڑ کر دکھائے گی، واٹس ایپ پر بھیجنے کے لیے تیار۔'),
                            style: TextStyle(color: pal.muted)),
                      )
                    else
                      for (final m in _matches.take(3)) Padding(padding: const EdgeInsets.only(bottom: 10), child: MatchCard(m)),
                  ]),
                ),
        ),
        const Positioned.fill(child: GymWatermark()),
      ]),
    );
  }
}
