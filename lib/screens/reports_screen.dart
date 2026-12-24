import 'package:flutter/material.dart';

import '../db/property_repo.dart';
import '../models/property_models.dart';
import '../utils/fmt.dart';
import '../utils/loc.dart';
import '../widgets/common.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'deals_screen.dart';
import 'expenses_screen.dart';

/// Commission, kharche, munafa aur baqi commission. Hisaab cash ka hai: jo raqam waqai mili / di.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> with AutoRefresh {
  String _period = 'month';
  DateTime _from = DateTime.utc(Fmt.today().year, Fmt.today().month, 1);
  DateTime _to = Fmt.today();
  ProfitReport? _r;
  List<Deal> _due = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    final r = await ReportRepo.between(Fmt.ymd(_from), Fmt.ymd(_to));
    final d = await ReportRepo.pending();
    if (mounted) {
      setState(() {
        _r = r;
        _due = d;
      });
    }
  }

  void _set(String p) {
    final t = Fmt.today();
    _period = p;
    switch (p) {
      case 'last':
        _from = Fmt.addMonths(DateTime.utc(t.year, t.month, 1), -1);
        _to = DateTime.utc(_from.year, _from.month + 1, 0);
        break;
      case 'year':
        _from = DateTime.utc(t.year, 1, 1);
        _to = t;
        break;
      case 'month':
        _from = DateTime.utc(t.year, t.month, 1);
        _to = t;
        break;
    }
    setState(() {});
    _load();
  }

  Widget _line(String label, double v, {bool minus = false, bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: bold ? pal.ink : pal.muted, fontWeight: bold ? FontWeight.w900 : FontWeight.w600))),
          Text('${minus && v > 0 ? '− ' : ''}${Fmt.money(v)}', style: TextStyle(color: color ?? pal.ink, fontWeight: FontWeight.w800, fontSize: bold ? 18 : 14)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: gymAppBar(Loc.t('Reports', 'رپورٹس'), subtitle: '${Fmt.dateOf(_from)} – ${Fmt.dateOf(_to)}'),
      body: r == null
          ? Center(child: CircularProgressIndicator(color: pal.gold))
          : PageList(children: [
              ChoiceChips<String>(options: [
                ('month', Loc.t('This month', 'یہ مہینہ')),
                ('last', Loc.t('Last month', 'پچھلا مہینہ')),
                ('year', Loc.t('This year', 'یہ سال')),
                ('custom', Loc.t('Choose dates', 'تاریخ چنیں')),
              ], value: _period, onChanged: _set),
              if (_period == 'custom') ...[
                const SizedBox(height: 10),
                Pair(
                  DateField(
                      label: Loc.t('From', 'سے'),
                      value: _from,
                      onChanged: (d) {
                        setState(() => _from = d);
                        _load();
                      }),
                  DateField(
                      label: Loc.t('To', 'تک'),
                      value: _to,
                      onChanged: (d) {
                        setState(() => _to = d);
                        _load();
                      }),
                ),
              ],
              SectionTitle(Loc.t('Profit', 'منافع')),
              PCard(
                child: Column(children: [
                  _line(Loc.t('Commission received', 'کمیشن وصول'), r.commission, color: pal.green),
                  _line(Loc.t('Paid to other dealers', 'دوسرے ڈیلروں کو دیا'), r.dealerPaid, minus: true),
                  _line(Loc.t('Expenses', 'اخراجات'), r.expenses, minus: true),
                  Divider(color: pal.border),
                  _line(Loc.t('Profit', 'منافع'), r.profit, bold: true, color: r.profit >= 0 ? pal.green : pal.red),
                ]),
              ),
              const SizedBox(height: 6),
              Text(Loc.t('Property prices and money held for owners are not income, so they are not counted here.', 'پراپرٹی کی قیمت اور امانت آمدنی نہیں، اس لیے یہاں شامل نہیں۔'),
                  style: TextStyle(color: pal.muted, fontSize: 12.5)),
              SectionTitle(Loc.t('Deals', 'سودے')),
              PCard(
                child: Column(children: [
                  InfoRow(Loc.t('Made', 'بنے'), '${r.dealsMade}'),
                  InfoRow(Loc.t('Completed', 'مکمل'), '${r.dealsDone}'),
                  InfoRow(Loc.t('Cancelled', 'منسوخ'), '${r.dealsCancelled}'),
                  InfoRow(Loc.t('Property sold', 'فروخت کی مالیت'), Fmt.price(r.dealValue)),
                ]),
              ),
              if (r.byCategory.isNotEmpty) ...[
                SectionTitle(Loc.t('Expenses', 'اخراجات'),
                    trailing: TextButton(onPressed: () => push(context, const ExpensesScreen()), child: Text(Loc.t('Open', 'کھولیں'), style: TextStyle(color: pal.gold)))),
                PCard(child: Column(children: [for (final c in r.byCategory) _line(c.$1, c.$2)])),
              ],
              SectionTitle(Loc.t('Still pending (all dates)', 'ابھی باقی (تمام تاریخیں)')),
              if (_due.isEmpty)
                PCard(child: Text(Loc.t('Nothing pending', 'کچھ باقی نہیں'), style: TextStyle(color: pal.muted)))
              else
                for (final d in _due) Padding(padding: const EdgeInsets.only(bottom: 10), child: DealCard(d)),
            ]),
    );
  }
}
