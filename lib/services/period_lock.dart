import '../db/user_repository.dart';

/// Mahina band (books lock): owner kisi tareekh tak ka hisaab band kar de to us tareekh tak ki koi raqam
/// nayi nahi banti, badalti ya mitti nahi — pichle mahinon ka P&L / Balance Sheet baad mein nahi badalta.
///
/// Sirf is device par likhne ko rokta hai; sync se aane wali rows (doosre device ka kaam) kabhi nahi rukti.
class PeriodLock {
  PeriodLock._();

  static const settingKey = 'books_locked_until';

  /// Har paise wali table ki "tareekh" wali column.
  static const dateColumn = <String, String>{
    'payments': 'paid_on',
    'expenses': 'date',
  };

  /// In fields ki tabdeeli hisaab badalti hai (baqi — note, due_date — chal sakti hain).
  static const _moneyFields = <String>{'amount', 'deleted', 'status', 'side', 'deal_id', 'method', 'paid_on', 'date'};

  /// Khali = koi lock nahi. Warna 'YYYY-MM-DD' (is din samait band).
  static String get lockedUntil => GymSettings.get(settingKey);

  static bool get isLocked => lockedUntil.isNotEmpty;

  static bool isClosed(String? ymd) {
    final lock = lockedUntil;
    if (lock.isEmpty || ymd == null || ymd.isEmpty) return false;
    return ymd.compareTo(lock) <= 0;
  }

  static ArgumentError _err() => ArgumentError(
      'Books are closed up to $lockedUntil. Enter it in an open date, or ask the owner to reopen the month (Settings → Close month).');

  /// Nayi row: us ki tareekh band muddat mein na ho.
  static void checkInsert(String table, Map<String, Object?> values) {
    final col = dateColumn[table];
    if (col == null || col.isEmpty || !isLocked) return;
    final d = values[col]?.toString();
    if (isClosed(d)) throw _err();
  }

  /// Purani row badalna / mitana: purani tareekh band ho (ya nayi tareekh band muddat mein ja rahi ho) aur paise
  /// wala field badal raha ho to rok do. [oldDate] = row ki maujooda tareekh.
  static void checkUpdate(String table, Map<String, Object?> values, String? oldDate) {
    final col = dateColumn[table];
    if (col == null || col.isEmpty || !isLocked) return;
    if (!values.keys.any(_moneyFields.contains)) return;
    final newDate = values[col]?.toString();
    if (isClosed(oldDate) || isClosed(newDate)) throw _err();
  }
}
