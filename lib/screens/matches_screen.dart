import 'package:flutter/material.dart';

import '../db/property_repo.dart';
import '../services/matcher.dart';
import '../services/messaging.dart';
import '../services/perm.dart';
import '../utils/fmt.dart';
import '../utils/loc.dart';
import '../widgets/common.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'clients_screen.dart';
import 'deals_screen.dart';
import 'properties_screen.dart';

/// Saari milti jodian: kaun si property kis khareedar ke liye.
class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> with AutoRefresh {
  List<Match>? _all;
  String _show = 'new';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    final m = await MatchRepo.find();
    if (mounted) setState(() => _all = m);
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final fresh = (all ?? []).where((m) => m.outcome.isEmpty).toList();
    final sent = (all ?? []).where((m) => m.outcome.isNotEmpty).toList();
    final list = _show == 'new' ? fresh : sent;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: gymAppBar(Loc.t('Matches', 'میچ'), subtitle: Loc.t('Properties that fit a client', 'کلائنٹ کی مانگ سے ملتی پراپرٹیز')),
      body: all == null
          ? Center(child: CircularProgressIndicator(color: pal.gold))
          : PageList(children: [
              ChoiceChips<String>(
                options: [('new', Loc.t('To send (${fresh.length})', 'بھیجنے ہیں (${fresh.length})')), ('sent', Loc.t('Sent (${sent.length})', 'بھیج دیے (${sent.length})'))],
                value: _show,
                onChanged: (v) => setState(() => _show = v),
              ),
              const SizedBox(height: 14),
              if (list.isEmpty)
                EmptyState(
                  icon: Icons.join_inner,
                  title: _show == 'new' ? Loc.t('No new match', 'کوئی نیا میچ نہیں') : Loc.t('Nothing sent yet', 'ابھی کچھ نہیں بھیجا'),
                  subtitle: Loc.t('Save what your clients want, and matching properties will show here.',
                      'کلائنٹ کی مانگ لکھیں، ملتی پراپرٹیز یہاں خود آ جائیں گی۔'),
                )
              else
                // Bohat zyada jodian ho sakti hain — sab se achhi 150.
                for (final m in list.take(150)) Padding(padding: const EdgeInsets.only(bottom: 10), child: MatchCard(m)),
            ]),
    );
  }
}

class MatchCard extends StatelessWidget {
  final Match m;
  final bool showProperty, showClient;
  const MatchCard(this.m, {super.key, this.showProperty = true, this.showClient = true});

  Widget _tick(bool ok, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(ok ? Icons.check_circle : Icons.error_outline, size: 15, color: ok ? pal.green : pal.amber),
        const SizedBox(width: 4),
        Text(t, style: TextStyle(color: pal.muted, fontSize: 12.5)),
      ]);

  @override
  Widget build(BuildContext context) {
    final p = m.property, r = m.requirement;
    final good = m.score >= 85;
    return PCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (showClient)
                InkWell(
                  onTap: () => push(context, ClientDetailScreen(r.clientId)),
                  child: Text(r.clientName, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w800, fontSize: 15.5)),
                ),
              Text(Loc.t('Wants ${r.heading} · ${r.budgetText}', 'مانگ: ${r.heading} · ${r.budgetText}'), style: TextStyle(color: pal.muted, fontSize: 13)),
            ]),
          ),
          const SizedBox(width: 8),
          Pill(
              m.outcome == 'sent'
                  ? Loc.t('Sent', 'بھیج دیا')
                  : good
                      ? Loc.t('Strong match', 'بہترین میچ')
                      : Loc.t('Close', 'قریب'),
              color: good ? pal.green : pal.amber,
              soft: good ? pal.greenSoft : pal.amberSoft),
        ]),
        if (showProperty) ...[
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => push(context, PropertyDetailScreen(p.id)),
            child: Row(children: [
              PropertyThumb(propertyId: p.id, type: p.type, hasPhoto: p.photoCount > 0, size: 52),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.heading, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700)),
                  Text('${p.place} · ${p.code}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.muted, fontSize: 12.5)),
                ]),
              ),
              Text(Fmt.lakh(p.demand), style: TextStyle(color: pal.gold, fontWeight: FontWeight.w900)),
            ]),
          ),
        ],
        const SizedBox(height: 10),
        Wrap(spacing: 14, runSpacing: 6, children: [
          _tick(m.areaOk, Loc.t('Area', 'علاقہ')),
          _tick(m.sizeOk, Loc.t('Size', 'رقبہ')),
          _tick(m.budgetOk, Loc.t('Budget', 'بجٹ')),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF128C4A), foregroundColor: Colors.white, minimumSize: const Size(48, 44)),
            onPressed: () async {
              if (Fmt.whatsAppDigits(r.clientPhone).length < 10) {
                toast(context, Loc.t('This client has no phone number', 'اس کلائنٹ کا فون نمبر نہیں'));
                return;
              }
              await Messaging.whatsApp(context, r.clientPhone, Messaging.propertyText(p, toName: r.clientName));
              if (context.mounted) await attempt(context, () => MatchRepo.mark(m, 'sent'));
            },
            icon: const Icon(Icons.chat_outlined, size: 18),
            label: Text(m.outcome == 'sent' ? Loc.t('Send again', 'دوبارہ بھیجیں') : 'WhatsApp'),
          ),
          if (Perm.canDeals)
            OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 44)),
                onPressed: () => push(context, DealFormScreen(property: p, requirement: r)),
                child: Text(Loc.t('Make deal', 'سودا'))),
          TextButton(
              onPressed: () => attempt(context, () => MatchRepo.mark(m, 'rejected'), done: Loc.t('Removed from matches', 'میچ سے ہٹا دیا')),
              child: Text(Loc.t('Not interested', 'پسند نہیں'), style: TextStyle(color: pal.muted))),
        ]),
      ]),
    );
  }
}
