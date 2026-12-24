import 'package:flutter_test/flutter_test.dart';

import 'package:hanna_property/services/audit.dart';
import 'package:hanna_property/services/perm.dart';
import 'package:hanna_property/services/session.dart';
import 'package:hanna_property/sync/gym_sync.dart';
import 'package:hanna_property/utils/fmt.dart';

void main() {
  group('staff permissions', () {
    final today = Fmt.todayYmd();
    final old = Fmt.ymd(Fmt.today().subtract(const Duration(days: 3)));

    test('staff cannot touch deals, money or audit', () {
      Session.role = 'reception';
      expect([Perm.canDeals, Perm.canExpenses, Perm.canReports, Perm.canDelete, Perm.canSeeMinPrice, Perm.canSeeAudit, Perm.canVoidPayment(today)],
          everyElement(isFalse));
    });
    test('manager voids only today', () {
      Session.role = 'manager';
      expect(Perm.canVoidPayment(today), isTrue);
      expect(Perm.canVoidPayment(old), isFalse);
      expect(Perm.canSeeAudit, isFalse);
    });
    test('owner can do everything', () {
      Session.role = 'admin';
      expect(Perm.canVoidPayment(old), isTrue);
      expect(Perm.canSeeAudit, isTrue);
    });
  });

  group('device approval', () {
    test('not-added message tells the Device ID and the collection', () {
      final m = GymSync.notAddedMessage('abc123UID');
      expect(m, contains('abc123UID'));
      expect(m, contains('gym_members'));
    });
  });

  group('audit', () {
    test('audit entry parsing and risk flag', () {
      final e = AuditEntry.fromMap({'id': 'a', 'at': 5, 'action': 'payment_void', 'amount': 1200, 'user': 'Ali'});
      expect(e.risky, isTrue);
      expect(e.amount, 1200);
      expect(AuditEntry.fromMap({'id': 'b', 'action': 'payment'}).risky, isFalse);
      for (final a in Audit.risky) {
        expect(Audit.actions.containsKey(a), isTrue, reason: a);
      }
    });
  });
}
