import 'package:flutter/material.dart';

import '../db/property_repo.dart';
import '../db/user_repository.dart';
import '../models/property_models.dart';
import '../services/messaging.dart';
import '../services/pdf_service.dart';
import '../services/perm.dart';
import '../theme/theme_manager.dart';
import '../utils/fmt.dart';
import '../utils/loc.dart';
import '../widgets/common.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'clients_screen.dart';
import 'properties_screen.dart';

class DealsScreen extends StatefulWidget {
  final String initialStatus;
  const DealsScreen({super.key, this.initialStatus = 'open'});

  @override
  State<DealsScreen> createState() => _DealsScreenState();
}

class _DealsScreenState extends State<DealsScreen> with AutoRefresh {
  final _q = TextEditingController();
  late String _status = widget.initialStatus;
  List<Deal>? _list;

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
    final key = '${_q.text}|$_status';
    var l = await DealRepo.list(status: _status == 'due' ? '' : _status, query: _q.text);
    if (_status == 'due') l = l.where((d) => d.commDue > 0 || d.dealerDue > 0).toList();
    if (mounted && key == '${_q.text}|$_status') setState(() => _list = l);
  }

  Future<void> _new() async {
    final ps = await PropertyRepo.list(status: 'available');
    if (!mounted) return;
    if (ps.isEmpty) {
      toast(context, Loc.t('Add an available property first', 'پہلے کوئی دستیاب پراپرٹی شامل کریں'));
      return;
    }
    final p = await showGymSheet<Property>(context,
        title: Loc.t('Which property?', 'کون سی پراپرٹی؟'), builder: (_) => _PropertyPicker(ps));
    if (p != null && mounted) push(context, DealFormScreen(property: p));
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: gymAppBar(Loc.t('Deals', 'سودے')),
      floatingActionButton: addButton(Loc.t('New deal', 'نیا سودا'), _new),
      body: PageList(children: [
        TextField(controller: _q, onChanged: (_) => _load(), decoration: ThemeManager.field(Loc.t('Search deal, name or area', 'سودا، نام یا علاقہ'), icon: Icons.search)),
        const SizedBox(height: 10),
        ChoiceChips<String>(
          options: [...Labels.options(Labels.dealStatuses), ('due', Loc.t('Commission due', 'کمیشن باقی')), ('', Loc.t('All', 'سب'))],
          value: _status,
          onChanged: (v) {
            setState(() => _status = v);
            _load();
          },
        ),
        const SizedBox(height: 14),
        if (list == null)
          Center(child: CircularProgressIndicator(color: pal.gold))
        else if (list.isEmpty)
          EmptyState(icon: Icons.handshake_outlined, title: Loc.t('No deal here', 'یہاں کوئی سودا نہیں'))
        else
          for (final d in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: DealCard(d)),
      ]),
    );
  }
}

class _PropertyPicker extends StatefulWidget {
  final List<Property> all;
  const _PropertyPicker(this.all);

  @override
  State<_PropertyPicker> createState() => _PropertyPickerState();
}

class _PropertyPickerState extends State<_PropertyPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final l = widget.all.where((p) => '${p.code} ${p.heading} ${p.place} ${p.address} ${p.ownerName}'.toLowerCase().contains(q)).take(40);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(onChanged: (v) => setState(() => _q = v), decoration: ThemeManager.field(Loc.t('Search', 'تلاش'), icon: Icons.search)),
      for (final p in l)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: PropertyThumb(propertyId: p.id, type: p.type, hasPhoto: p.photoCount > 0, size: 44),
          title: Text(p.heading, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700)),
          subtitle: Text('${p.code} · ${p.place}', style: TextStyle(color: pal.muted, fontSize: 12.5)),
          trailing: Text(Fmt.lakh(p.demand), style: TextStyle(color: pal.gold, fontWeight: FontWeight.w800)),
          onTap: () => Navigator.pop(context, p),
        ),
    ]);
  }
}

class DealCard extends StatelessWidget {
  final Deal d;
  const DealCard(this.d, {super.key});

  @override
  Widget build(BuildContext context) => PCard(
        onTap: () => push(context, DealDetailScreen(d.id)),
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text('${d.property.heading}, ${d.property.area}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w800, fontSize: 15.5))),
            const SizedBox(width: 8),
            dealPill(d),
          ]),
          const SizedBox(height: 4),
          Text('${d.sellerName}  →  ${d.buyerName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.muted)),
          const SizedBox(height: 8),
          Row(children: [
            Text(Fmt.price(d.price), style: TextStyle(color: pal.gold, fontWeight: FontWeight.w900, fontSize: 16)),
            const Spacer(),
            Text(d.isOpen && d.transferDate.isNotEmpty ? Loc.t('Transfer ${Fmt.date(d.transferDate)}', 'ٹرانسفر ${Fmt.date(d.transferDate)}') : Fmt.date(d.dealDate),
                style: TextStyle(color: pal.muted, fontSize: 12.5)),
          ]),
          if (d.commDue > 0 || d.balance > 0) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              if (d.isOpen && d.balance > 0) Pill(Loc.t('Balance ${Fmt.lakh(d.balance)}', 'باقی ${Fmt.lakh(d.balance)}'), color: pal.amber, soft: pal.amberSoft),
              if (d.commDue > 0) Pill(Loc.t('Commission due ${Fmt.lakh(d.commDue)}', 'کمیشن باقی ${Fmt.lakh(d.commDue)}'), color: pal.red, soft: pal.redSoft),
            ]),
          ],
        ]),
      );
}

// ================================================================= form

class DealFormScreen extends StatefulWidget {
  final Property property;
  final Requirement? requirement;
  final Deal? edit;
  const DealFormScreen({super.key, required this.property, this.requirement, this.edit});

  @override
  State<DealFormScreen> createState() => _DealFormScreenState();
}

class _DealFormScreenState extends State<DealFormScreen> {
  Property get p => widget.property;
  Deal? get e => widget.edit;
  bool get _rent => (e?.purpose ?? p.purpose) == 'rent';
  static String _n(double v) => v > 0 ? Fmt.plain(v) : '';

  late final _price = TextEditingController(text: _n(e?.price ?? p.demand));
  late final _security = TextEditingController(text: _n(e?.security ?? 0));
  late final _cs = TextEditingController(text: _n(e?.commSeller ?? 0));
  late final _cb = TextEditingController(text: _n(e?.commBuyer ?? 0));
  late final _share = TextEditingController(text: _n(e?.dealerShare ?? 0));
  late final _notes = TextEditingController(text: e?.notes ?? '');
  Client? _seller, _buyer, _dealer;
  late DateTime _date = Fmt.parseYmd(e?.dealDate) ?? Fmt.today();
  late DateTime? _transfer = Fmt.parseYmd(e?.transferDate);
  // User ne commission khud likhi? To qeemat badalne par na badlo.
  late bool _ownComm = e != null;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _autoComm();
    _init();
  }

  Future<void> _init() async {
    Future<Client?> get(String? id) async => id == null || id.isEmpty ? null : ClientRepo.get(id);
    final s = await get(e?.sellerId ?? p.ownerId);
    final b = await get(e?.buyerId ?? widget.requirement?.clientId);
    final d = await get(e?.dealerId);
    if (mounted) {
      setState(() {
        _seller = s;
        _buyer = b;
        _dealer = d;
      });
    }
  }

  void _autoComm() {
    if (_ownComm || _rent) return;
    final c = (Fmt.toDouble(_price.text) * GymSettings.commissionPct / 100).roundToDouble();
    _cs.text = _n(c);
    _cb.text = _n(c);
  }

  @override
  void dispose() {
    for (final c in [_price, _security, _cs, _cb, _share, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    final d = Deal(
      id: e?.id ?? '',
      purpose: _rent ? 'rent' : 'sale',
      propertyId: p.id,
      sellerId: _seller?.id ?? '',
      buyerId: _buyer?.id ?? '',
      // Talab tabhi jore jab khareedar wahi ho.
      requirementId: widget.requirement != null && widget.requirement!.clientId == _buyer?.id ? widget.requirement!.id : null,
      dealerId: _dealer?.id,
      price: Fmt.toDouble(_price.text),
      security: Fmt.toDouble(_security.text),
      dealDate: Fmt.ymd(_date),
      transferDate: _transfer == null ? '' : Fmt.ymd(_transfer!),
      commSeller: Fmt.toDouble(_cs.text),
      commBuyer: Fmt.toDouble(_cb.text),
      dealerShare: Fmt.toDouble(_share.text),
      notes: _notes.text,
    );
    try {
      if (e == null) {
        final id = await DealRepo.create(d);
        if (mounted) Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => DealDetailScreen(id)));
      } else {
        await DealRepo.edit(d);
        if (mounted) Navigator.pop(context);
      }
    } catch (err) {
      if (mounted) toast(context, errorText(err));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: pal.bg,
        appBar: gymAppBar(e == null ? Loc.t('New deal', 'نیا سودا') : Loc.t('Edit ${e!.code}', '${e!.code} میں ترمیم'), subtitle: '${p.code} · ${p.heading}, ${p.area}'),
        body: PageList(children: [
          if (e == null) ...[
            ClientField(
                label: _rent ? Loc.t('Landlord', 'مالک مکان') : Loc.t('Seller / owner', 'فروخت کنندہ / مالک'),
                value: _seller,
                newRole: _rent ? 'landlord' : 'seller',
                onChanged: (c) => setState(() => _seller = c)),
            const SizedBox(height: 10),
            ClientField(
                label: _rent ? Loc.t('Tenant', 'کرایہ دار') : Loc.t('Buyer', 'خریدار'),
                value: _buyer,
                newRole: _rent ? 'tenant' : 'buyer',
                onChanged: (c) => setState(() => _buyer = c)),
          ] else
            PCard(child: Text('${e!.sellerName}  →  ${e!.buyerName}', style: TextStyle(color: pal.ink, fontWeight: FontWeight.w800))),
          FormLabel(_rent ? Loc.t('Rent', 'کرایہ') : Loc.t('Agreed price', 'طے شدہ قیمت')),
          AmountField(controller: _price, label: _rent ? Loc.t('Monthly rent', 'ماہانہ کرایہ') : Loc.t('Price', 'قیمت'), onChanged: (_) => _autoComm()),
          if (_rent) ...[const SizedBox(height: 10), AmountField(controller: _security, label: Loc.t('Security / advance', 'سیکیورٹی / ایڈوانس'))],
          FormLabel(Loc.t('Dates', 'تاریخیں')),
          DateField(label: Loc.t('Deal date', 'سودے کی تاریخ'), value: _date, last: Fmt.today().add(const Duration(days: 1)), onChanged: (d) => setState(() => _date = d)),
          const SizedBox(height: 10),
          if (_transfer == null)
            OutlinedButton.icon(
                onPressed: () => setState(() => _transfer = _date.add(const Duration(days: 30))),
                icon: Icon(Icons.event_available_outlined, color: pal.gold),
                label: Text(_rent ? Loc.t('Set handover date', 'قبضے کی تاریخ') : Loc.t('Set transfer date', 'ٹرانسفر کی تاریخ')))
          else
            DateField(
                label: _rent ? Loc.t('Handover date', 'قبضے کی تاریخ') : Loc.t('Transfer / registry date', 'ٹرانسفر / رجسٹری کی تاریخ'),
                value: _transfer!,
                onChanged: (d) => setState(() => _transfer = d)),
          FormLabel(Loc.t('Our commission', 'ہمارا کمیشن')),
          Pair(
            AmountField(controller: _cs, label: _rent ? Loc.t('From landlord', 'مالک مکان سے') : Loc.t('From seller', 'فروخت کنندہ سے'), onChanged: (_) => _ownComm = true),
            AmountField(controller: _cb, label: _rent ? Loc.t('From tenant', 'کرایہ دار سے') : Loc.t('From buyer', 'خریدار سے'), onChanged: (_) => _ownComm = true),
          ),
          FormLabel(Loc.t('Another dealer in this deal? (optional)', 'اس سودے میں دوسرا ڈیلر؟ (اختیاری)')),
          ClientField(label: Loc.t('Dealer', 'ڈیلر'), value: _dealer, newRole: 'dealer', onChanged: (c) => setState(() => _dealer = c)),
          if (_dealer != null) ...[
            const SizedBox(height: 10),
            AmountField(controller: _share, label: Loc.t('Their share of our commission', 'ہمارے کمیشن میں ان کا حصہ')),
          ],
          const SizedBox(height: 14),
          TextField(controller: _notes, minLines: 2, maxLines: 6, decoration: ThemeManager.field(Loc.t('Terms (printed on the slip)', 'شرائط (پرچی پر چھپیں گی)'))),
          const SizedBox(height: 20),
          GoldButton(label: e == null ? Loc.t('MAKE DEAL', 'سودا بنائیں') : Loc.t('SAVE', 'محفوظ کریں'), busy: _busy, onPressed: _save),
        ]),
      );
}

// ================================================================= detail

class DealDetailScreen extends StatefulWidget {
  final String id;
  const DealDetailScreen(this.id, {super.key});

  @override
  State<DealDetailScreen> createState() => _DealDetailScreenState();
}

class _DealDetailScreenState extends State<DealDetailScreen> with AutoRefresh {
  Deal? _d;
  List<DealPayment> _pays = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    final d = await DealRepo.get(widget.id);
    final p = await DealRepo.payments(widget.id);
    if (mounted) {
      setState(() {
        _d = d;
        _pays = p;
      });
    }
  }

  Future<String?> _askReason(String title, String hint, String yes) async {
    final c = TextEditingController();
    return showGymSheet<String>(context,
        title: title,
        builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(hint, style: TextStyle(color: pal.muted)),
              const SizedBox(height: 12),
              TextField(controller: c, autofocus: true, decoration: ThemeManager.field(Loc.t('Reason', 'وجہ'))),
              const SizedBox(height: 16),
              FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: pal.red, foregroundColor: Colors.white),
                  onPressed: () {
                    if (c.text.trim().isEmpty) {
                      toast(ctx, Loc.t('Write the reason', 'وجہ لکھیں'));
                      return;
                    }
                    Navigator.pop(ctx, c.text.trim());
                  },
                  child: Text(yes)),
            ]));
  }

  Future<void> _pay(String side, {bool refund = false}) async {
    final p = await showGymSheet<DealPayment>(context,
        title: refund
            ? Loc.t('Refund commission', 'کمیشن واپس')
            : switch (side) {
                'price' => Loc.t('Receive payment', 'رقم وصول'),
                'dealer' => Loc.t('Pay dealer', 'ڈیلر کو ادائیگی'),
                _ => Loc.t('Receive commission', 'کمیشن وصول'),
              },
        builder: (_) => _PayForm(deal: _d!, side: side, refund: refund));
    if (p != null && mounted) {
      await _load();
      if (mounted) _options(p);
    }
  }

  Future<void> _receipt(DealPayment p, {required bool print}) async {
    await attempt(context, () async {
      final bytes = await PdfService.receipt(_d!, p);
      print ? await PdfService.printPdf(bytes, p.receiptNo) : await PdfService.sharePdf(bytes, '${p.receiptNo}.pdf');
    });
  }

  Future<void> _slip({required bool print}) async {
    await attempt(context, () async {
      final d = _d!;
      final bytes = await PdfService.dealSlip(d, _pays, seller: await ClientRepo.get(d.sellerId), buyer: await ClientRepo.get(d.buyerId));
      print ? await PdfService.printPdf(bytes, d.code) : await PdfService.sharePdf(bytes, '${d.code}.pdf');
    });
  }

  void _options(DealPayment p) {
    final d = _d!;
    final phone = switch (p.side) { 'comm_seller' => d.sellerPhone, 'dealer' => '', _ => d.buyerPhone };
    showGymSheet<void>(context,
        title: '${p.receiptNo} · ${Fmt.money(p.amount.abs())}',
        builder: (ctx) {
          Widget tile(IconData i, String t, VoidCallback f, {Color? color}) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(i, color: color ?? pal.gold),
              title: Text(t, style: TextStyle(color: color ?? pal.ink, fontWeight: FontWeight.w700)),
              onTap: () {
                Navigator.pop(ctx);
                f();
              });
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (p.isVoid) Text(Loc.t('Void: ${p.voidReason}', 'منسوخ: ${p.voidReason}'), style: TextStyle(color: pal.red)),
            tile(Icons.print_outlined, Loc.t('Print receipt', 'رسید پرنٹ کریں'), () => _receipt(p, print: true)),
            tile(Icons.picture_as_pdf_outlined, Loc.t('Share PDF', 'پی ڈی ایف شیئر کریں'), () => _receipt(p, print: false)),
            if (!p.isVoid && phone.isNotEmpty)
              tile(Icons.chat_outlined, Loc.t('Send on WhatsApp', 'واٹس ایپ پر بھیجیں'), () => Messaging.whatsApp(context, phone, Messaging.receiptText(d, p))),
            if (!p.isVoid && p.held == 'office') ...[
              tile(Icons.arrow_outward, Loc.t('Given to the owner', 'مالک کو دے دی'), () => _release(p, true), color: pal.green),
              tile(Icons.undo, Loc.t('Returned to the buyer', 'خریدار کو واپس کی'), () => _release(p, false), color: pal.amber),
            ],
            if (!p.isVoid && Perm.canVoidPayment(p.paidOn) && (d.isOpen || !p.isPrice))
              tile(Icons.block, Loc.t('Wrong entry — void it', 'غلط انٹری — منسوخ کریں'), () async {
                final r = await _askReason(Loc.t('Void ${p.receiptNo}?', '${p.receiptNo} منسوخ کریں؟'),
                    Loc.t('It stays in the record but is no longer counted.', 'ریکارڈ میں رہے گی مگر حساب میں نہیں گنی جائے گی۔'), Loc.t('Void', 'منسوخ کریں'));
                if (r != null && mounted) await attempt(context, () => DealRepo.voidPayment(p, r));
              }, color: pal.red),
          ]);
        });
  }

  Future<void> _release(DealPayment p, bool toSeller) async {
    final d = _d!;
    if (!await confirm(
        context,
        toSeller ? Loc.t('Given to ${d.sellerName}?', '${d.sellerName} کو دے دی؟') : Loc.t('Returned to ${d.buyerName}?', '${d.buyerName} کو واپس کی؟'),
        Fmt.money(p.amount))) {
      return;
    }
    if (mounted) await attempt(context, () => DealRepo.releaseHeld(p, toSeller: toSeller));
  }

  Future<void> _complete() async {
    final d = _d!;
    final left = [
      if (d.balance > 0) Loc.t('Balance of ${Fmt.money(d.balance)} is not recorded as paid.', '${Fmt.money(d.balance)} کی ادائیگی درج نہیں۔'),
      if (d.commDue > 0) Loc.t('Commission of ${Fmt.money(d.commDue)} is still due. You can receive it later.', '${Fmt.money(d.commDue)} کمیشن باقی ہے۔ بعد میں بھی وصول ہو سکتا ہے۔'),
    ];
    if (!await confirm(
        context,
        Loc.t('Complete this deal?', 'سودا مکمل کریں؟'),
        [
          ...left,
          d.isRent ? Loc.t('The property will be marked rented.', 'پراپرٹی کرائے پر دکھائی جائے گی۔') : Loc.t('The property will be marked sold.', 'پراپرٹی فروخت شدہ ہو جائے گی۔')
        ].join('\n\n'),
        yes: Loc.t('Complete', 'مکمل کریں'))) {
      return;
    }
    if (mounted) await attempt(context, () => DealRepo.complete(d.id), done: Loc.t('Deal completed', 'سودا مکمل ہو گیا'));
  }

  Future<void> _cancel() async {
    final d = _d!;
    final r = await _askReason(
        Loc.t('Cancel ${d.code}?', '${d.code} منسوخ کریں؟'),
        Loc.t('The record stays and the property becomes available again.', 'ریکارڈ رہے گا اور پراپرٹی دوبارہ دستیاب ہو جائے گی۔'),
        Loc.t('Cancel deal', 'سودا منسوخ کریں'));
    if (r != null && mounted) await attempt(context, () => DealRepo.cancel(d.id, r));
  }

  Widget _party(String label, String id, String name, String phone, {required bool buyer}) {
    final d = _d!;
    final due = buyer ? d.commBuyerDue : d.commSellerDue;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => push(context, ClientDetailScreen(id)),
      leading: InitialsAvatar(name),
      title: Text(name, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w800)),
      subtitle: Text([label, phone].where((e) => e.isNotEmpty).join(' · '), style: TextStyle(color: pal.muted, fontSize: 12.5)),
      trailing: PopupMenuButton<String>(
        color: pal.card,
        icon: Icon(Icons.chat_outlined, color: pal.green),
        onSelected: (v) => v == 'call'
            ? Messaging.call(context, phone)
            : Messaging.whatsApp(context, phone, v == 'comm' ? Messaging.commissionText(d, fromBuyer: buyer) : Messaging.transferText(d, toBuyer: buyer)),
        itemBuilder: (_) => [
          PopupMenuItem(value: 'call', child: Text(Loc.t('Call', 'کال'))),
          if (d.isOpen && d.transferDate.isNotEmpty) PopupMenuItem(value: 'transfer', child: Text(Loc.t('Transfer date reminder', 'ٹرانسفر کی یاد دہانی'))),
          if (due > 0) PopupMenuItem(value: 'comm', child: Text(Loc.t('Commission reminder', 'کمیشن کی یاد دہانی'))),
        ],
      ),
    );
  }

  Widget _commRow(String label, double agreed, double got, double due, String side) {
    final d = _d!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700)),
            Text(Loc.t('${Fmt.number(got)} of ${Fmt.number(agreed)}', '${Fmt.number(agreed)} میں سے ${Fmt.number(got)}'), style: TextStyle(color: pal.muted, fontSize: 12.5)),
          ]),
        ),
        if (due > 0)
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 42)),
              onPressed: () => _pay(side),
              child: Text(side == 'dealer' ? Loc.t('Pay', 'ادا کریں') : Loc.t('Receive', 'وصول')))
        else if (d.cancelled && got > 0.5 && side != 'dealer')
          TextButton(onPressed: () => _pay(side, refund: true), child: Text(Loc.t('Refund', 'واپس کریں'), style: TextStyle(color: pal.amber)))
        else if (agreed > 0 && !d.cancelled)
          Pill(Loc.t('Clear', 'مکمل'), color: pal.green, soft: pal.greenSoft),
      ]),
    );
  }

  String _sideLabel(DealPayment p) => switch (p.side) {
        'price' => p.label.isEmpty ? Loc.t('Payment', 'ادائیگی') : p.label,
        'comm_seller' => p.isRefund ? Loc.t('Commission refund (owner)', 'کمیشن واپسی (مالک)') : Loc.t('Commission from owner', 'مالک سے کمیشن'),
        'comm_buyer' => p.isRefund ? Loc.t('Commission refund (buyer)', 'کمیشن واپسی (خریدار)') : Loc.t('Commission from buyer', 'خریدار سے کمیشن'),
        _ => Loc.t('Paid to dealer', 'ڈیلر کو ادا'),
      };

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return Scaffold(backgroundColor: pal.bg, appBar: gymAppBar(''), body: Center(child: CircularProgressIndicator(color: pal.gold)));
    final pct = d.total <= 0 ? 0.0 : (d.paid / d.total).clamp(0.0, 1.0).toDouble();
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: gymAppBar(d.code, subtitle: Loc.t('Made ${Fmt.date(d.dealDate)}', 'تاریخ ${Fmt.date(d.dealDate)}'), actions: [
        IconButton(tooltip: Loc.t('Print deal slip', 'سودے کی پرچی'), icon: Icon(Icons.print_outlined, color: pal.gold), onPressed: () => _slip(print: true)),
        PopupMenuButton<String>(
          color: pal.card,
          onSelected: (v) => switch (v) {
            'edit' => push(context, DealFormScreen(property: d.property, edit: d)),
            'pdf' => _slip(print: false),
            _ => _cancel(),
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'pdf', child: Text(Loc.t('Share slip (PDF)', 'پرچی شیئر کریں (PDF)'))),
            if (d.isOpen) PopupMenuItem(value: 'edit', child: Text(Loc.t('Edit deal', 'سودے میں ترمیم'))),
            if (d.isOpen) PopupMenuItem(value: 'cancel', child: Text(Loc.t('Cancel deal', 'سودا منسوخ'), style: TextStyle(color: pal.red))),
          ],
        ),
      ]),
      body: PageList(children: [
        HeroHeader(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: InkWell(
                    onTap: () => push(context, PropertyDetailScreen(d.propertyId)),
                    child: Text('${d.property.heading}, ${d.property.area}', style: TextStyle(color: pal.onHeader, fontSize: 18, fontWeight: FontWeight.w900))),
              ),
              const SizedBox(width: 8),
              dealPill(d),
            ]),
            const SizedBox(height: 12),
            Text(Fmt.price(d.price) + (d.isRent ? Loc.t(' / month', ' ماہانہ') : ''), style: TextStyle(color: pal.headerGold, fontSize: 28, fontWeight: FontWeight.w900)),
            if (d.isRent && d.security > 0) Text(Loc.t('+ ${Fmt.price(d.security)} security', '+ ${Fmt.price(d.security)} سیکیورٹی'), style: TextStyle(color: pal.onHeader)),
            const SizedBox(height: 12),
            ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: pct, minHeight: 8, color: pal.headerGold, backgroundColor: Colors.white.withValues(alpha: 0.12))),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text(Loc.t('Paid ${Fmt.lakh(d.paid)}', 'ادا ${Fmt.lakh(d.paid)}'), style: TextStyle(color: pal.onHeader))),
              Text(d.cancelled ? '' : Loc.t('Balance ${Fmt.lakh(d.balance)}', 'باقی ${Fmt.lakh(d.balance)}'), style: TextStyle(color: pal.onHeader, fontWeight: FontWeight.w800)),
            ]),
          ]),
        ),
        if (d.cancelled)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: PCard(borderColor: pal.red.withValues(alpha: 0.5), child: Text(Loc.t('Cancelled ${Fmt.date(d.closedOn)}: ${d.cancelReason}', 'منسوخ ${Fmt.date(d.closedOn)}: ${d.cancelReason}'), style: TextStyle(color: pal.ink)))),
        if (d.isOpen && d.transferDate.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: PCard(
              child: Row(children: [
                Icon(Icons.event_available_outlined, color: Fmt.daysLeft(d.transferDate) < 0 ? pal.red : pal.gold),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(d.isRent ? Loc.t('Handover ${Fmt.date(d.transferDate)}', 'قبضہ ${Fmt.date(d.transferDate)}') : Loc.t('Transfer ${Fmt.date(d.transferDate)}', 'ٹرانسفر ${Fmt.date(d.transferDate)}'),
                        style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700))),
                Text(dueText(d.transferDate), style: TextStyle(color: Fmt.daysLeft(d.transferDate) < 0 ? pal.red : pal.muted)),
              ]),
            ),
          ),
        if (d.held > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: PCard(
              borderColor: pal.amber.withValues(alpha: 0.6),
              child: Row(children: [
                Icon(Icons.lock_clock_outlined, color: pal.amber),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(Loc.t('${Fmt.money(d.held)} is held in the office for the owner. Tap the receipt below to hand it over.', '${Fmt.money(d.held)} دفتر میں امانت ہے۔ حوالے کرنے کے لیے نیچے رسید دبائیں۔'),
                        style: TextStyle(color: pal.ink))),
              ]),
            ),
          ),
        if (d.isOpen) ...[
          const SizedBox(height: 14),
          if (d.balance > 0) GoldButton(label: Loc.t('RECEIVE PAYMENT', 'رقم وصول کریں'), icon: Icons.payments_outlined, onPressed: () => _pay('price')),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: _complete, icon: Icon(Icons.task_alt, color: pal.green), label: Text(Loc.t('Complete deal', 'سودا مکمل کریں'))),
        ],
        SectionTitle(Loc.t('Our commission', 'ہمارا کمیشن')),
        PCard(
          child: Column(children: [
            _commRow(d.isRent ? Loc.t('From landlord', 'مالک مکان سے') : Loc.t('From seller', 'فروخت کنندہ سے'), d.commSeller, d.commSellerGot, d.commSellerDue, 'comm_seller'),
            _commRow(d.isRent ? Loc.t('From tenant', 'کرایہ دار سے') : Loc.t('From buyer', 'خریدار سے'), d.commBuyer, d.commBuyerGot, d.commBuyerDue, 'comm_buyer'),
            if (d.dealerShare > 0) ...[
              Divider(color: pal.border),
              _commRow(Loc.t('Share of ${d.dealerName}', '${d.dealerName} کا حصہ'), d.dealerShare, d.dealerPaid, d.dealerDue, 'dealer'),
            ],
          ]),
        ),
        SectionTitle(Loc.t('People', 'فریق')),
        PCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(children: [
            _party(d.isRent ? Loc.t('Landlord', 'مالک مکان') : Loc.t('Seller', 'فروخت کنندہ'), d.sellerId, d.sellerName, d.sellerPhone, buyer: false),
            _party(d.isRent ? Loc.t('Tenant', 'کرایہ دار') : Loc.t('Buyer', 'خریدار'), d.buyerId, d.buyerName, d.buyerPhone, buyer: true),
          ]),
        ),
        SectionTitle(Loc.t('Receipts', 'رسیدیں')),
        if (_pays.isEmpty)
          PCard(child: Text(Loc.t('No payment yet. Record the token first.', 'ابھی کوئی رقم نہیں۔ پہلے ٹوکن درج کریں۔'), style: TextStyle(color: pal.muted)))
        else
          PCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final p in _pays)
                ListTile(
                  onTap: () => _options(p),
                  title: Text(_sideLabel(p),
                      style: TextStyle(color: p.isVoid ? pal.muted : pal.ink, fontWeight: FontWeight.w700, decoration: p.isVoid ? TextDecoration.lineThrough : null)),
                  subtitle: Text(
                      [
                        Fmt.date(p.paidOn),
                        p.method,
                        p.receiptNo,
                        if (p.isVoid) Loc.t('void', 'منسوخ'),
                        if (!p.isVoid && p.held == 'office') Loc.t('held in office', 'دفتر میں امانت'),
                        if (!p.isVoid && p.held == 'returned') Loc.t('returned', 'واپس'),
                      ].join(' · '),
                      style: TextStyle(color: pal.muted, fontSize: 12)),
                  trailing: Text(Fmt.number(p.amount),
                      style: TextStyle(
                          color: p.isVoid || p.held == 'returned' ? pal.muted : (p.side == 'dealer' || p.isRefund ? pal.amber : (p.isPrice ? pal.ink : pal.green)),
                          fontWeight: FontWeight.w900,
                          decoration: p.isVoid ? TextDecoration.lineThrough : null)),
                ),
            ]),
          ),
        if (d.notes.isNotEmpty) ...[SectionTitle(Loc.t('Terms', 'شرائط')), PCard(child: Text(d.notes, style: TextStyle(color: pal.ink)))],
      ]),
    );
  }
}

/// "3 din baqi" / "2 din guzar gaye".
String dueText(String ymd) {
  final n = Fmt.daysLeft(ymd);
  if (n == 0) return Loc.t('Today', 'آج');
  if (n == 1) return Loc.t('Tomorrow', 'کل');
  return n > 0 ? Loc.t('in $n days', '$n دن باقی') : Loc.t('${-n} day${n == -1 ? '' : 's'} late', '${-n} دن اوپر');
}

class _PayForm extends StatefulWidget {
  final Deal deal;
  final String side;
  final bool refund;
  const _PayForm({required this.deal, required this.side, required this.refund});

  @override
  State<_PayForm> createState() => _PayFormState();
}

class _PayFormState extends State<_PayForm> {
  Deal get d => widget.deal;
  bool get _price => widget.side == 'price';
  double get _left => widget.refund
      ? (widget.side == 'comm_seller' ? d.commSellerGot : d.commBuyerGot)
      : switch (widget.side) { 'price' => d.balance, 'comm_seller' => d.commSellerDue, 'comm_buyer' => d.commBuyerDue, _ => d.dealerDue };

  late final _amount = TextEditingController(text: _price ? '' : Fmt.plain(_left));
  final _note = TextEditingController();
  late String _label = !_price ? '' : (d.paid > 0 ? 'Part payment' : (d.isRent ? 'Rent + security' : 'Token'));
  String _method = 'Cash';
  DateTime _date = Fmt.today();
  bool _held = false, _busy = false;

  static const _labels = <(String, String)>[
    ('Token', 'ٹوکن'),
    ('Bayana', 'بیعانہ'),
    ('Part payment', 'جزوی ادائیگی'),
    ('Final payment', 'آخری ادائیگی'),
  ];
  static const _rentLabels = <(String, String)>[('Token', 'ٹوکن'), ('Rent + security', 'کرایہ + سیکیورٹی'), ('Part payment', 'جزوی ادائیگی')];

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final p = await DealRepo.pay(
          dealId: d.id,
          side: widget.side,
          amount: Fmt.toDouble(_amount.text),
          label: _label,
          method: _method,
          paidOn: Fmt.ymd(_date),
          heldInOffice: _held,
          refund: widget.refund,
          note: _note.text);
      if (mounted) Navigator.pop(context, p);
    } catch (e) {
      if (mounted) {
        toast(context, errorText(e));
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.refund ? Loc.t('Received: ${Fmt.money(_left)}', 'وصول شدہ: ${Fmt.money(_left)}') : Loc.t('Left to pay: ${Fmt.money(_left)}', 'باقی: ${Fmt.money(_left)}'),
            style: TextStyle(color: pal.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        if (_price) ...[
          ChoiceChips<String>(
              options: [for (final l in d.isRent ? _rentLabels : _labels) (l.$1, Loc.t(l.$1, l.$2))], value: _label, onChanged: (v) => setState(() => _label = v)),
          const SizedBox(height: 12),
        ],
        AmountField(controller: _amount, label: Loc.t('Amount', 'رقم'), autofocus: _price),
        const SizedBox(height: 10),
        ChoiceChips<String>(options: [for (final m in paymentMethods) (m, m)], value: _method, onChanged: (v) => setState(() => _method = v)),
        const SizedBox(height: 10),
        DateField(label: Loc.t('Date', 'تاریخ'), value: _date, last: Fmt.today(), onChanged: (v) => setState(() => _date = v)),
        if (_price) ...[
          FormLabel(Loc.t('Who has this money now?', 'یہ رقم اب کس کے پاس ہے؟')),
          ChoiceChips<bool>(
              options: [(false, Loc.t('The owner', 'مالک کے پاس')), (true, Loc.t('Held in our office', 'ہمارے دفتر میں امانت'))],
              value: _held,
              onChanged: (v) => setState(() => _held = v)),
        ],
        const SizedBox(height: 10),
        TextField(controller: _note, decoration: ThemeManager.field(Loc.t('Note (cheque no etc.)', 'نوٹ (چیک نمبر وغیرہ)'))),
        const SizedBox(height: 16),
        GoldButton(label: widget.refund ? Loc.t('SAVE REFUND', 'واپسی محفوظ کریں') : Loc.t('SAVE & MAKE RECEIPT', 'محفوظ کریں اور رسید بنائیں'), busy: _busy, onPressed: _save),
      ]);
}
