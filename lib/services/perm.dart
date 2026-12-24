import '../utils/fmt.dart';
import 'session.dart';

/// Staff ki ijazatein (ek jagah). Roles: admin (owner), manager, reception (staff).
///
///  * Staff: property, client, talab aur match. Saude, paise, commission, kharche, report NAHI.
///  * Manager: upar sab + saude, raseed, commission, kharche, report. Raqam void sirf AAJ ki.
///  * Owner (admin): sab kuch; staff, cloud, audit log.
///
/// Screens button chhupati hain; GymDb/GymTx write gates bhi normal app write paths rokte hain.
class Perm {
  Perm._();

  static bool get canManage => Session.canManage;
  static bool get canDeals => canManage;
  static bool get canExpenses => canManage;
  static bool get canReports => canManage;
  static bool get canSeeMinPrice => canManage;
  static bool get canDelete => canManage;
  static bool get canSeeAudit => Session.isAdmin;

  /// Raqam ki entry void karna: owner hamesha, manager sirf aaj ki.
  static bool canVoidPayment(String paidOn) => Session.isAdmin || (Session.isManager && paidOn == Fmt.todayYmd());

  /// Central write gate used by GymDb and GymTx. UI visibility is not a security boundary.
  /// This protects normal application code paths; it is not a substitute for server-side
  /// authorization against a modified/rooted client.
  static void authorizeWrite(String table, String operation, Map<String, Object?> values) {
    final insert = operation == 'insert';

    // Audit is append-only for every role, including the owner.
    if (table == 'audit_log') {
      if (insert) return;
      throw const PermissionDenied('modify audit history');
    }
    if (!Session.isLoggedIn) throw const PermissionDenied('login required');
    if (Session.isAdmin) return;

    if (Session.isManager) {
      if (table == 'users' || table == 'settings') {
        throw PermissionDenied('manage $table');
      }
      return;
    }

    // Staff: property / client / talab ka kaam. Mitana, saude aur paise nahi.
    const staffTables = <String>{'clients', 'properties', 'property_photos', 'requirements', 'match_log'};
    if (staffTables.contains(table)) {
      final deleting = !insert && (values['deleted'] == 1 || values['deleted'] == true);
      if (!deleting) return;
      throw PermissionDenied('delete $table');
    }

    throw PermissionDenied('$operation $table');
  }

  static void require(bool ok, [String what = '']) {
    if (!ok) throw PermissionDenied(what);
  }
}

class PermissionDenied implements Exception {
  final String what;
  const PermissionDenied([this.what = '']);

  @override
  String toString() => 'Permission denied${what.isEmpty ? '' : ': $what'} (ask the owner)';
}
