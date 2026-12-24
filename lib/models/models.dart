import '../db/gym_db.dart';

class Expense {
  final String id;
  final String category;
  final double amount;
  final String date;
  final String note;
  final String paidTo;
  final String method;

  const Expense({
    required this.id,
    required this.category,
    required this.amount,
    required this.date,
    this.note = '',
    this.paidTo = '',
    this.method = 'Cash',
  });

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: mStr(m, 'id'),
        category: mStr(m, 'category'),
        amount: mDbl(m, 'amount'),
        date: mStr(m, 'date'),
        note: mStr(m, 'note'),
        paidTo: mStr(m, 'paid_to'),
        method: mStr(m, 'method').isEmpty ? 'Cash' : mStr(m, 'method'),
      );

  Map<String, Object?> toMap() => {
        'category': category,
        'amount': amount,
        'date': date,
        'note': note,
        'paid_to': paidTo,
        'method': method,
      };
}

class AppUser {
  final String id;
  final String username;
  final String displayName;
  final String passwordHash;
  final String role; // admin / manager / reception
  final bool active;

  const AppUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.passwordHash,
    required this.role,
    this.active = true,
  });

  factory AppUser.fromMap(Map<String, Object?> m) => AppUser(
        id: mStr(m, 'id'),
        username: mStr(m, 'username'),
        displayName: mStr(m, 'display_name'),
        passwordHash: mStr(m, 'password_hash'),
        role: mStr(m, 'role').isEmpty ? 'reception' : mStr(m, 'role'),
        active: mBool(m, 'active'),
      );
}
