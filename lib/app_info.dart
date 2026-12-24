/// App / developer ki public maloomat — About screen, receipts aur store listing ek hi jagah se.
class AppInfo {
  AppInfo._();

  /// App ka naam (phone / PC par icon ke neeche). Badalna ho to yahan + build.yml + tools/android_fix.sh.
  static const appName = 'Hanna Property';

  /// Google Play wali build (`--dart-define=STORE=play`): app ke andar APK update aur contacts permission band.
  static const store = String.fromEnvironment('STORE');
  static bool get isPlayStore => store == 'play';
  static const tagline = 'Property Dealer Software';
  static const developer = 'Asam Hameed';
  static const business = 'Hanna Solutions';
  static const appId = 'com.hannasolutions.property';
  static const address = 'Hanna Solutions, Bhikhi, District Sheikhupura';
  static const supportEmail = 'hannasolutions1@gmail.com';
  static const supportPhone = '03006296815';
  static const supportWhatsAppIntl = '923006296815';

  /// App ke andar update (lib/services/update_service.dart, docs/UPDATES.md): public repo `hanna-updates` ki
  /// `property.json` (Hanna Installment ki `update.json` se alag). Khali = check band.
  static const updateUrl = 'https://raw.githubusercontent.com/asam3rana-del/hanna-updates/main/property.json';

  /// CI: `--dart-define=APP_BUILD=<run number>`; local / purani build par khali.
  static const build = String.fromEnvironment('APP_BUILD');
}
