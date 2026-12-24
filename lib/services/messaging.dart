import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../db/user_repository.dart';
import '../models/property_models.dart';
import '../utils/fmt.dart';
import '../utils/loc.dart';

/// WhatsApp / call / share ke messages.
class Messaging {
  Messaging._();

  static Future<void> whatsApp(BuildContext context, String phone, String text) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final digits = Fmt.whatsAppDigits(phone);
    if (digits.length < 10) {
      messenger?.showSnackBar(SnackBar(content: Text(Loc.t('Phone number missing / wrong', 'فون نمبر غلط یا خالی'))));
      return;
    }
    final uri = Uri.parse('https://wa.me/$digits?text=${Uri.encodeComponent(text)}');
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        await Clipboard.setData(ClipboardData(text: text));
        messenger?.showSnackBar(
            SnackBar(content: Text(Loc.t('WhatsApp not found — message copied', 'واٹس ایپ نہیں ملا — پیغام کاپی ہو گیا'))));
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      messenger?.showSnackBar(SnackBar(content: Text(Loc.t('Message copied', 'پیغام کاپی ہو گیا'))));
    }
  }

  static Future<void> call(BuildContext context, String phone) async {
    final p = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (p.isEmpty) return;
    try {
      await launchUrl(Uri(scheme: 'tel', path: p));
    } catch (_) {}
  }

  /// Kisi bhi app (WhatsApp group, SMS...) mein bhejne ke liye share sheet; PC par copy.
  static Future<void> share(BuildContext context, String text, {String subject = ''}) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await Share.share(text, subject: subject.isEmpty ? null : subject);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      messenger?.showSnackBar(SnackBar(content: Text(Loc.t('Message copied', 'پیغام کاپی ہو گیا'))));
    }
  }

  /// Khareedar / kirayedar ko property ki tafseel. Malik ka naam, number aur kam se kam qeemat KABHI nahi jati.
  static String propertyText(Property p, {String toName = ''}) {
    final b = StringBuffer();
    if (toName.isNotEmpty) b.writeln('Assalam o Alaikum $toName,');
    b
      ..writeln('*${p.headingEn}* — ${p.isRent ? 'For Rent' : 'For Sale'}')
      ..writeln('📍 ${[p.area, p.city].where((e) => e.isNotEmpty).join(', ')}');
    if (p.size > 0) b.writeln('📐 ${LandSize.text(p.size, p.unit, english: true)}${p.unit == 'marla' || p.unit == 'kanal' ? ' (${Fmt.decimal(p.marlaSqft)} sq ft marla)' : ''}');
    if (p.beds > 0) b.writeln('🛏 ${p.beds} bed');
    b.writeln('💰 ${p.demand > 0 ? '${Fmt.price(p.demand, en: true)}${p.isRent ? ' / month' : ''}' : 'Price on call'}');
    if (p.features.isNotEmpty) b.writeln('✅ ${p.features}');
    if (p.mapUrl.isNotEmpty) b.writeln(p.mapUrl);
    b
      ..writeln('Ref: ${p.code}')
      ..writeln()
      ..write('— ${GymSettings.agencyName}${GymSettings.gymPhone.isEmpty ? '' : ' · ${GymSettings.gymPhone}'}');
    return b.toString();
  }

  static String receiptText(Deal d, DealPayment p) {
    final b = StringBuffer()
      ..writeln('*${GymSettings.agencyName}* — ${p.isRefund ? 'Refund' : 'Receipt'}')
      ..writeln('Receipt: ${p.receiptNo}')
      ..writeln('Date: ${Fmt.date(p.paidOn)}')
      ..writeln('Deal: ${d.code} · ${d.property.headingEn}, ${d.property.area}');
    if (p.isPrice) {
      b
        ..writeln('From: ${d.buyerName}')
        ..writeln('For: ${d.sellerName}');
    }
    b.writeln('${p.isPrice ? (p.label.isEmpty ? 'Payment' : p.label) : 'Commission'}: *${Fmt.money(p.amount.abs())}* (${p.method})');
    if (p.isPrice) b.writeln(d.balance > 0 ? 'Balance: ${Fmt.money(d.balance)}' : 'Balance: Clear ✓');
    b.write('Thank you.');
    return b.toString();
  }

  static String transferText(Deal d, {required bool toBuyer}) => 'Assalam o Alaikum ${toBuyer ? d.buyerName : d.sellerName},\n'
      'The ${d.isRent ? 'handover' : 'transfer'} date for ${d.property.headingEn}, ${d.property.area} (${d.code}) is *${Fmt.date(d.transferDate)}*.\n'
      '${toBuyer && d.balance > 0 ? 'Remaining balance: ${Fmt.money(d.balance)}.\n' : ''}'
      '— ${GymSettings.agencyName}';

  static String commissionText(Deal d, {required bool fromBuyer}) => 'Assalam o Alaikum ${fromBuyer ? d.buyerName : d.sellerName},\n'
      'Our commission of *${Fmt.money(fromBuyer ? d.commBuyerDue : d.commSellerDue)}* for ${d.property.headingEn}, ${d.property.area} (${d.code}) is pending. '
      'Kindly arrange it. Thank you.\n'
      '— ${GymSettings.agencyName}';
}
