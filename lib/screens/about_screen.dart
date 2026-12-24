import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_info.dart';
import '../services/update_service.dart';
import '../utils/loc.dart';
import '../widgets/common.dart';
import '../widgets/ui.dart';
import 'login_screen.dart' show GymLogo;

/// About — Hanna series jaisa: monogram (gold H + ghar), support, update, aur series ki baqi apps.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  /// Hanna Software Series (nayi app aaye to yahan naam barhayein).
  static const series = <String>[
    'Hanna POS',
    'Hanna Pharmacy',
    'Hanna Installment',
    'Hanna Business',
    AppInfo.appName,
    'Hanna Fitness',
    'Hanna School',
    'Hanna Garments',
    'Hanna Cloth',
    'Hanna Footwear',
    'Hanna Mobile',
    'Hanna Hardware',
    'Hanna Agri',
    'Hanna Bakery',
    'Hanna Food Milk',
    'Hanna Pizza',
  ];

  Future<void> _open(BuildContext context, Uri uri) async {
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && context.mounted) toast(context, Loc.t('Could not open', 'نہیں کھل سکا'));
  }

  Uri _whatsApp(String text) => Uri.parse('https://wa.me/${AppInfo.supportWhatsAppIntl}?text=${Uri.encodeComponent(text)}');

  Widget _tile(IconData i, Color c, Color soft, String title, String sub, VoidCallback f) => ListTile(
        onTap: f,
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(12)),
          child: Icon(i, color: c, size: 21),
        ),
        title: Text(title, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w800)),
        subtitle: Text(sub, style: TextStyle(color: pal.muted, fontSize: 12.5)),
        trailing: Icon(Icons.chevron_right, color: pal.muted),
      );

  @override
  Widget build(BuildContext context) {
    final version = 'v1.0${AppInfo.build.isEmpty ? '' : '  ·  build ${AppInfo.build}'}';
    final faint = pal.onHeader.withValues(alpha: 0.72);
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: gymAppBar(Loc.t('About', 'ایپ کے بارے میں')),
      body: PageList(children: [
        HeroHeader(
          child: SizedBox(
            width: double.infinity,
            child: Column(children: [
              const SizedBox(height: 8),
              const GymLogo(size: 104),
              const SizedBox(height: 18),
              Text(AppInfo.appName.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: pal.onHeader, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 3)),
              const SizedBox(height: 6),
              Text(Loc.t(AppInfo.tagline, 'پراپرٹی ڈیلر سافٹ ویئر'),
                  textAlign: TextAlign.center, style: TextStyle(color: pal.headerGold, fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: pal.headerGold.withValues(alpha: 0.4)),
                ),
                child: Text(version, textDirection: TextDirection.ltr, style: TextStyle(color: pal.onHeader, fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 14),
              Text('${AppInfo.business}  ·  ${AppInfo.developer}', style: TextStyle(color: pal.onHeader, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(AppInfo.address, textAlign: TextAlign.center, style: TextStyle(color: faint, fontSize: 12)),
              const SizedBox(height: 6),
            ]),
          ),
        ),
        SectionTitle(Loc.t('Support', 'سپورٹ')),
        PCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            _tile(Icons.chat_outlined, pal.green, pal.greenSoft, Loc.t('WhatsApp support', 'واٹس ایپ سپورٹ'), AppInfo.supportPhone,
                () => _open(context, _whatsApp('${AppInfo.appName} support'))),
            _tile(Icons.call_outlined, pal.blue, pal.blueSoft, Loc.t('Call support', 'سپورٹ کو کال'), AppInfo.supportPhone,
                () => _open(context, Uri(scheme: 'tel', path: AppInfo.supportPhone))),
            _tile(Icons.email_outlined, pal.amber, pal.amberSoft, Loc.t('Email support', 'ای میل سپورٹ'), AppInfo.supportEmail,
                () => _open(context, Uri(scheme: 'mailto', path: AppInfo.supportEmail, query: 'subject=${Uri.encodeComponent('${AppInfo.appName} support')}'))),
            if (!AppInfo.isPlayStore)
              _tile(Icons.system_update_outlined, pal.gold, pal.goldSoft, Loc.t('Check for update', 'اپڈیٹ چیک کریں'), version,
                  () => UpdateService.checkNow(context)),
          ]),
        ),
        SectionTitle(Loc.t('Hanna Software Series', 'حنا سافٹ ویئر سیریز')),
        PCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Loc.t('Tap a name to ask about it on WhatsApp.', 'معلومات کے لیے نام دبائیں، واٹس ایپ کھلے گا۔'), style: TextStyle(color: pal.muted, fontSize: 12.5)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final n in series) _chip(context, n)]),
          ]),
        ),
        const SizedBox(height: 22),
        Text('© ${DateTime.now().year} ${AppInfo.business}', textAlign: TextAlign.center, style: TextStyle(color: pal.muted, fontSize: 12)),
      ]),
    );
  }

  Widget _chip(BuildContext context, String n) {
    final me = n == AppInfo.appName;
    return Material(
      color: me ? pal.goldSoft : pal.cardAlt,
      shape: StadiumBorder(side: BorderSide(color: me ? pal.gold : pal.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: me ? null : () => _open(context, _whatsApp('Assalam o Alaikum, mujhe $n ke bare mein maloomat chahiye.')),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: pal.header, border: Border.all(color: pal.headerGold, width: 1.2)),
              child: Text('H', style: TextStyle(color: pal.headerGold, fontSize: 13, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 8),
            Text(n, style: TextStyle(color: me ? pal.gold : pal.ink, fontSize: 13, fontWeight: me ? FontWeight.w900 : FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}
