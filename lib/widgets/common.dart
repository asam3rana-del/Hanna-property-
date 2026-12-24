import 'package:flutter/material.dart';

import '../db/property_repo.dart';
import '../models/property_models.dart';
import '../services/perm.dart';
import '../theme/theme_manager.dart';
import '../utils/fmt.dart';
import '../utils/loc.dart';
import 'contact_pick_button.dart';
import 'ui.dart';

String errorText(Object e) => e is ArgumentError ? '${e.message}' : (e is PermissionDenied ? Loc.t('Not allowed — ask the owner', 'اجازت نہیں — مالک سے پوچھیں') : '$e');

/// Kaam karo; ghalti ho to toast. true = ho gaya.
Future<bool> attempt(BuildContext context, Future<void> Function() job, {String done = ''}) async {
  try {
    await job();
    if (done.isNotEmpty && context.mounted) toast(context, done);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, errorText(e));
    return false;
  }
}

/// Raqam ka field — neeche foran "= 45 lakh" likha aata hai (zero ki ghalti yahin pakri jaye).
class AmountField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool autofocus;
  final ValueChanged<double>? onChanged;
  final String? hint;
  const AmountField({super.key, required this.controller, required this.label, this.autofocus = false, this.onChanged, this.hint});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, v, _) {
          final n = Fmt.toDouble(v.text);
          return TextField(
            controller: controller,
            autofocus: autofocus,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (s) => onChanged?.call(Fmt.toDouble(s)),
            style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700),
            decoration: ThemeManager.field(label, icon: Icons.payments_outlined, hint: hint).copyWith(
              helperText: n >= 1000 ? '= ${Fmt.price(n)}' : null,
              helperStyle: TextStyle(color: pal.gold, fontWeight: FontWeight.w700),
            ),
          );
        },
      );
}

/// Do field barabar (tang screen par bhi).
class Pair extends StatelessWidget {
  final Widget a, b;
  const Pair(this.a, this.b, {super.key});

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ]);
}

class FormLabel extends StatelessWidget {
  final String text;
  const FormLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Text(text, style: TextStyle(color: pal.muted, fontWeight: FontWeight.w700, fontSize: 13)),
      );
}

/// Chuna hua client dikhata hai; tap par talash / naya.
class ClientField extends StatelessWidget {
  final String label;
  final Client? value;
  final String newRole;
  final ValueChanged<Client?> onChanged;
  const ClientField({super.key, required this.label, required this.value, required this.onChanged, this.newRole = ''});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final c = await pickClient(context, title: label, newRole: newRole);
          if (c != null) onChanged(c);
        },
        child: InputDecorator(
          isEmpty: value == null,
          decoration: ThemeManager.field(
            label,
            icon: Icons.person_outline,
            suffix: value == null
                ? Icon(Icons.search, color: pal.muted)
                : IconButton(
                    tooltip: Loc.t('Clear', 'صاف کریں'), icon: Icon(Icons.close, color: pal.muted, size: 18), onPressed: () => onChanged(null)),
          ),
          child: value == null
              ? null
              : Text('${value!.name}${value!.phone.isEmpty ? '' : ' · ${value!.phone}'}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700)),
        ),
      );
}

Future<Client?> pickClient(BuildContext context, {required String title, String newRole = ''}) =>
    showGymSheet<Client>(context, title: title, builder: (ctx) => _ClientPicker(newRole: newRole));

class _ClientPicker extends StatefulWidget {
  final String newRole;
  const _ClientPicker({required this.newRole});

  @override
  State<_ClientPicker> createState() => _ClientPickerState();
}

class _ClientPickerState extends State<_ClientPicker> {
  final _q = TextEditingController();
  List<Client> _list = [];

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

  Future<void> _load() async {
    final q = _q.text;
    final l = await ClientRepo.list(query: q);
    if (mounted && q == _q.text) setState(() => _list = l);
  }

  Future<void> _new() async {
    final typed = _q.text.trim();
    final isPhone = RegExp(r'^[0-9+\- ]{4,}$').hasMatch(typed);
    final c = await showClientForm(context,
        initial: Client(id: '', name: isPhone ? '' : typed, phone: isPhone ? typed : '', roles: {if (widget.newRole.isNotEmpty) widget.newRole}));
    if (c != null && mounted) Navigator.pop(context, c);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _q,
          autofocus: true,
          onChanged: (_) => _load(),
          decoration: ThemeManager.field(Loc.t('Search name or phone', 'نام یا فون تلاش کریں'), icon: Icons.search),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _new,
          icon: Icon(Icons.person_add_alt_1, color: pal.gold),
          label: Text(Loc.t('Add new client', 'نیا کلائنٹ')),
        ),
        const SizedBox(height: 6),
        for (final c in _list.take(40))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: InitialsAvatar(c.name),
            title: Text(c.name, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700)),
            subtitle: Text([c.phone, ...c.roles.map(Labels.role)].where((e) => e.isNotEmpty).join(' · '), style: TextStyle(color: pal.muted, fontSize: 12)),
            onTap: () => Navigator.pop(context, c),
          ),
      ]);
}

class InitialsAvatar extends StatelessWidget {
  final String name;
  final double size;
  const InitialsAvatar(this.name, {super.key, this.size = 42});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: pal.goldSoft, border: Border.all(color: pal.gold.withValues(alpha: 0.5))),
        child: Text(Fmt.initials(name), style: TextStyle(color: pal.gold, fontWeight: FontWeight.w800, fontSize: size * 0.35)),
      );
}

/// Client add / edit. Wapas: mehfooz client.
Future<Client?> showClientForm(BuildContext context, {Client? initial}) => showGymSheet<Client>(
      context,
      title: (initial?.id ?? '').isEmpty ? Loc.t('New client', 'نیا کلائنٹ') : Loc.t('Edit client', 'کلائنٹ میں ترمیم'),
      builder: (_) => _ClientForm(initial ?? const Client(id: '', name: '')),
    );

class _ClientForm extends StatefulWidget {
  final Client c;
  const _ClientForm(this.c);

  @override
  State<_ClientForm> createState() => _ClientFormState();
}

class _ClientFormState extends State<_ClientForm> {
  late final _name = TextEditingController(text: widget.c.name);
  late final _father = TextEditingController(text: widget.c.fatherName);
  late final _phone = TextEditingController(text: widget.c.phone);
  late final _phone2 = TextEditingController(text: widget.c.phone2);
  late final _cnic = TextEditingController(text: Perm.canManage ? widget.c.cnic : '');
  late final _address = TextEditingController(text: widget.c.address);
  late final _notes = TextEditingController(text: widget.c.notes);
  late final Set<String> _roles = {...widget.c.roles};
  late bool _more = widget.c.id.isNotEmpty;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _father, _phone, _phone2, _cnic, _address, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final same = await ClientRepo.byPhone(_phone.text, exceptId: widget.c.id);
      if (same != null && mounted) {
        final useOld = await confirm(context, Loc.t('This number is already saved', 'یہ نمبر پہلے سے محفوظ ہے'),
            Loc.t('${same.name} (${same.code}) has this number. Open that client instead?', '${same.name} (${same.code}) کا یہی نمبر ہے۔ وہی کلائنٹ استعمال کریں؟'),
            yes: Loc.t('Use ${same.name}', '${same.name} چنیں'));
        if (useOld && mounted) {
          Navigator.pop(context, same);
          return;
        }
        if (mounted) return; // number theek karein
      }
      final id = await ClientRepo.save(Client(
        id: widget.c.id,
        name: _name.text,
        fatherName: _father.text,
        phone: _phone.text,
        phone2: _phone2.text,
        // Staff ko CNIC dikhta nahi — khali chhora ho to purana rahe.
        cnic: !Perm.canManage && _cnic.text.trim().isEmpty ? widget.c.cnic : _cnic.text,
        address: _address.text,
        notes: _notes.text,
        roles: _roles,
      ));
      final saved = await ClientRepo.get(id);
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
            controller: _name,
            autofocus: widget.c.name.isEmpty,
            textCapitalization: TextCapitalization.words,
            decoration: ThemeManager.field(Loc.t('Name', 'نام'), icon: Icons.person_outline)),
        const SizedBox(height: 10),
        TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: ThemeManager.field(Loc.t('Phone / WhatsApp', 'فون / واٹس ایپ'),
                icon: Icons.phone_outlined, suffix: ContactPickButton(phone: _phone, name: _name, color: pal.gold))),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final r in Labels.options(Labels.roles))
            FilterChip(
              label: Text(r.$2),
              selected: _roles.contains(r.$1),
              selectedColor: pal.goldSoft,
              checkmarkColor: pal.gold,
              onSelected: (v) => setState(() => v ? _roles.add(r.$1) : _roles.remove(r.$1)),
            ),
        ]),
        if (!_more)
          TextButton(onPressed: () => setState(() => _more = true), child: Text(Loc.t('More details (CNIC, address)', 'مزید تفصیل (شناختی کارڈ، پتہ)')))
        else ...[
          const SizedBox(height: 12),
          TextField(controller: _father, decoration: ThemeManager.field(Loc.t('Father / husband name', 'والد / شوہر کا نام'))),
          const SizedBox(height: 10),
          Pair(
            TextField(controller: _phone2, keyboardType: TextInputType.phone, decoration: ThemeManager.field(Loc.t('Second phone', 'دوسرا فون'))),
            TextField(
                controller: _cnic,
                keyboardType: TextInputType.number,
                decoration: ThemeManager.field(!Perm.canManage && widget.c.cnic.isNotEmpty ? Loc.t('CNIC (saved)', 'شناختی کارڈ (محفوظ)') : Loc.t('CNIC', 'شناختی کارڈ'))),
          ),
          const SizedBox(height: 10),
          TextField(controller: _address, decoration: ThemeManager.field(Loc.t('Address', 'پتہ'))),
          const SizedBox(height: 10),
          TextField(controller: _notes, minLines: 1, maxLines: 4, decoration: ThemeManager.field(Loc.t('Notes', 'نوٹ'))),
        ],
        const SizedBox(height: 16),
        GoldButton(label: Loc.t('SAVE', 'محفوظ کریں'), busy: _busy, onPressed: _save),
      ]);
}

Widget statusPill(Property p) {
  final (c, s) = switch (p.status) {
    'available' => (pal.green, pal.greenSoft),
    'token' => (pal.amber, pal.amberSoft),
    'sold' || 'rented' => (pal.blue, pal.blueSoft),
    _ => (pal.muted, pal.cardAlt),
  };
  return Pill(Labels.propertyStatus(p.status), color: c, soft: s);
}

Widget dealPill(Deal d) {
  final (c, s) = switch (d.status) {
    'open' => (pal.amber, pal.amberSoft),
    'completed' => (pal.green, pal.greenSoft),
    _ => (pal.red, pal.redSoft),
  };
  return Pill(Labels.dealStatus(d.status), color: c, soft: s);
}

/// Search + filter wali fehrist ka darmiyan ka column (PC par bhi parhne ke qabil chaurai).
class PageList extends StatelessWidget {
  final List<Widget> children;
  const PageList({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 96), children: children),
        ),
      );
}

FloatingActionButton addButton(String label, VoidCallback onTap) => FloatingActionButton.extended(
      heroTag: null,
      backgroundColor: pal.goldFill,
      foregroundColor: pal.onGold,
      onPressed: onTap,
      icon: const Icon(Icons.add),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
    );
