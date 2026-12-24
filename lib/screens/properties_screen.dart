import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../db/property_repo.dart';
import '../db/user_repository.dart';
import '../models/property_models.dart';
import '../services/matcher.dart';
import '../services/messaging.dart';
import '../services/perm.dart';
import '../services/photo_service.dart';
import '../theme/theme_manager.dart';
import '../utils/desktop_layout.dart';
import '../utils/fmt.dart';
import '../utils/loc.dart';
import '../widgets/common.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'clients_screen.dart';
import 'deals_screen.dart';
import 'matches_screen.dart';

class PropertiesScreen extends StatefulWidget {
  const PropertiesScreen({super.key});

  @override
  State<PropertiesScreen> createState() => _PropertiesScreenState();
}

class _PropertiesScreenState extends State<PropertiesScreen> with AutoRefresh {
  final _q = TextEditingController();
  String _status = 'available', _purpose = '', _type = '';
  List<Property>? _list;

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
    final key = '${_q.text}|$_status|$_purpose|$_type';
    final l = await PropertyRepo.list(query: _q.text, status: _status, purpose: _purpose, type: _type);
    if (mounted && key == '${_q.text}|$_status|$_purpose|$_type') setState(() => _list = l);
  }

  void _set(VoidCallback f) {
    setState(f);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final filtered = _q.text.isNotEmpty || _purpose.isNotEmpty || _type.isNotEmpty || _status != 'available';
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: gymAppBar(Loc.t('Properties', 'پراپرٹیز'), subtitle: list == null ? null : Loc.t('${list.length} shown', '${list.length} دکھائی گئیں')),
      floatingActionButton: addButton(Loc.t('Add property', 'پراپرٹی شامل کریں'), () => push(context, const PropertyFormScreen())),
      body: PageList(children: [
        TextField(
          controller: _q,
          onChanged: (_) => _load(),
          decoration: ThemeManager.field(Loc.t('Search area, owner or number', 'علاقہ، مالک یا نمبر تلاش کریں'), icon: Icons.search),
        ),
        const SizedBox(height: 10),
        ChoiceChips<String>(
            options: [...Labels.options(Labels.propertyStatuses), ('', Loc.t('All', 'سب'))], value: _status, onChanged: (v) => _set(() => _status = v)),
        const SizedBox(height: 8),
        ChoiceChips<String>(
            options: [('', Loc.t('Sale + rent', 'فروخت + کرایہ')), ('sale', Labels.purpose('sale')), ('rent', Labels.purpose('rent'))],
            value: _purpose,
            onChanged: (v) => _set(() => _purpose = v)),
        const SizedBox(height: 8),
        ChoiceChips<String>(
            options: [('', Loc.t('All types', 'تمام اقسام')), ...Labels.options(Labels.types)], value: _type, onChanged: (v) => _set(() => _type = v)),
        const SizedBox(height: 14),
        if (list == null)
          Padding(padding: const EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: pal.gold)))
        else if (list.isEmpty)
          EmptyState(
            icon: Icons.home_work_outlined,
            title: filtered ? Loc.t('Nothing matches this search', 'اس تلاش پر کچھ نہیں ملا') : Loc.t('No property yet', 'ابھی کوئی پراپرٹی نہیں'),
            subtitle: filtered
                ? Loc.t('Change the filters above.', 'اوپر فلٹر بدلیں۔')
                : Loc.t('Add one and the app will find buyers for it.', 'پراپرٹی شامل کریں، ایپ خود خریدار ڈھونڈے گی۔'),
          )
        else
          for (final p in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: PropertyCard(p)),
      ]),
    );
  }
}

class PropertyCard extends StatelessWidget {
  final Property p;
  const PropertyCard(this.p, {super.key});

  @override
  Widget build(BuildContext context) => PCard(
        padding: const EdgeInsets.all(12),
        onTap: () => push(context, PropertyDetailScreen(p.id)),
        child: Row(children: [
          PropertyThumb(propertyId: p.id, type: p.type, hasPhoto: p.photoCount > 0),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.heading, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w800, fontSize: 15.5)),
              const SizedBox(height: 2),
              Text(p.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.muted, fontSize: 13)),
              const SizedBox(height: 6),
              Text(p.demandText, style: TextStyle(color: pal.gold, fontWeight: FontWeight.w900, fontSize: 15)),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            statusPill(p),
            const SizedBox(height: 8),
            Text('${p.code} · ${Labels.purpose(p.purpose)}', style: TextStyle(color: pal.muted, fontSize: 11.5)),
          ]),
        ]),
      );
}

// ================================================================= form

class PropertyFormScreen extends StatefulWidget {
  final Property? initial;
  final Client? owner;
  const PropertyFormScreen({super.key, this.initial, this.owner});

  @override
  State<PropertyFormScreen> createState() => _PropertyFormScreenState();
}

class _PropertyFormScreenState extends State<PropertyFormScreen> {
  late final Property i = widget.initial ?? Property(id: '', marlaSqft: GymSettings.marlaSqft);
  late String _purpose = i.purpose, _type = i.type, _unit = i.unit;
  late double _marla = i.marlaSqft;
  late final _title = TextEditingController(text: i.title);
  late final _area = TextEditingController(text: i.area);
  late final _address = TextEditingController(text: i.address);
  late final _city = TextEditingController(text: i.city);
  late final _size = TextEditingController(text: i.size > 0 ? Fmt.plain(i.size) : '');
  late final _demand = TextEditingController(text: i.demand > 0 ? Fmt.plain(i.demand) : '');
  late final _min = TextEditingController(text: i.minPrice > 0 ? Fmt.plain(i.minPrice) : '');
  late final _beds = TextEditingController(text: i.beds > 0 ? '${i.beds}' : '');
  late final _features = TextEditingController(text: i.features);
  late final _map = TextEditingController(text: i.mapUrl);
  late final _notes = TextEditingController(text: i.notes);
  Client? _owner;
  List<String> _areas = [];
  bool _busy = false;

  bool get _hasBeds => _type == 'house' || _type == 'flat';

  @override
  void initState() {
    super.initState();
    _owner = widget.owner;
    _init();
  }

  Future<void> _init() async {
    final a = await PropertyRepo.knownAreas();
    final o = i.ownerId == null ? _owner : await ClientRepo.get(i.ownerId!);
    if (mounted) {
      setState(() {
        _areas = a;
        _owner = o;
      });
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _area, _address, _city, _size, _demand, _min, _beds, _features, _map, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final id = await PropertyRepo.save(Property(
        id: i.id,
        purpose: _purpose,
        type: _type,
        title: _title.text,
        area: _area.text,
        address: _address.text,
        city: _city.text,
        size: Fmt.toDouble(_size.text),
        unit: _unit,
        marlaSqft: _marla,
        demand: Fmt.toDouble(_demand.text),
        minPrice: Fmt.toDouble(_min.text),
        beds: _hasBeds ? Fmt.toInt(_beds.text) : 0,
        features: _features.text,
        mapUrl: _map.text,
        ownerId: _owner?.id,
        notes: _notes.text,
      ));
      if (!mounted) return;
      if (i.id.isEmpty) {
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => PropertyDetailScreen(id)));
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = i.id.isNotEmpty && !i.isAvailable; // saude ke dauran sale <-> rent nahi
    final typed = _area.text.trim().toLowerCase();
    final hints = _areas.where((a) => a.toLowerCase() != typed && (typed.isEmpty || a.toLowerCase().contains(typed))).take(8).toList();
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: gymAppBar(i.id.isEmpty ? Loc.t('Add property', 'پراپرٹی شامل کریں') : Loc.t('Edit ${i.code}', '${i.code} میں ترمیم')),
      body: PageList(children: [
        if (!locked)
          ChoiceChips<String>(
              options: [('sale', Loc.t('For sale', 'برائے فروخت')), ('rent', Loc.t('For rent', 'برائے کرایہ'))],
              value: _purpose,
              onChanged: (v) => setState(() => _purpose = v)),
        const SizedBox(height: 10),
        ChoiceChips<String>(options: Labels.options(Labels.types), value: _type, onChanged: (v) => setState(() => _type = v)),
        FormLabel(Loc.t('Where is it?', 'کہاں ہے؟')),
        TextField(
            controller: _area,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            decoration: ThemeManager.field(Loc.t('Area / society', 'علاقہ / سوسائٹی'), icon: Icons.place_outlined)),
        if (hints.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 8, runSpacing: 6, children: [
              for (final a in hints)
                ActionChip(label: Text(a), onPressed: () => setState(() => _area.text = a)),
            ]),
          ),
        const SizedBox(height: 10),
        Pair(
          TextField(controller: _address, decoration: ThemeManager.field(Loc.t('Plot no / street', 'پلاٹ نمبر / گلی'))),
          TextField(controller: _city, textCapitalization: TextCapitalization.words, decoration: ThemeManager.field(Loc.t('City', 'شہر'))),
        ),
        FormLabel(Loc.t('Size', 'رقبہ')),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 110,
            child: TextField(
                controller: _size,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: ThemeManager.field(Loc.t('Size', 'رقبہ'))),
          ),
          const SizedBox(width: 10),
          Expanded(child: ChoiceChips<String>(options: Labels.options(Labels.units), value: _unit, onChanged: (v) => setState(() => _unit = v))),
        ]),
        if (_unit == 'marla' || _unit == 'kanal') ...[
          const SizedBox(height: 10),
          Row(children: [
            Text(Loc.t('1 marla =', '1 مرلہ ='), style: TextStyle(color: pal.muted)),
            const SizedBox(width: 10),
            Expanded(
              child: ChoiceChips<double>(
                options: [
                  (225, '225 sq ft'),
                  (272.25, '272.25 sq ft'),
                  if (_marla != 225 && _marla != 272.25) (_marla, '${Fmt.area(_marla)} sq ft'),
                ],
                value: _marla,
                onChanged: (v) => setState(() => _marla = v),
              ),
            ),
          ]),
        ],
        FormLabel(Loc.t('Price', 'قیمت')),
        AmountField(controller: _demand, label: _purpose == 'rent' ? Loc.t('Monthly rent', 'ماہانہ کرایہ') : Loc.t('Demand', 'ڈیمانڈ')),
        if (Perm.canSeeMinPrice) ...[
          const SizedBox(height: 10),
          AmountField(controller: _min, label: Loc.t('Lowest the owner will take (private)', 'مالک کی آخری قیمت (خفیہ)')),
        ],
        FormLabel(Loc.t('Owner', 'مالک')),
        ClientField(
            label: Loc.t('Owner', 'مالک'),
            value: _owner,
            newRole: _purpose == 'rent' ? 'landlord' : 'seller',
            onChanged: (c) => setState(() => _owner = c)),
        FormLabel(Loc.t('More details (optional)', 'مزید تفصیل (اختیاری)')),
        TextField(controller: _title, decoration: ThemeManager.field(Loc.t('Short name, e.g. Corner house near park', 'مختصر نام، مثلاً پارک کے پاس کارنر مکان'))),
        const SizedBox(height: 10),
        if (_hasBeds) ...[
          TextField(controller: _beds, keyboardType: TextInputType.number, decoration: ThemeManager.field(Loc.t('Bedrooms', 'بیڈ روم'), icon: Icons.bed_outlined)),
          const SizedBox(height: 10),
        ],
        TextField(controller: _features, decoration: ThemeManager.field(Loc.t('Features: corner, gas, 30 ft road…', 'خوبیاں: کارنر، گیس، 30 فٹ سڑک…'))),
        const SizedBox(height: 10),
        TextField(controller: _map, keyboardType: TextInputType.url, decoration: ThemeManager.field(Loc.t('Google Maps link', 'گوگل میپ لنک'), icon: Icons.map_outlined)),
        const SizedBox(height: 10),
        TextField(controller: _notes, minLines: 2, maxLines: 5, decoration: ThemeManager.field(Loc.t('Private notes', 'ذاتی نوٹ'))),
        const SizedBox(height: 20),
        GoldButton(label: Loc.t('SAVE PROPERTY', 'پراپرٹی محفوظ کریں'), busy: _busy, onPressed: _save),
      ]),
    );
  }
}

// ================================================================= detail

class PropertyDetailScreen extends StatefulWidget {
  final String id;
  const PropertyDetailScreen(this.id, {super.key});

  @override
  State<PropertyDetailScreen> createState() => _PropertyDetailScreenState();
}

class _PropertyDetailScreenState extends State<PropertyDetailScreen> with AutoRefresh {
  Property? _p;
  List<Match> _matches = [];
  List<Deal> _deals = [];
  final Map<String, Uint8List> _photos = {};
  bool _gone = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    final p = await PropertyRepo.get(widget.id);
    if (p == null) {
      if (mounted) setState(() => _gone = true);
      return;
    }
    final m = await MatchRepo.find(propertyId: widget.id);
    final d = Perm.canDeals ? await DealRepo.list(propertyId: widget.id) : <Deal>[];
    final ids = await PropertyRepo.photoIds(widget.id);
    final ph = <String, Uint8List>{};
    for (final id in ids) {
      final have = _photos[id];
      if (have != null) {
        ph[id] = have;
        continue;
      }
      try {
        final b = await PropertyRepo.photo(id);
        if (b != null) ph[id] = base64Decode(b);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _p = p;
      _matches = m;
      _deals = d;
      _photos
        ..clear()
        ..addAll(ph);
    });
  }

  Future<void> _addPhoto() async {
    if (_busy) return;
    var src = ImageSource.gallery;
    if (!isDesktopApp) {
      final s = await showGymSheet<ImageSource>(context,
          title: Loc.t('Add photo', 'تصویر شامل کریں'),
          builder: (ctx) => Column(children: [
                ListTile(
                    leading: Icon(Icons.photo_camera_outlined, color: pal.gold),
                    title: Text(Loc.t('Camera', 'کیمرہ')),
                    onTap: () => Navigator.pop(ctx, ImageSource.camera)),
                ListTile(
                    leading: Icon(Icons.photo_library_outlined, color: pal.gold),
                    title: Text(Loc.t('Gallery', 'گیلری')),
                    onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
              ]));
      if (s == null) return;
      src = s;
    }
    setState(() => _busy = true);
    final b64 = await PhotoService.pick(src);
    if (b64 != null && mounted) {
      await attempt(context, () => PropertyRepo.addPhoto(widget.id, b64));
      PhotoService.invalidate(widget.id);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _viewPhoto(String id, Uint8List b) => showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.black,
          insetPadding: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: InteractiveViewer(child: Image.memory(b, fit: BoxFit.contain))),
            Row(children: [
              if (Perm.canDelete)
                TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await attempt(context, () => PropertyRepo.removePhoto(id));
                    PhotoService.invalidate(widget.id);
                  },
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                  label: Text(Loc.t('Remove', 'ہٹائیں'), style: const TextStyle(color: Colors.redAccent)),
                ),
              const Spacer(),
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(Loc.t('Close', 'بند کریں'), style: const TextStyle(color: Colors.white))),
            ]),
          ]),
        ),
      );

  Future<void> _menu(String v) async {
    final p = _p!;
    switch (v) {
      case 'edit':
        await push(context, PropertyFormScreen(initial: p));
        break;
      case 'withdrawn' || 'available':
        await attempt(context, () => PropertyRepo.setStatus(p.id, v));
        break;
      case 'delete':
        if (await confirm(context, Loc.t('Delete ${p.code}?', '${p.code} مٹائیں؟'),
            Loc.t('The property and its photos will be removed from the list.', 'پراپرٹی اور اس کی تصویریں فہرست سے ہٹ جائیں گی۔'),
            yes: Loc.t('Delete', 'مٹائیں'), danger: true)) {
          if (!mounted) return;
          final ok = await attempt(context, () => PropertyRepo.delete(p.id));
          if (ok && mounted) Navigator.pop(context);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) {
      return Scaffold(
        backgroundColor: pal.bg,
        appBar: gymAppBar(''),
        body: _gone
            ? EmptyState(icon: Icons.home_work_outlined, title: Loc.t('This property was deleted', 'یہ پراپرٹی مٹا دی گئی'))
            : Center(child: CircularProgressIndicator(color: pal.gold)),
      );
    }
    final fresh = _matches.where((m) => m.outcome.isEmpty).length;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: gymAppBar(p.code, subtitle: Loc.t('Listed ${Fmt.date(p.listedOn)}', 'اندراج ${Fmt.date(p.listedOn)}'), actions: [
        IconButton(
            tooltip: Loc.t('Share details', 'تفصیل شیئر کریں'),
            icon: Icon(Icons.share_outlined, color: pal.gold),
            onPressed: () => Messaging.share(context, Messaging.propertyText(p))),
        PopupMenuButton<String>(
          color: pal.card,
          onSelected: _menu,
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', child: Text(Loc.t('Edit', 'ترمیم'))),
            if (p.isAvailable) PopupMenuItem(value: 'withdrawn', child: Text(Loc.t('Owner withdrew it', 'مالک نے واپس لے لی'))),
            if (p.status == 'withdrawn' || p.status == 'rented' || p.status == 'sold')
              PopupMenuItem(value: 'available', child: Text(Loc.t('Make available again', 'دوبارہ دستیاب کریں'))),
            if (Perm.canDelete) PopupMenuItem(value: 'delete', child: Text(Loc.t('Delete', 'مٹائیں'), style: TextStyle(color: pal.red))),
          ],
        ),
      ]),
      body: PageList(children: [
        HeroHeader(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(p.heading, style: TextStyle(color: pal.onHeader, fontSize: 21, fontWeight: FontWeight.w900))),
              const SizedBox(width: 8),
              statusPill(p),
            ]),
            const SizedBox(height: 4),
            Text([p.address, p.place].where((e) => e.isNotEmpty).join(', '), style: TextStyle(color: pal.onHeader.withValues(alpha: 0.75))),
            const SizedBox(height: 14),
            Text(p.demandText, style: TextStyle(color: pal.headerGold, fontSize: 28, fontWeight: FontWeight.w900)),
            if (Perm.canSeeMinPrice && p.minPrice > 0)
              Text(Loc.t('Owner will take ${Fmt.price(p.minPrice)} (private)', 'مالک کی آخری قیمت ${Fmt.price(p.minPrice)} (خفیہ)'),
                  style: TextStyle(color: pal.onHeader.withValues(alpha: 0.75), fontSize: 13)),
          ]),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 96,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final e in _photos.entries)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: GestureDetector(
                  onTap: () => _viewPhoto(e.key, e.value),
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(14), child: Image.memory(e.value, width: 124, height: 96, fit: BoxFit.cover, cacheWidth: 372)),
                ),
              ),
            if (_photos.length < PropertyRepo.maxPhotos)
              InkWell(
                onTap: _addPhoto,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 124,
                  decoration: BoxDecoration(color: pal.cardAlt, borderRadius: BorderRadius.circular(14), border: Border.all(color: pal.border)),
                  child: _busy
                      ? Center(child: CircularProgressIndicator(color: pal.gold))
                      : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.add_a_photo_outlined, color: pal.gold),
                          const SizedBox(height: 6),
                          Text(Loc.t('Add photo', 'تصویر'), style: TextStyle(color: pal.muted, fontSize: 12)),
                        ]),
                ),
              ),
          ]),
        ),
        if (p.isAvailable && Perm.canDeals) ...[
          const SizedBox(height: 14),
          GoldButton(label: Loc.t('MAKE A DEAL', 'سودا کریں'), icon: Icons.handshake_outlined, onPressed: () => push(context, DealFormScreen(property: p))),
        ],
        if (p.isAvailable) ...[
          SectionTitle(Loc.t('Interested clients ($fresh new)', 'خواہشمند کلائنٹ ($fresh نئے)')),
          if (_matches.isEmpty)
            PCard(
                child: Text(
                    Loc.t('No saved requirement fits this property yet. It will show here as soon as one does.',
                        'ابھی کسی کلائنٹ کی مانگ اس سے نہیں ملتی۔ ملتے ہی یہاں نظر آئے گی۔'),
                    style: TextStyle(color: pal.muted)))
          else
            for (final m in _matches.take(20)) Padding(padding: const EdgeInsets.only(bottom: 10), child: MatchCard(m, showProperty: false)),
        ],
        if (_deals.isNotEmpty) ...[
          SectionTitle(Loc.t('Deals', 'سودے')),
          for (final d in _deals) Padding(padding: const EdgeInsets.only(bottom: 10), child: DealCard(d)),
        ],
        SectionTitle(Loc.t('Details', 'تفصیل')),
        PCard(
          child: Column(children: [
            InfoRow(Loc.t('Type', 'قسم'), '${Labels.type(p.type)} · ${Labels.purpose(p.purpose)}'),
            InfoRow(
                Loc.t('Size', 'رقبہ'),
                p.size <= 0
                    ? ''
                    : '${p.sizeText}  (${Fmt.number(LandSize.sqft(p.size, p.unit, p.marlaSqft))} sq ft)'),
            if (p.beds > 0) InfoRow(Loc.t('Bedrooms', 'بیڈ روم'), '${p.beds}'),
            if (p.features.isNotEmpty) InfoRow(Loc.t('Features', 'خوبیاں'), p.features),
            if (p.notes.isNotEmpty) InfoRow(Loc.t('Private notes', 'ذاتی نوٹ'), p.notes),
            if (p.mapUrl.startsWith('http'))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                    onPressed: () async {
                      final u = Uri.tryParse(p.mapUrl);
                      if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
                    },
                    icon: Icon(Icons.map_outlined, color: pal.gold),
                    label: Text(Loc.t('Open map', 'نقشہ کھولیں'), style: TextStyle(color: pal.gold))),
              ),
          ]),
        ),
        SectionTitle(Loc.t('Owner', 'مالک')),
        PCard(
          onTap: p.ownerId == null ? null : () => push(context, ClientDetailScreen(p.ownerId!)),
          child: p.ownerId == null
              ? Text(Loc.t('No owner saved. Add one from Edit.', 'مالک درج نہیں۔ ترمیم سے شامل کریں۔'), style: TextStyle(color: pal.muted))
              : Row(children: [
                  InitialsAvatar(p.ownerName),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.ownerName, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w800)),
                      Text(p.ownerPhone, style: TextStyle(color: pal.muted)),
                    ]),
                  ),
                  IconButton(
                      tooltip: Loc.t('Call', 'کال'),
                      onPressed: () => Messaging.call(context, p.ownerPhone),
                      icon: Icon(Icons.call_outlined, color: pal.green)),
                ]),
        ),
      ]),
    );
  }
}
