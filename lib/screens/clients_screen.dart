import 'package:flutter/material.dart';

import '../db/property_repo.dart';
import '../db/user_repository.dart';
import '../models/property_models.dart';
import '../services/matcher.dart';
import '../services/messaging.dart';
import '../services/perm.dart';
import '../theme/theme_manager.dart';
import '../utils/fmt.dart';
import '../utils/loc.dart';
import '../widgets/common.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'deals_screen.dart';
import 'matches_screen.dart';
import 'properties_screen.dart';

class ClientsScreen extends StatefulWidget {
  const ClientsScreen({super.key});

  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> with AutoRefresh {
  final _q = TextEditingController();
  String _role = '';
  List<Client>? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    final key = '${_q.text}|$_role';
    final l = await ClientRepo.list(query: _q.text, role: _role);
    if (mounted && key == '${_q.text}|$_role') setState(() => _list = l);
  }

  Future<void> _add() async {
    final c = await showClientForm(context, initial: Client(id: '', name: '', roles: {if (_role.isNotEmpty) _role}));
    if (c != null && mounted) push(context, ClientDetailScreen(c.id));
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: gymAppBar(Loc.t('Clients', 'کلائنٹ'), subtitle: list == null ? null : Loc.t('${list.length} shown', '${list.length} دکھائے گئے')),
      floatingActionButton: addButton(Loc.t('Add client', 'کلائنٹ شامل کریں'), _add),
      body: PageList(children: [
        TextField(controller: _q, onChanged: (_) => _load(), decoration: ThemeManager.field(Loc.t('Search name or phone', 'نام یا فون تلاش کریں'), icon: Icons.search)),
        const SizedBox(height: 10),
        ChoiceChips<String>(
          options: [('', Loc.t('All', 'سب')), ...Labels.options(Labels.roles)],
          value: _role,
          onChanged: (v) {
            setState(() => _role = v);
            _load();
          },
        ),
        const SizedBox(height: 14),
        if (list == null)
          Center(child: CircularProgressIndicator(color: pal.gold))
        else if (list.isEmpty)
          EmptyState(
              icon: Icons.people_outline,
              title: _q.text.isEmpty && _role.isEmpty ? Loc.t('No client yet', 'ابھی کوئی کلائنٹ نہیں') : Loc.t('Nobody found', 'کوئی نہیں ملا'),
              subtitle: Loc.t('Buyers, sellers, tenants and other dealers all go here.', 'خریدار، مالک، کرایہ دار اور دوسرے ڈیلر سب یہاں۔'))
        else
          for (final c in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                onTap: () => push(context, ClientDetailScreen(c.id)),
                child: Row(children: [
                  InitialsAvatar(c.name),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w800)),
                      Text([c.phone, ...c.roles.map(Labels.role)].where((e) => e.isNotEmpty).join(' · '),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.muted, fontSize: 12.5)),
                    ]),
                  ),
                  if (c.openRequirements > 0) Pill(Loc.t('${c.openRequirements} wanted', '${c.openRequirements} مانگ'), color: pal.blue, soft: pal.blueSoft),
                  if (c.propertyCount > 0) ...[
                    const SizedBox(width: 6),
                    Pill('${c.propertyCount}', icon: Icons.home_outlined, color: pal.gold, soft: pal.goldSoft),
                  ],
                ]),
              ),
            ),
      ]),
    );
  }
}

class ClientDetailScreen extends StatefulWidget {
  final String id;
  const ClientDetailScreen(this.id, {super.key});

  @override
  State<ClientDetailScreen> createState() => _ClientDetailScreenState();
}

class _ClientDetailScreenState extends State<ClientDetailScreen> with AutoRefresh {
  Client? _c;
  bool _gone = false;
  List<Requirement> _reqs = [];
  List<Property> _props = [];
  List<Deal> _deals = [];
  List<Match> _matches = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    final c = await ClientRepo.get(widget.id);
    if (c == null) {
      if (mounted) setState(() => _gone = true);
      return;
    }
    final r = await RequirementRepo.list(clientId: c.id);
    final p = await PropertyRepo.list(ownerId: c.id);
    final d = Perm.canDeals ? await DealRepo.list(clientId: c.id) : <Deal>[];
    final m = await MatchRepo.find(clientId: c.id);
    if (!mounted) return;
    setState(() {
      _c = c;
      _reqs = r;
      _props = p;
      _deals = d;
      _matches = m;
    });
  }

  Future<void> _delete() async {
    final c = _c!;
    if (!await confirm(context, Loc.t('Delete ${c.name}?', '${c.name} کو مٹائیں؟'),
        Loc.t('Their saved requirements will be removed too.', 'ان کی لکھی ہوئی مانگ بھی ہٹ جائے گی۔'),
        yes: Loc.t('Delete', 'مٹائیں'), danger: true)) {
      return;
    }
    if (!mounted) return;
    final ok = await attempt(context, () => ClientRepo.delete(c.id));
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) {
      return Scaffold(
          backgroundColor: pal.bg,
          appBar: gymAppBar(''),
          body: _gone
              ? EmptyState(icon: Icons.person_off_outlined, title: Loc.t('This client was deleted', 'یہ کلائنٹ مٹا دیا گیا'))
              : Center(child: CircularProgressIndicator(color: pal.gold)));
    }
    final cnic = c.cnic.isEmpty || Perm.canManage ? c.cnic : '•••• ${c.cnic.length > 4 ? c.cnic.substring(c.cnic.length - 4) : ''}';
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: gymAppBar(c.name, subtitle: [c.code, ...c.roles.map(Labels.role)].join(' · '), actions: [
        IconButton(tooltip: Loc.t('Edit', 'ترمیم'), icon: Icon(Icons.edit_outlined, color: pal.gold), onPressed: () => showClientForm(context, initial: c)),
        if (Perm.canDelete) IconButton(tooltip: Loc.t('Delete', 'مٹائیں'), icon: Icon(Icons.delete_outline, color: pal.red), onPressed: _delete),
      ]),
      body: PageList(children: [
        PCard(
          child: Column(children: [
            InfoRow(Loc.t('Phone', 'فون'), [c.phone, c.phone2].where((e) => e.isNotEmpty).join('  /  ')),
            if (c.fatherName.isNotEmpty) InfoRow(Loc.t('Father / husband', 'والد / شوہر'), c.fatherName),
            if (cnic.isNotEmpty) InfoRow(Loc.t('CNIC', 'شناختی کارڈ'), cnic),
            if (c.address.isNotEmpty) InfoRow(Loc.t('Address', 'پتہ'), c.address),
            if (c.notes.isNotEmpty) InfoRow(Loc.t('Notes', 'نوٹ'), c.notes),
            if (c.phone.isNotEmpty) ...[
              const SizedBox(height: 10),
              Pair(
                OutlinedButton.icon(
                    onPressed: () => Messaging.call(context, c.phone), icon: Icon(Icons.call_outlined, color: pal.green), label: Text(Loc.t('Call', 'کال'))),
                OutlinedButton.icon(
                    onPressed: () => Messaging.whatsApp(context, c.phone, 'Assalam o Alaikum ${c.name},\n'),
                    icon: Icon(Icons.chat_outlined, color: pal.green),
                    label: const Text('WhatsApp')),
              ),
            ],
          ]),
        ),
        SectionTitle(Loc.t('What they want', 'کیا چاہیے'),
            trailing: TextButton.icon(
                onPressed: () => showRequirementForm(context, clientId: c.id),
                icon: Icon(Icons.add, color: pal.gold, size: 18),
                label: Text(Loc.t('Add', 'شامل کریں'), style: TextStyle(color: pal.gold)))),
        if (_reqs.isEmpty)
          PCard(
              child: Text(Loc.t('Write their budget, area and size here to get matches.', 'میچ کے لیے ان کا بجٹ، علاقہ اور رقبہ یہاں لکھیں۔'),
                  style: TextStyle(color: pal.muted)))
        else
          for (final r in _reqs) Padding(padding: const EdgeInsets.only(bottom: 8), child: RequirementCard(r)),
        if (_matches.isNotEmpty) ...[
          SectionTitle(Loc.t('Properties that fit (${_matches.length})', 'ملتی پراپرٹیز (${_matches.length})')),
          for (final m in _matches.take(20)) Padding(padding: const EdgeInsets.only(bottom: 10), child: MatchCard(m, showClient: false)),
        ],
        SectionTitle(Loc.t('Their properties', 'ان کی پراپرٹیز'),
            trailing: TextButton.icon(
                onPressed: () => push(context, PropertyFormScreen(owner: c)),
                icon: Icon(Icons.add, color: pal.gold, size: 18),
                label: Text(Loc.t('Add', 'شامل کریں'), style: TextStyle(color: pal.gold)))),
        if (_props.isEmpty) PCard(child: Text(Loc.t('None listed', 'کوئی درج نہیں'), style: TextStyle(color: pal.muted))),
        for (final p in _props) Padding(padding: const EdgeInsets.only(bottom: 10), child: PropertyCard(p)),
        if (_deals.isNotEmpty) ...[
          SectionTitle(Loc.t('Deals', 'سودے')),
          for (final d in _deals) Padding(padding: const EdgeInsets.only(bottom: 10), child: DealCard(d)),
        ],
      ]),
    );
  }
}

class RequirementCard extends StatelessWidget {
  final Requirement r;
  final bool showClient;
  const RequirementCard(this.r, {super.key, this.showClient = false});

  @override
  Widget build(BuildContext context) => PCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => showClient ? push(context, ClientDetailScreen(r.clientId)) : showRequirementForm(context, clientId: r.clientId, initial: r),
        child: Row(children: [
          Icon(r.purpose == 'rent' ? Icons.key_outlined : Icons.search, color: r.isOpen ? pal.gold : pal.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(showClient ? r.clientName : '${r.heading} · ${Labels.purpose(r.purpose)}', style: TextStyle(color: pal.ink, fontWeight: FontWeight.w800)),
              Text([if (showClient) r.heading, r.budgetText, if (r.areas.isNotEmpty) r.areas].join(' · '), style: TextStyle(color: pal.muted, fontSize: 13)),
              if (r.isOpen && r.followUp.isNotEmpty)
                Text(Loc.t('Follow up ${Fmt.date(r.followUp)}', 'رابطہ ${Fmt.date(r.followUp)}'),
                    style: TextStyle(color: Fmt.daysLeft(r.followUp) <= 0 ? pal.red : pal.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ]),
          ),
          if (!r.isOpen) Pill(Loc.t('Closed', 'بند'), color: pal.muted, soft: pal.cardAlt),
        ]),
      );
}

Future<void> showRequirementForm(BuildContext context, {required String clientId, Requirement? initial}) => showGymSheet<void>(
      context,
      title: initial == null ? Loc.t('What do they want?', 'کیا چاہیے؟') : Loc.t('Edit requirement', 'مانگ میں ترمیم'),
      builder: (_) => _ReqForm(initial ?? Requirement(id: '', clientId: clientId, marlaSqft: GymSettings.marlaSqft)),
    );

class _ReqForm extends StatefulWidget {
  final Requirement r;
  const _ReqForm(this.r);

  @override
  State<_ReqForm> createState() => _ReqFormState();
}

class _ReqFormState extends State<_ReqForm> {
  Requirement get r => widget.r;
  late String _purpose = r.purpose, _type = r.type, _unit = r.unit, _follow = r.followUp;
  static String _n(double v) => v > 0 ? Fmt.plain(v) : '';
  late final _areas = TextEditingController(text: r.areas);
  late final _smin = TextEditingController(text: _n(r.sizeMin));
  late final _smax = TextEditingController(text: _n(r.sizeMax));
  late final _bmin = TextEditingController(text: _n(r.budgetMin));
  late final _bmax = TextEditingController(text: _n(r.budgetMax));
  late final _beds = TextEditingController(text: r.beds > 0 ? '${r.beds}' : '');
  late final _notes = TextEditingController(text: r.notes);
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_areas, _smin, _smax, _bmin, _bmax, _beds, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save({String? status}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await attempt(
        context,
        () => RequirementRepo.save(Requirement(
              id: r.id,
              clientId: r.clientId,
              purpose: _purpose,
              type: _type,
              areas: _areas.text,
              sizeMin: Fmt.toDouble(_smin.text),
              sizeMax: Fmt.toDouble(_smax.text),
              unit: _unit,
              marlaSqft: r.marlaSqft,
              budgetMin: Fmt.toDouble(_bmin.text),
              budgetMax: Fmt.toDouble(_bmax.text),
              beds: Fmt.toInt(_beds.text),
              notes: _notes.text,
              followUp: _follow,
              status: status ?? r.status,
            )));
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final num = const TextInputType.numberWithOptions(decimal: true);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ChoiceChips<String>(
          options: [('sale', Loc.t('To buy', 'خریدنا ہے')), ('rent', Loc.t('To rent', 'کرائے پر چاہیے'))],
          value: _purpose,
          onChanged: (v) => setState(() => _purpose = v)),
      const SizedBox(height: 10),
      ChoiceChips<String>(options: [('any', Labels.type('any')), ...Labels.options(Labels.types)], value: _type, onChanged: (v) => setState(() => _type = v)),
      const SizedBox(height: 12),
      TextField(
          controller: _areas,
          decoration: ThemeManager.field(Loc.t('Areas (separate with comma)', 'علاقے (کوما سے الگ کریں)'), icon: Icons.place_outlined, hint: Loc.t('Leave empty for any', 'خالی = کوئی بھی'))),
      const SizedBox(height: 10),
      Pair(AmountField(controller: _bmin, label: Loc.t('Budget from', 'بجٹ سے')), AmountField(controller: _bmax, label: Loc.t('Budget up to', 'بجٹ تک'))),
      const SizedBox(height: 10),
      Pair(
        TextField(controller: _smin, keyboardType: num, decoration: ThemeManager.field(Loc.t('Size from', 'رقبہ سے'))),
        TextField(controller: _smax, keyboardType: num, decoration: ThemeManager.field(Loc.t('Size up to', 'رقبہ تک'))),
      ),
      const SizedBox(height: 8),
      ChoiceChips<String>(options: Labels.options(Labels.units), value: _unit, onChanged: (v) => setState(() => _unit = v)),
      if (_type == 'house' || _type == 'flat') ...[
        const SizedBox(height: 10),
        TextField(controller: _beds, keyboardType: TextInputType.number, decoration: ThemeManager.field(Loc.t('Bedrooms (at least)', 'بیڈ روم (کم از کم)'))),
      ],
      const SizedBox(height: 10),
      TextField(controller: _notes, minLines: 1, maxLines: 4, decoration: ThemeManager.field(Loc.t('Notes', 'نوٹ'))),
      FormLabel(Loc.t('Follow up with them', 'دوبارہ رابطہ')),
      ChoiceChips<int>(
        options: [(0, Loc.t('No reminder', 'یاد دہانی نہیں')), (1, Loc.t('Tomorrow', 'کل')), (3, Loc.t('3 days', '3 دن')), (7, Loc.t('1 week', '1 ہفتہ')), (30, Loc.t('1 month', '1 مہینہ'))],
        value: _follow.isEmpty ? 0 : Fmt.daysLeft(_follow),
        onChanged: (v) => setState(() => _follow = v == 0 ? '' : Fmt.ymd(Fmt.today().add(Duration(days: v)))),
      ),
      if (_follow.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(Loc.t('Reminder on ${Fmt.date(_follow)}', 'یاد دہانی ${Fmt.date(_follow)}'), style: TextStyle(color: pal.gold))),
      const SizedBox(height: 16),
      GoldButton(label: Loc.t('SAVE', 'محفوظ کریں'), busy: _busy, onPressed: () => _save()),
      if (r.id.isNotEmpty)
        TextButton(
            onPressed: () => _save(status: r.isOpen ? 'closed' : 'open'),
            child: Text(r.isOpen ? Loc.t('Close this requirement', 'یہ مانگ بند کریں') : Loc.t('Reopen', 'دوبارہ کھولیں'), style: TextStyle(color: pal.muted))),
    ]);
  }
}
