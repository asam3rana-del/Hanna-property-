import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../app_info.dart';
import '../db/user_repository.dart';
import '../models/property_models.dart';
import '../utils/fmt.dart';
import '../utils/pdf_urdu.dart';

/// Raqam ki raseed (A5) aur saude ki parchi (A4).
class PdfService {
  PdfService._();

  static const _gold = PdfColor.fromInt(0xFF9A7420);
  static const _teal = PdfColor.fromInt(0xFF0B4A4F);
  static const _tint = PdfColor.fromInt(0xFFE8F1F1);
  static const _black = PdfColor.fromInt(0xFF15151A);
  static const _muted = PdfColor.fromInt(0xFF5F6668);
  static const _line = PdfColor.fromInt(0xFFCBD6D6);

  /// PDF ka built-in font sirf Latin parhta hai — baqi huroof hata do (Urdu alag tasveer ban kar aata hai).
  static String _latin(String s) => String.fromCharCodes(s.runes.map((r) => r == 0x2014 || r == 0x2013 ? 0x2D : r).where((r) => r <= 0xFF));

  static pw.Widget _t(String s, {double size = 9.5, bool bold = false, PdfColor color = _black, pw.TextAlign align = pw.TextAlign.left}) {
    final u = UrduPdf.widget(s, fontSize: size, argb: color.toInt(), bold: bold);
    if (u != null) return u;
    return pw.Text(_latin(s),
        textAlign: align, style: pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color));
  }

  static pw.Widget _row(String label, String value, {bool bold = false, double w = 92}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2.4),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(width: w, child: _t(label, color: _muted)),
          pw.Expanded(child: _t(value.isEmpty ? '-' : value, bold: bold)),
        ]),
      );

  static pw.Widget _head(String title) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Center(child: _t(GymSettings.agencyName.toUpperCase(), size: 16, bold: true, color: _teal)),
        if (GymSettings.gymTagline.isNotEmpty) pw.Center(child: _t(GymSettings.gymTagline.replaceAll('•', '-'), size: 8.5, color: _muted)),
        if (GymSettings.gymAddress.isNotEmpty) pw.Center(child: _t(GymSettings.gymAddress, size: 8.5, color: _muted)),
        if (GymSettings.gymPhone.isNotEmpty) pw.Center(child: _t('Ph: ${GymSettings.gymPhone}', size: 8.5, color: _muted)),
        pw.SizedBox(height: 7),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 5),
          color: _teal,
          child: pw.Center(child: _t(title, size: 11, bold: true, color: PdfColors.white)),
        ),
        pw.SizedBox(height: 8),
      ]);

  static String _propertyLine(Property p) {
    final size = p.size > 0 ? LandSize.text(p.size, p.unit, english: true) : '';
    final kind = [size, Labels.en(Labels.types, p.type)].where((e) => e.isNotEmpty).join(' ');
    return p.title.trim().isEmpty ? kind : '${p.title.trim()} ($kind)';
  }

  static String _where(Property p) => [p.address, p.area, p.city].where((e) => e.trim().isNotEmpty).join(', ');

  static pw.Widget _signatures(List<String> who) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 34),
        child: pw.Row(children: [
          for (final (i, w) in who.indexed) ...[
            if (i > 0) pw.SizedBox(width: 18),
            pw.Expanded(
              child: pw.Column(children: [
                pw.Container(height: 0.8, color: _muted),
                pw.SizedBox(height: 3),
                _t(w, size: 8.5, color: _muted),
              ]),
            ),
          ],
        ]),
      );

  static pw.Widget _foot() => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        _t(GymSettings.receiptNote, size: 8, color: _muted),
        pw.SizedBox(height: 3),
        _t('${AppInfo.appName} by ${AppInfo.business}, ${AppInfo.supportPhone}', size: 7, color: _muted),
      ]);

  static String receiptTitle(DealPayment p) => p.isVoid
      ? 'VOID RECEIPT'
      : p.isPrice
          ? 'PAYMENT RECEIPT'
          : p.side == 'dealer'
              ? 'DEALER SHARE VOUCHER'
              : p.isRefund
                  ? 'COMMISSION REFUND'
                  : 'COMMISSION RECEIPT';

  static Future<Uint8List> receipt(Deal d, DealPayment p) async {
    final person = switch (p.side) { 'comm_seller' => d.sellerName, 'comm_buyer' || 'price' => d.buyerName, _ => d.dealerName };
    pw.Widget body() => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          _head(receiptTitle(p)),
          pw.Row(children: [
            pw.Expanded(child: _row('Receipt no', p.receiptNo, bold: true, w: 62)),
            pw.Expanded(child: _row('Date', Fmt.date(p.paidOn), bold: true, w: 40)),
          ]),
          pw.Divider(color: _line, thickness: 0.6),
          _row(p.side == 'dealer' || p.isRefund ? 'Paid to' : 'Received from', person, bold: true),
          if (p.isPrice) _row(d.isRent ? 'Landlord' : 'Seller', d.sellerName),
          _row('Deal', d.code),
          _row('Property', _propertyLine(d.property)),
          _row('Location', _where(d.property)),
          if (p.isPrice) _row('For', p.label.isEmpty ? 'Payment' : p.label),
          _row('Method', p.method),
          if (p.note.isNotEmpty) _row('Note', p.note),
          if (p.isVoid) _row('Void reason', p.voidReason, bold: true),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.all(9),
            decoration: pw.BoxDecoration(color: _tint, border: pw.Border.all(color: _gold, width: 0.8)),
            child: pw.Row(children: [
              pw.Expanded(child: _t('Amount', size: 11, bold: true)),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                _t(Fmt.money(p.amount.abs()), size: 15, bold: true, color: _teal),
                if (p.amount.abs() >= 100000) _t(Fmt.lakh(p.amount.abs(), en: true), size: 8.5, color: _muted),
              ]),
            ]),
          ),
          if (p.isPrice && !p.isVoid) ...[
            pw.SizedBox(height: 6),
            _row(d.isRent ? 'Total (rent + security)' : 'Agreed price', Fmt.money(d.total), w: 120),
            _row('Paid so far', Fmt.money(d.paid), w: 120),
            _row('Balance', d.balance > 0 ? Fmt.money(d.balance) : 'Clear', bold: true, w: 120),
            if (p.held == 'office') _row('Money is with', '${GymSettings.agencyName} (held for the owner)', w: 120),
            if (p.held == 'returned') _row('Money is with', 'Returned to the payer on ${Fmt.date(p.handedOn)}', w: 120),
          ],
          pw.Spacer(),
          _signatures(p.isPrice ? [d.isRent ? 'Tenant' : 'Buyer', d.isRent ? 'Landlord' : 'Seller', 'Agency'] : ['Paid by', 'Received by']),
          pw.SizedBox(height: 10),
          _foot(),
        ]);
    body();
    await UrduPdf.flush();
    final doc = pw.Document(title: 'Receipt ${p.receiptNo}', author: _latin(GymSettings.agencyName));
    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a5.copyWith(marginLeft: 26, marginRight: 26, marginTop: 24, marginBottom: 20), build: (_) => body()));
    return doc.save();
  }

  /// Saude ki parchi: dono party, property, sharten aur ab tak ki raqam. Commission is par nahi hoti
  /// (dono party ko milti hai).
  static Future<Uint8List> dealSlip(Deal d, List<DealPayment> pays, {Client? seller, Client? buyer}) async {
    final list = pays.where((p) => p.isPrice && !p.isVoid && p.held != 'returned').toList();
    pw.Widget party(String title, String name, Client? c) => pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(9),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: _line, width: 0.8)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              _t(title, size: 9, bold: true, color: _gold),
              pw.SizedBox(height: 4),
              _row('Name', name, bold: true, w: 52),
              if ((c?.fatherName ?? '').isNotEmpty) _row('Father', c!.fatherName, w: 52),
              if ((c?.cnic ?? '').isNotEmpty) _row('CNIC', c!.cnic, w: 52),
              _row('Phone', c?.phone ?? '', w: 52),
              if ((c?.address ?? '').isNotEmpty) _row('Address', c!.address, w: 52),
            ]),
          ),
        );
    pw.Widget cell(String s, {bool bold = false, bool right = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        child: pw.Align(alignment: right ? pw.Alignment.centerRight : pw.Alignment.centerLeft, child: _t(s, size: 9, bold: bold)));
    List<pw.Widget> body() => [
          _head(d.isRent ? 'RENT DEAL SLIP' : 'SALE DEAL SLIP'),
          pw.Row(children: [
            pw.Expanded(child: _row('Deal no', d.code, bold: true, w: 60)),
            pw.Expanded(child: _row('Deal date', Fmt.date(d.dealDate), bold: true, w: 60)),
            pw.Expanded(child: _row(d.isRent ? 'Handover' : 'Transfer', d.transferDate.isEmpty ? '-' : Fmt.date(d.transferDate), bold: true, w: 60)),
          ]),
          if (d.cancelled) _t('CANCELLED on ${Fmt.date(d.closedOn)}: ${d.cancelReason}', bold: true, color: PdfColors.red800),
          pw.SizedBox(height: 6),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            party(d.isRent ? 'LANDLORD' : 'SELLER', d.sellerName, seller),
            pw.SizedBox(width: 10),
            party(d.isRent ? 'TENANT' : 'BUYER', d.buyerName, buyer),
          ]),
          pw.SizedBox(height: 10),
          _t('PROPERTY', size: 9, bold: true, color: _gold),
          _row('Property', '${_propertyLine(d.property)}  (${d.property.code})', bold: true),
          _row('Location', _where(d.property)),
          if (d.property.unit == 'marla' || d.property.unit == 'kanal') _row('Marla size', '${Fmt.area(d.property.marlaSqft)} sq ft'),
          pw.SizedBox(height: 8),
          _t('MONEY', size: 9, bold: true, color: _gold),
          if (d.isRent) ...[
            _row('Monthly rent', Fmt.money(d.price), bold: true),
            _row('Security', Fmt.money(d.security)),
          ] else
            _row('Agreed price', '${Fmt.money(d.price)}${d.price >= 100000 ? '  (${Fmt.lakh(d.price, en: true)})' : ''}', bold: true),
          pw.SizedBox(height: 4),
          pw.Table(border: pw.TableBorder.all(color: _line, width: 0.6), columnWidths: const {
            0: pw.FixedColumnWidth(76),
            1: pw.FixedColumnWidth(86),
            2: pw.FlexColumnWidth(),
            3: pw.FixedColumnWidth(76),
            4: pw.FixedColumnWidth(92),
          }, children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: _tint), children: [
              cell('Date', bold: true),
              cell('Receipt', bold: true),
              cell('For', bold: true),
              cell('Method', bold: true),
              cell('Amount', bold: true, right: true),
            ]),
            for (final p in list)
              pw.TableRow(children: [
                cell(Fmt.date(p.paidOn)),
                cell(p.receiptNo),
                cell(p.label.isEmpty ? 'Payment' : p.label),
                cell(p.method),
                cell(Fmt.number(p.amount), right: true),
              ]),
          ]),
          pw.SizedBox(height: 4),
          _row('Paid so far', Fmt.money(d.paid)),
          _row('Balance', d.cancelled ? '-' : (d.balance > 0 ? Fmt.money(d.balance) : 'Clear'), bold: true),
          if (d.notes.isNotEmpty) _row('Terms', d.notes),
          pw.SizedBox(height: 14),
          _signatures([d.isRent ? 'Landlord' : 'Seller', d.isRent ? 'Tenant' : 'Buyer', 'Witness 1', 'Witness 2', 'Agency']),
        ];
    body();
    _foot();
    await UrduPdf.flush();
    final doc = pw.Document(title: 'Deal ${d.code}', author: _latin(GymSettings.agencyName));
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.copyWith(marginLeft: 36, marginRight: 36, marginTop: 32, marginBottom: 28),
      footer: (_) => _foot(),
      build: (_) => body(),
    ));
    return doc.save();
  }

  static Future<void> printPdf(Uint8List bytes, String name) => Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
  static Future<void> sharePdf(Uint8List bytes, String filename) async => Printing.sharePdf(bytes: bytes, filename: filename);
}
