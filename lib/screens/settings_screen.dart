import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_info.dart';
import '../db/user_repository.dart';
import '../services/app_lock.dart';
import '../services/audit.dart';
import '../services/backup_service.dart';
import '../services/biometric.dart';
import '../services/crash_handler.dart';
import '../services/license_service.dart';
import '../services/period_lock.dart';
import '../services/photo_service.dart';
import '../services/session.dart';
import '../services/update_service.dart';
import '../sync/firestore_rest.dart';
import '../sync/gym_sync.dart';
import '../theme/theme_manager.dart';
import '../utils/desktop_layout.dart';
import '../utils/fmt.dart';
import '../utils/loc.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import '../widgets/watermark.dart';
import 'about_screen.dart';
import 'cloud_setup_screen.dart';
import 'license_screen.dart';
import 'login_screen.dart';
import 'users_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _loginMethod = 'password';
  bool _bio = false;
  bool _syncOn = false;
  String? _crash;
  String _mirror = ''; // PC: backup ki doosri copy ka folder
  String? _pcUid; // PC: cloud user (REST)

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await UserRepository.instance.getSetting('login_method') ?? 'password';
    final bio = await Biometric.isAvailable();
    final on = await GymSync.isConfigured();
    final crash = await CrashHandler.getLastCrash();
    final mirror = BackupService.mirrorSupported ? await BackupService.mirrorDir() : '';
    final pcUid = GymSync.usesRest ? await FirestoreRest.instance.currentUid() : null;
    if (!mounted) return;
    setState(() {
      _mirror = mirror;
      _pcUid = pcUid;
      _loginMethod = m;
      _bio = bio;
      _syncOn = on;
      _crash = crash;
    });
  }

  Future<void> _editText(String key, String label, String current, {bool number = false, int lines = 1}) async {
    final c = TextEditingController(text: current);
    await showGymSheet<void>(
      context,
      title: label,
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: c,
          autofocus: true,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 4,
          keyboardType: number ? TextInputType.number : (lines > 1 ? TextInputType.multiline : TextInputType.text),
          decoration: ThemeManager.field(label),
        ),
        const SizedBox(height: 16),
        GoldButton(
          label: Loc.t('SAVE', 'محفوظ کریں'),
          onPressed: () async {
            await GymSettings.set(key, c.text.trim());
            if (ctx.mounted) Navigator.pop(ctx);
          },
        ),
      ]),
    );
    if (mounted) setState(() {});
  }

  Future<void> _watermark() async {
    var opacity = GymSettings.watermarkOpacity;
    await showGymSheet<void>(
      context,
      title: Loc.t('Dashboard watermark', 'ڈیش بورڈ واٹر مارک'),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        final b = GymWatermark.bytes();
        Future<void> apply(String key, String value) async {
          await GymSettings.set(key, value);
          GymWatermark.changes.value++;
          setSheet(() {});
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            Loc.t('Your agency banner or logo shows lightly across the dashboard. It syncs to all devices.',
                'ایجنسی کا بینر یا لوگو ڈیش بورڈ پر ہلکا سا نظر آئے گا۔ سب ڈیوائسز پر سنک ہو گا۔'),
            style: TextStyle(color: pal.muted),
          ),
          const SizedBox(height: 14),
          Container(
            height: 170,
            decoration: BoxDecoration(color: pal.bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: pal.border)),
            clipBehavior: Clip.antiAlias,
            child: b == null
                ? Center(child: Icon(Icons.image_outlined, color: pal.muted, size: 40))
                : Opacity(
                    opacity: opacity < 0.25 ? 0.25 + opacity : opacity,
                    child: Image.memory(b, fit: GymSettings.watermarkFit == 'cover' ? BoxFit.cover : BoxFit.contain),
                  ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () async {
              final img = await PhotoService.pick(ImageSource.gallery, maxSide: 1600, quality: 70);
              if (img == null) return;
              await apply('watermark', img);
            },
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(b == null ? Loc.t('Choose image', 'تصویر چنیں') : Loc.t('Change image', 'تصویر بدلیں')),
          ),
          if (b != null) ...[
            const SizedBox(height: 14),
            Text(Loc.t('Strength ${(opacity * 100).round()}%', 'شدت ${(opacity * 100).round()}%'),
                style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700)),
            Slider(
              value: opacity,
              min: 0.03,
              max: 0.35,
              divisions: 32,
              onChanged: (v) => setSheet(() => opacity = v),
              onChangeEnd: (v) => apply('watermark_opacity', v.toStringAsFixed(2)),
            ),
            ChoiceChips<String>(
              options: [('contain', Loc.t('Full image', 'پوری تصویر')), ('cover', Loc.t('Fill screen', 'پوری اسکرین'))],
              value: GymSettings.watermarkFit,
              onChanged: (v) => apply('watermark_fit', v),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => apply('watermark', ''),
              icon: Icon(Icons.delete_outline, color: pal.red),
              label: Text(Loc.t('Remove watermark', 'واٹر مارک ہٹائیں'), style: TextStyle(color: pal.red)),
            ),
          ],
        ]);
      }),
    );
    if (mounted) setState(() {});
  }

  Future<void> _setLogin(String m) async {
    try {
      await UserRepository.instance.setSetting('login_method', m);
    } catch (e) {
      if (mounted) toast(context, Loc.t('Only the owner can change this', 'یہ صرف مالک بدل سکتا ہے'));
      return;
    }
    AppLock.instance.updateCachedLoginMethod(m);
    setState(() => _loginMethod = m);
  }

  Future<void> _export() async {
    try {
      final msg = await BackupService.exportBackup();
      if (mounted) toast(context, msg);
    } catch (e) {
      if (mounted) toast(context, 'Backup failed: $e');
    }
  }

  /// [from] = is device ka auto backup; warna file chuni jati hai.
  Future<void> _restore([File? from]) async {
    final cloud = await GymSync.isConfigured();
    if (!mounted) return;
    final ok = await confirm(
      context,
      Loc.t('Restore from backup?', 'بیک اپ سے بحال کریں؟'),
      [
        Loc.t('ALL current data on this device will be replaced by the backup file. A safety copy is kept first.',
            'اس ڈیوائس کا موجودہ سارا ڈیٹا بیک اپ فائل سے بدل جائے گا۔ پہلے ایک حفاظتی کاپی بن جائے گی۔'),
        if (cloud)
          Loc.t('Cloud sync is on: newer records from the cloud will come back after the restore.',
              'کلاؤڈ سنک آن ہے: بحالی کے بعد کلاؤڈ کے نئے ریکارڈ واپس آ جائیں گے۔'),
      ].join('\n\n'),
      yes: from == null ? Loc.t('Choose file', 'فائل چنیں') : Loc.t('Restore', 'بحال کریں'),
      danger: true,
    );
    if (!ok) return;
    final file = from ?? await BackupService.pickBackup();
    if (file == null || !mounted) return;
    final problem = await BackupService.checkBackupFile(file);
    if (!mounted) return;
    if (problem != null) {
      toast(context, Loc.t('This file cannot be restored: $problem', 'یہ فائل بحال نہیں ہو سکتی: $problem'));
      return;
    }
    if (await BackupService.looksForeign(file)) {
      if (!mounted) return;
      final go = await confirm(
        context,
        Loc.t('Is this your backup?', 'کیا یہ آپ ہی کا بیک اپ ہے؟'),
        Loc.t('Nothing in this file matches the data on this device. If it belongs to another agency, both will get mixed in the cloud.',
            'اس فائل کا کوئی ریکارڈ اس ڈیوائس سے نہیں ملتا۔ اگر یہ دوسری ایجنسی کا ہے تو کلاؤڈ پر دونوں کا ڈیٹا مل جائے گا۔'),
        yes: Loc.t('Yes, restore', 'جی، بحال کریں'),
        danger: true,
      );
      if (!go) return;
    }
    if (!mounted) return;
    final nav = Navigator.of(context, rootNavigator: true);
    final unsent = await _wait(Loc.t('Sending your latest entries…', 'تازہ انٹریاں بھیجی جا رہی ہیں…'), GymSync.instance.sendUnsent);
    if (!mounted) return;
    if (unsent > 0) {
      final go = await confirm(
        context,
        Loc.t('$unsent entries are not in the cloud', '$unsent انٹریاں کلاؤڈ پر نہیں گئیں'),
        Loc.t('Check the internet and try again. If you restore now, they stay only in the safety copy and other devices never get them.',
            'انٹرنیٹ دیکھ کر دوبارہ کریں۔ ابھی بحال کیا تو یہ صرف حفاظتی کاپی میں رہیں گی اور دوسری ڈیوائسز کو نہیں ملیں گی۔'),
        yes: Loc.t('Restore anyway', 'پھر بھی بحال کریں'),
        danger: true,
      );
      if (!go || !mounted) return;
    }
    final r = await _wait(Loc.t('Restoring… do not close the app', 'بحال ہو رہا ہے… ایپ بند نہ کریں'), () => BackupService.restoreFrom(file));
    if (!mounted) return;
    toast(context, r.message);
    if (r.ok) {
      await Session.clear();
      nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
    }
  }

  /// Kaam ke dauran band na hone wala dialog.
  Future<T> _wait<T>(String text, Future<T> Function() job) async {
    final nav = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: pal.card,
          content: Row(children: [
            CircularProgressIndicator(color: pal.gold),
            const SizedBox(width: 18),
            Expanded(child: Text(text, style: TextStyle(color: pal.ink))),
          ]),
        ),
      ),
    );
    try {
      return await job();
    } finally {
      nav.pop();
    }
  }

  Future<void> _pickMirror() async {
    final dir = await FilePicker.platform.getDirectoryPath(
        dialogTitle: Loc.t('Choose a folder on another drive / USB', 'دوسری ڈرائیو / USB پر فولڈر چنیں'));
    if (dir == null || dir.trim().isEmpty) return;
    await BackupService.setMirrorDir(dir);
    final ok = await BackupService.mirrorNow();
    if (!mounted) return;
    setState(() => _mirror = dir.trim());
    toast(context, ok ? Loc.t('Backup copied ✓', 'بیک اپ کاپی ہو گیا ✓') : Loc.t('Could not copy to that folder', 'اس فولڈر میں کاپی نہیں ہو سکا'));
  }

  Future<void> _mirrorSheet() async {
    if (_mirror.isEmpty) return _pickMirror();
    await showGymSheet<void>(
      context,
      title: Loc.t('Backup copy folder', 'بیک اپ کاپی فولڈر'),
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SelectableText(_mirror, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
          Loc.t('Every daily backup is also copied here (last 30 kept), inside "HannaProperty-Backups".',
              'ہر روز کا بیک اپ یہاں بھی کاپی ہوتا ہے (آخری 30)، "HannaProperty-Backups" فولڈر میں۔'),
          style: TextStyle(color: pal.muted),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: () async {
            Navigator.pop(ctx);
            final ok = await BackupService.mirrorNow();
            if (mounted) {
              toast(context, ok ? Loc.t('Backup copied ✓', 'بیک اپ کاپی ہو گیا ✓') : Loc.t('Folder not found (USB removed?)', 'فولڈر نہیں ملا (USB نکلی ہوئی؟)'));
            }
          },
          icon: const Icon(Icons.copy_all),
          label: Text(Loc.t('Copy now', 'ابھی کاپی کریں')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.pop(ctx);
            _pickMirror();
          },
          icon: const Icon(Icons.folder_open),
          label: Text(Loc.t('Change folder', 'فولڈر بدلیں')),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () async {
            Navigator.pop(ctx);
            await BackupService.setMirrorDir('');
            if (mounted) setState(() => _mirror = '');
          },
          child: Text(Loc.t('Turn off', 'بند کریں'), style: TextStyle(color: pal.red)),
        ),
      ]),
    );
  }

  Future<void> _resetWindow() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('desktop_window_placement');
    if (mounted) {
      toast(context, Loc.t('Window size reset — it opens maximized next time.', 'ونڈو ری سیٹ — اگلی دفعہ پوری اسکرین پر کھلے گی۔'));
    }
  }

  Future<void> _autoBackups() async {
    final files = await BackupService.autoBackups();
    if (!mounted) return;
    await showGymSheet<void>(
      context,
      title: Loc.t('Automatic backups (on this device)', 'خودکار بیک اپ (اس ڈیوائس پر)'),
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          Loc.t('One copy is saved every day (last 7 kept). Share one to keep it safe outside the phone.',
              'روز ایک کاپی بنتی ہے (آخری 7 رہتی ہیں)۔ فون سے باہر محفوظ رکھنے کے لیے شیئر کریں۔'),
          style: TextStyle(color: pal.muted),
        ),
        const SizedBox(height: 10),
        if (files.isEmpty) Text(Loc.t('None yet', 'ابھی کوئی نہیں'), style: TextStyle(color: pal.muted)),
        for (final f in files)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.inventory_2_outlined, color: pal.gold),
            title: Text(p.basename(f.path), style: TextStyle(color: pal.ink, fontSize: 13.5)),
            subtitle: Text('${(f.lengthSync() / 1024).toStringAsFixed(0)} KB', style: TextStyle(color: pal.muted, fontSize: 12)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (Session.isAdmin)
                IconButton(
                  tooltip: Loc.t('Restore', 'بحال کریں'),
                  icon: Icon(Icons.settings_backup_restore, color: pal.amber),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _restore(f);
                  },
                ),
              IconButton(
                tooltip: Loc.t('Share', 'شیئر کریں'),
                icon: Icon(Icons.share, color: pal.gold),
                onPressed: () => BackupService.shareFile(File(f.path)),
              ),
            ]),
          ),
      ]),
    );
  }

  /// Pichle mahine tak kaghaz band (owner). Dobara kholna bhi yahin se.
  Future<void> _closeMonth() async {
    final now = Fmt.today();
    final lastMonthEnd = DateTime.utc(now.year, now.month, 0);
    final choice = await showGymSheet<String>(
      context,
      title: Loc.t('Close month', 'مہینہ بند کریں'),
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          Loc.t('After closing, payments and expenses up to that date cannot be added, changed or voided on any device.',
              'بند کرنے کے بعد اس تاریخ تک کی رقم اور خرچ کسی ڈیوائس پر شامل، تبدیل یا منسوخ نہیں ہوں گے۔'),
          style: TextStyle(color: pal.muted),
        ),
        const SizedBox(height: 14),
        GoldButton(
          label: Loc.t('Close till ${Fmt.dateOf(lastMonthEnd)}', '${Fmt.dateOf(lastMonthEnd)} تک بند کریں'),
          icon: Icons.lock_outline,
          onPressed: () => Navigator.pop(ctx, Fmt.ymd(lastMonthEnd)),
        ),
        if (PeriodLock.isLocked) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(ctx, ''),
            icon: Icon(Icons.lock_open, color: pal.red),
            label: Text(Loc.t('Reopen all months', 'سب مہینے دوبارہ کھولیں'), style: TextStyle(color: pal.red)),
          ),
        ],
      ]),
    );
    if (choice == null) return;
    await GymSettings.set(PeriodLock.settingKey, choice);
    await Audit.log('books_lock', entity: 'settings', summary: choice.isEmpty ? 'reopened' : 'closed till $choice');
    if (mounted) setState(() {});
  }

  Widget _tile(IconData icon, String title, String subtitle, {VoidCallback? onTap, Widget? trailing, Color? color}) => ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: (color ?? pal.gold).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color ?? pal.gold, size: 20),
        ),
        title: Text(title, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700)),
        subtitle: subtitle.isEmpty
            ? null
            : Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.muted, fontSize: 12.5)),
        trailing: trailing ?? (onTap == null ? null : Icon(Icons.chevron_right, color: pal.muted)),
        onTap: onTap,
      );

  @override
  Widget build(BuildContext context) {
    // Agency ki settings har device par lagti hain (sync) — sirf owner badal sakta hai (Perm.authorizeWrite + rules).
    final canEdit = Session.isAdmin;
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: gymAppBar(Loc.t('Settings', 'سیٹنگز')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
            SectionTitle(Loc.t('Agency profile', 'ایجنسی پروفائل')),
            PCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                _tile(Icons.real_estate_agent_outlined, Loc.t('Agency name', 'ایجنسی کا نام'), GymSettings.gymName,
                    onTap: canEdit ? () => _editText('gym_name', Loc.t('Agency name', 'ایجنسی کا نام'), GymSettings.gymName) : null),
                _tile(Icons.short_text, Loc.t('Tagline', 'ٹیگ لائن'), GymSettings.gymTagline,
                    onTap: canEdit ? () => _editText('gym_tagline', Loc.t('Tagline', 'ٹیگ لائن'), GymSettings.gymTagline) : null),
                _tile(Icons.phone_outlined, Loc.t('Agency phone', 'ایجنسی کا فون'), GymSettings.gymPhone,
                    onTap: canEdit ? () => _editText('gym_phone', Loc.t('Agency phone', 'ایجنسی کا فون'), GymSettings.gymPhone) : null),
                _tile(Icons.place_outlined, Loc.t('Address', 'پتہ'), GymSettings.gymAddress,
                    onTap: canEdit ? () => _editText('gym_address', Loc.t('Address', 'پتہ'), GymSettings.gymAddress) : null),
              ]),
            ),
            if (canEdit) ...[
              const SizedBox(height: 10),
              PCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: _tile(
                  Icons.wallpaper,
                  Loc.t('Dashboard watermark', 'ڈیش بورڈ واٹر مارک'),
                  GymSettings.watermark.isEmpty
                      ? Loc.t('Put your agency logo behind the dashboard', 'ایجنسی کا لوگو ڈیش بورڈ پر لگائیں')
                      : Loc.t('On · ${(GymSettings.watermarkOpacity * 100).round()}%', 'آن · ${(GymSettings.watermarkOpacity * 100).round()}%'),
                  onTap: _watermark,
                ),
              ),
            ],
            SectionTitle(Loc.t('Property & deals', 'پراپرٹی اور سودے')),
            PCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(Loc.t('1 marla in your area', 'آپ کے علاقے کا 1 مرلہ'), style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    ChoiceChips<String>(
                      options: [
                        ('225', '225 sq ft'),
                        ('272.25', '272.25 sq ft'),
                        if (!<double>[225, 272.25].contains(GymSettings.marlaSqft)) (Fmt.plain(GymSettings.marlaSqft), '${Fmt.area(GymSettings.marlaSqft)} sq ft'),
                      ],
                      value: Fmt.plain(GymSettings.marlaSqft),
                      onChanged: (v) async {
                        if (!canEdit) return;
                        await GymSettings.set('marla_sqft', v);
                        if (mounted) setState(() {});
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(Loc.t('Used for new properties. Saved ones keep their own.', 'نئی پراپرٹی کے لیے۔ پہلے سے درج پراپرٹی کا مرلہ نہیں بدلتا۔'),
                        style: TextStyle(color: pal.muted, fontSize: 12.5)),
                  ]),
                ),
                _tile(Icons.percent, Loc.t('Commission from each side (sale)', 'ہر فریق سے کمیشن (فروخت)'), '${Fmt.area(GymSettings.commissionPct)}%',
                    onTap: canEdit
                        ? () => _editText('commission_pct', Loc.t('Commission % from each side', 'ہر فریق سے کمیشن %'), Fmt.area(GymSettings.commissionPct), number: true)
                        : null),
                _tile(Icons.currency_rupee, Loc.t('Currency', 'کرنسی'), GymSettings.currency,
                    onTap: canEdit ? () => _editText('currency', Loc.t('Currency', 'کرنسی'), GymSettings.currency) : null),
                _tile(Icons.receipt_outlined, Loc.t('Line at the bottom of receipts', 'رسید کے نیچے کی لائن'), GymSettings.receiptNote,
                    onTap: canEdit
                        ? () => _editText('receipt_note', Loc.t('Line at the bottom of receipts', 'رسید کے نیچے کی لائن'), GymSettings.receiptNote, lines: 2)
                        : null),
                if (Session.isAdmin)
                  _tile(Icons.lock_clock_outlined, Loc.t('Close month (lock books)', 'مہینہ بند کریں (کھاتہ لاک)'),
                      PeriodLock.isLocked
                          ? Loc.t('Locked till ${Fmt.date(PeriodLock.lockedUntil)} — old payments and expenses cannot change',
                              '${Fmt.date(PeriodLock.lockedUntil)} تک بند — پرانی رقم / خرچ نہیں بدلے گا')
                          : Loc.t('Open — tap to lock a finished month', 'کھلا — ختم شدہ مہینہ بند کرنے کے لیے دبائیں'),
                      onTap: _closeMonth),
              ]),
            ),
            SectionTitle(Loc.t('App', 'ایپ')),
            PCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                _tile(Icons.translate, Loc.t('Language', 'زبان'), Loc.isUrdu ? 'اردو' : 'English',
                    trailing: OutlinedButton(
                      onPressed: () => Loc.setLanguage(Loc.isUrdu ? 'en' : 'ur'),
                      child: Text(Loc.isUrdu ? 'English' : 'اردو'),
                    )),
                _tile(Icons.dark_mode_outlined, Loc.t('Dark mode', 'ڈارک موڈ'), '',
                    trailing: Switch(value: ThemeManager.isDark.value, onChanged: (v) => ThemeManager.setDarkMode(v))),
              ]),
            ),
            SectionTitle(Loc.t('Security (this device)', 'سیکیورٹی (یہ ڈیوائس)')),
            PCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(Loc.t('Login method', 'لاگ اِن کا طریقہ'), style: TextStyle(color: pal.ink, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                ChoiceChips<String>(
                  options: [
                    ('password', Loc.t('Password', 'پاس ورڈ')),
                    if (_bio) ('fingerprint', Loc.t('Fingerprint', 'فنگر پرنٹ')),
                    if (_bio) ('both', Loc.t('Both', 'دونوں')),
                  ],
                  value: (_bio || _loginMethod == 'password') ? _loginMethod : 'password',
                  onChanged: _setLogin,
                ),
                const SizedBox(height: 8),
                Text(
                  Loc.t('With fingerprint, the app locks itself whenever it goes to the background.',
                      'فنگر پرنٹ کے ساتھ ایپ پیچھے جاتے ہی خود لاک ہو جاتی ہے۔'),
                  style: TextStyle(color: pal.muted, fontSize: 12),
                ),
              ]),
            ),
            if (Session.isAdmin) ...[
              SectionTitle(Loc.t('Staff', 'اسٹاف')),
              PCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: _tile(Icons.manage_accounts_outlined, Loc.t('Staff logins & roles', 'اسٹاف لاگ اِن اور رولز'),
                    Loc.t('Owner, manager, staff', 'مالک، مینیجر، اسٹاف'),
                    onTap: () => push(context, const UsersScreen()), color: pal.blue),
              ),
            ],
            SectionTitle(Loc.t('Online sync', 'آن لائن سنک')),
            PCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                ValueListenableBuilder<SyncStatus>(
                  valueListenable: GymSync.instance.status,
                  builder: (context, s, _) => _tile(
                    _syncOn ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                    _syncOn ? Loc.t('Sync is ON — mobile + PC', 'سنک آن ہے — موبائل + کمپیوٹر') : Loc.t('Sync is OFF', 'سنک بند ہے'),
                    s.message.isEmpty
                        ? (s.lastOkMs > 0
                            ? '${Loc.t('Last sync', 'آخری سنک')}: ${Fmt.dateOf(DateTime.fromMillisecondsSinceEpoch(s.lastOkMs))} ${Fmt.time(s.lastOkMs)}'
                            : '')
                        : s.message,
                    color: _syncOn ? pal.green : pal.muted,
                    trailing: _syncOn
                        ? IconButton(
                            icon: Icon(Icons.sync, color: pal.gold),
                            onPressed: () async {
                              final m = await GymSync.instance.syncNow();
                              if (context.mounted) toast(context, m);
                            },
                          )
                        : null,
                  ),
                ),
                if (Session.isAdmin)
                  _tile(Icons.settings_ethernet, Loc.t('Cloud sync setup', 'کلاؤڈ سنک سیٹ اپ'),
                      Loc.t('Connect phones & PCs of this agency', 'اس ایجنسی کے فون اور کمپیوٹر جوڑیں'), onTap: () async {
                    await push(context, const CloudSetupScreen());
                    _load();
                  }),
              ]),
            ),
            SectionTitle(Loc.t('Backup', 'بیک اپ')),
            PCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                _tile(Icons.backup_outlined, Loc.t('Export backup', 'بیک اپ بنائیں'),
                    Loc.t('Save a full copy to Drive / WhatsApp / USB', 'مکمل کاپی ڈرائیو / واٹس ایپ / USB پر رکھیں'),
                    onTap: _export),
                _tile(Icons.history, Loc.t('Automatic daily backups', 'روزانہ خودکار بیک اپ'), Loc.t('Last 7 days on this device', 'اس ڈیوائس پر آخری 7 دن'),
                    onTap: _autoBackups),
                if (Session.isAdmin)
                  _tile(Icons.settings_backup_restore, Loc.t('Restore from backup', 'بیک اپ سے بحال کریں'),
                      Loc.t('Replace data on this device', 'اس ڈیوائس کا ڈیٹا بدلیں'),
                      onTap: _restore, color: pal.red),
              ]),
            ),
            if (isDesktopApp) ...[
              SectionTitle(Loc.t('This PC', 'یہ کمپیوٹر')),
              PCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(children: [
                  if (BackupService.mirrorSupported)
                    _tile(
                      Icons.drive_folder_upload_outlined,
                      Loc.t('Backup copy folder (D: / USB)', 'بیک اپ کاپی فولڈر (D: / USB)'),
                      _mirror.isEmpty
                          ? Loc.t('Off — tap to choose. If C: drive / Windows fails, data is safe there.',
                              'بند — چننے کے لیے دبائیں۔ C: ڈرائیو / ونڈوز خراب ہو تو ڈیٹا وہاں محفوظ۔')
                          : _mirror,
                      color: _mirror.isEmpty ? pal.amber : pal.green,
                      onTap: _mirrorSheet,
                    ),
                  if (GymSync.usesRest)
                    _tile(
                      Icons.cloud_sync_outlined,
                      Loc.t('PC sync method: direct (stable)', 'PC سنک طریقہ: براہِ راست (مستحکم)'),
                      Loc.t('Works without the Firebase PC plugin, so sync never crashes the app.',
                              'Firebase کے PC پلگ اِن کے بغیر — سنک سے ایپ کبھی بند نہیں ہوتی۔') +
                          (_pcUid == null ? '' : '\nCloud ID: $_pcUid'),
                    ),
                  _tile(Icons.open_in_full, Loc.t('Reset window size', 'ونڈو سائز ری سیٹ'),
                      Loc.t('Window position & size are remembered', 'ونڈو کی جگہ اور سائز یاد رہتے ہیں'),
                      onTap: _resetWindow),
                ]),
              ),
            ],
            if (LicenseService.enforced) ...[
            SectionTitle(Loc.t('License', 'لائسنس')),
            PCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: ValueListenableBuilder<LicenseStatus>(
                valueListenable: LicenseService.status,
                builder: (context, s, _) {
                  final (color, icon, title, sub) = licenseLook(s);
                  return _tile(icon, title, '$sub\n${Loc.t('Device ID', 'ڈیوائس آئی ڈی')}: ${LicenseService.deviceId}',
                      color: color, onTap: () => push(context, const LicenseScreen()));
                },
              ),
            ),
            ],
            SectionTitle(Loc.t('App update', 'ایپ اپڈیٹ')),
            PCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: _tile(
                Icons.system_update,
                Loc.t('Check for update', 'اپڈیٹ چیک کریں'),
                UpdateService.currentBuild > 0
                    ? Loc.t('This app: build ${UpdateService.currentBuild}', 'یہ ایپ: build ${UpdateService.currentBuild}')
                    : Loc.t('Get the newest version', 'نیا ورژن حاصل کریں'),
                onTap: () => UpdateService.checkNow(context),
              ),
            ),
            SectionTitle(Loc.t('About', 'تعارف')),
            PCard(
              onTap: () => push(context, const AboutScreen()),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const GymLogo(size: 54),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(AppInfo.appName, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w900, fontSize: 17)),
                      Text('${AppInfo.tagline} · v1.0${AppInfo.build.isEmpty ? '' : ' (build ${AppInfo.build})'}',
                          style: TextStyle(color: pal.muted, fontSize: 12.5)),
                      Text('${AppInfo.business} · ${AppInfo.developer}', style: TextStyle(color: pal.gold, fontSize: 12.5)),
                    ]),
                  ),
                  Icon(Icons.chevron_right, color: pal.muted),
                ]),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse('https://wa.me/${AppInfo.supportWhatsAppIntl}?text=${Uri.encodeComponent('Hanna Property support')}'),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: Icon(Icons.support_agent, color: pal.green),
                  label: Text(Loc.t('WhatsApp support ${AppInfo.supportPhone}', 'واٹس ایپ سپورٹ ${AppInfo.supportPhone}')),
                ),
                if (_crash != null) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: _crash!));
                      await CrashHandler.clearLastCrash();
                      if (!mounted) return;
                      setState(() => _crash = null);
                      toast(context, Loc.t('Error report copied — send it to support', 'خرابی کی رپورٹ کاپی — سپورٹ کو بھیجیں'));
                    },
                    icon: Icon(Icons.bug_report_outlined, color: pal.amber),
                    label: Text(Loc.t('Copy last error report', 'آخری خرابی کی رپورٹ کاپی کریں'), style: TextStyle(color: pal.amber)),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
