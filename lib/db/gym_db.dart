import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../services/period_lock.dart';
import '../services/perm.dart';
import '../services/session.dart';

/// Hanna Property ki local SQLite database.
///
/// Har sync hone wali table ke 4 sync columns hain:
///  * `id` TEXT — UUID (do devices ki IDs kabhi nahi takratein)
///  * `updated_at` — aakhri tabdeeli (ms); do devices mein takrao par nayi tabdeeli jeetti hai
///  * `deleted` — 1 = mitaya gaya (row rehti hai taake delete doosre devices tak pohnche)
///  * `dirty` — 1 = abhi cloud par nahi gayi
class GymDb {
  GymDb._();
  static final GymDb instance = GymDb._();

  static const fileName = 'hanna_property.db';
  static const schemaVersion = 1;

  /// Cloud ke saath sync hone wali tables (is tarteeb mein push / pull).
  static const syncTables = <String>[
    'settings',
    'users',
    'clients',
    'properties',
    'property_photos',
    'requirements',
    'match_log',
    'deals',
    'payments',
    'expenses',
    'audit_log',
  ];

  /// Har likhne par barhta hai — screens isay sun kar refresh hoti hain.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  /// Local tabdeeli ke baad (sync worker yahan jurta hai).
  static void Function()? onLocalWrite;

  static const _uuid = Uuid();
  static String newId() => _uuid.v4();

  Database? _db;
  Future<Database>? _opening;
  Completer<void>? _gate;
  final Map<String, Set<String>> _columns = {};

  /// Branch ki DB file (BranchService set karta hai). Pehli / akeli branch = [fileName].
  static String activeFile = fileName;

  static const _zoneKey = #hannaGymDbOverride;

  /// [withFile] ke andar kisi aur branch ki DB; warna is device ki maujooda branch.
  Future<Database> get database async {
    final o = Zone.current[_zoneKey];
    if (o is Database) return o;
    final g = _gate;
    if (g != null && Zone.current[_ownerKey] != true) await g.future; // restore chal raha hai
    final d = _db;
    if (d != null) return d;
    return _db = await (_opening ??= _open().whenComplete(() => _opening = null));
  }

  static const _ownerKey = #hannaGymDbExclusive;

  /// Restore: [body] ke dauran DB sirf usi ke paas. Koi screen / timer beech mein DB maange to intezar kare —
  /// warna file badalte waqt purani (ya khali) file dobara khul sakti thi.
  Future<T> exclusive<T>(Future<T> Function() body) async {
    while (_gate != null) {
      await _gate!.future;
    }
    final g = _gate = Completer<void>();
    try {
      return await runZoned(body, zoneValues: {_ownerKey: true});
    } finally {
      _gate = null;
      g.complete();
    }
  }

  Future<String> get path async => join(await getDatabasesPath(), activeFile);

  /// Kisi aur branch ki file par [body] chalao (sab repos usi DB ko parhte hain) — combined report ke liye.
  /// Maujooda branch ki file ho to seedha chalta hai.
  Future<T> withFile<T>(String file, Future<T> Function() body) async {
    if (file == activeFile) return body();
    final other = await _open(join(await getDatabasesPath(), file));
    try {
      return await runZoned(body, zoneValues: {_zoneKey: other});
    } finally {
      await other.close();
    }
  }

  Future<Database> _open([String? at]) async {
    final p = at ?? await path;
    await _copyBeforeUpgrade(p);
    return openDatabase(
      p,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = OFF');
      },
      onCreate: (db, version) async {
        await createSchema(db);
      },
      onUpgrade: (db, oldV, newV) async {
        // Purana data kabhi na mitayein: sirf nayi tables (IF NOT EXISTS) aur naye columns (_addColumn).
        await createSchema(db);
      },
    );
  }

  // ignore: unused_element
  static Future<void> _addColumn(Database db, String table, String column, String type) async {
    final cols = (await db.rawQuery('PRAGMA table_info($table)')).map((r) => r['name']?.toString()).toSet();
    if (!cols.contains(column)) await db.execute('ALTER TABLE $table ADD COLUMN $column $type');
  }

  /// Schema badalne (app update) se pehle DB file ki copy `pre_upgrade/` mein — update mein kuch ghalat ho to
  /// data wapas. Aakhri 3 rakhte hain. Koi ghalti app ko nahi rokti.
  static Future<void> _copyBeforeUpgrade(String dbPath) async {
    try {
      final f = File(dbPath);
      if (!await f.exists()) return;
      final ro = await openReadOnlyDatabase(dbPath);
      final v = await ro.getVersion();
      await ro.close();
      if (v <= 0 || v >= schemaVersion) return;
      final dir = Directory(join(File(dbPath).parent.path, 'pre_upgrade'));
      if (!await dir.exists()) await dir.create(recursive: true);
      await f.copy(join(dir.path, 'hanna_property-v$v-${DateTime.now().millisecondsSinceEpoch}.db'));
      final old = dir.listSync().whereType<File>().toList()..sort((a, b) => b.path.compareTo(a.path));
      for (final x in old.skip(3)) {
        try {
          x.deleteSync();
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Restore ke liye: DB band karo (file badalne se pehle), phir agla call nayi file kholega.
  Future<void> close() async {
    try {
      await _opening; // khulti hui DB bhi band ho
    } catch (_) {}
    final d = _db;
    _db = null;
    _columns.clear();
    if (d != null) await d.close();
  }

  static const _sync = 'created_at INTEGER NOT NULL DEFAULT 0, '
      'updated_at INTEGER NOT NULL DEFAULT 0, '
      'deleted INTEGER NOT NULL DEFAULT 0, '
      'dirty INTEGER NOT NULL DEFAULT 1';

  /// `IF NOT EXISTS` — dobara chalana mehfooz hai.
  static Future<void> createSchema(Database db) async {
    final stmts = <String>[
      'CREATE TABLE IF NOT EXISTS settings (id TEXT PRIMARY KEY, value TEXT, $_sync)',
      'CREATE TABLE IF NOT EXISTS users (id TEXT PRIMARY KEY, username TEXT NOT NULL, display_name TEXT, '
          'password_hash TEXT, role TEXT NOT NULL DEFAULT \'reception\', active INTEGER NOT NULL DEFAULT 1, $_sync)',
      // Khareedar, malik, kirayedar, doosre dealer — sab ek hi fehrist mein. roles: comma se ("buyer,seller").
      'CREATE TABLE IF NOT EXISTS clients (id TEXT PRIMARY KEY, code TEXT, name TEXT NOT NULL, father_name TEXT, phone TEXT, '
          'phone2 TEXT, cnic TEXT, address TEXT, roles TEXT, notes TEXT, $_sync)',
      // marla_sqft: is ilaqe ka marla (225 / 272.25) — har property ke saath mehfooz, setting badalne se purana nahi badalta.
      'CREATE TABLE IF NOT EXISTS properties (id TEXT PRIMARY KEY, code TEXT, purpose TEXT NOT NULL DEFAULT \'sale\', '
          'type TEXT NOT NULL DEFAULT \'plot\', title TEXT, area TEXT, address TEXT, city TEXT, size REAL NOT NULL DEFAULT 0, '
          'unit TEXT NOT NULL DEFAULT \'marla\', marla_sqft REAL NOT NULL DEFAULT 225, demand REAL NOT NULL DEFAULT 0, '
          'min_price REAL NOT NULL DEFAULT 0, beds INTEGER NOT NULL DEFAULT 0, features TEXT, map_url TEXT, owner_id TEXT, '
          'status TEXT NOT NULL DEFAULT \'available\', notes TEXT, listed_on TEXT, $_sync)',
      'CREATE TABLE IF NOT EXISTS property_photos (id TEXT PRIMARY KEY, property_id TEXT NOT NULL, data TEXT, '
          'sort INTEGER NOT NULL DEFAULT 0, $_sync)',
      // Kis ko kya chahiye. areas: comma se. type 'any' = koi bhi.
      'CREATE TABLE IF NOT EXISTS requirements (id TEXT PRIMARY KEY, client_id TEXT NOT NULL, purpose TEXT NOT NULL DEFAULT \'sale\', '
          'type TEXT NOT NULL DEFAULT \'any\', areas TEXT, size_min REAL NOT NULL DEFAULT 0, size_max REAL NOT NULL DEFAULT 0, '
          'unit TEXT NOT NULL DEFAULT \'marla\', marla_sqft REAL NOT NULL DEFAULT 225, budget_min REAL NOT NULL DEFAULT 0, '
          'budget_max REAL NOT NULL DEFAULT 0, beds INTEGER NOT NULL DEFAULT 0, notes TEXT, follow_up TEXT, '
          'status TEXT NOT NULL DEFAULT \'open\', $_sync)',
      // Kaun si property kis ki talab par WhatsApp ki (outcome: sent / rejected).
      'CREATE TABLE IF NOT EXISTS match_log (id TEXT PRIMARY KEY, requirement_id TEXT NOT NULL, property_id TEXT NOT NULL, '
          'outcome TEXT NOT NULL DEFAULT \'sent\', at TEXT, by_user TEXT, $_sync)',
      // Sauda. Kabhi mitaya nahi jata: status open / completed / cancelled.
      'CREATE TABLE IF NOT EXISTS deals (id TEXT PRIMARY KEY, code TEXT, purpose TEXT NOT NULL DEFAULT \'sale\', property_id TEXT NOT NULL, '
          'seller_id TEXT NOT NULL, buyer_id TEXT NOT NULL, requirement_id TEXT, price REAL NOT NULL DEFAULT 0, '
          'security REAL NOT NULL DEFAULT 0, deal_date TEXT NOT NULL, transfer_date TEXT, comm_seller REAL NOT NULL DEFAULT 0, '
          'comm_buyer REAL NOT NULL DEFAULT 0, dealer_id TEXT, dealer_share REAL NOT NULL DEFAULT 0, '
          'status TEXT NOT NULL DEFAULT \'open\', closed_on TEXT, cancel_reason TEXT, notes TEXT, $_sync)',
      // side: price (khareedar -> malik) / comm_seller / comm_buyer (hamari commission; wapsi manfi) / dealer (sub-dealer ko diya).
      // held (sirf price): seller = malik ko mil gaye, office = hamare paas amanat, returned = khareedar ko wapas.
      // Ghalat entry mitti nahi: status void + wajah.
      'CREATE TABLE IF NOT EXISTS payments (id TEXT PRIMARY KEY, deal_id TEXT NOT NULL, side TEXT NOT NULL DEFAULT \'price\', '
          'label TEXT, amount REAL NOT NULL DEFAULT 0, method TEXT, paid_on TEXT NOT NULL, receipt_no TEXT, held TEXT, handed_on TEXT, '
          'note TEXT, received_by TEXT, status TEXT NOT NULL DEFAULT \'active\', void_reason TEXT, $_sync)',
      'CREATE TABLE IF NOT EXISTS expenses (id TEXT PRIMARY KEY, category TEXT NOT NULL, amount REAL NOT NULL DEFAULT 0, '
          'date TEXT NOT NULL, note TEXT, paid_to TEXT, method TEXT, $_sync)',
      // ---- Audit log: kaun, kab, kya — sirf naya likha jata hai, kabhi badla / mitaya nahi ----
      'CREATE TABLE IF NOT EXISTS audit_log (id TEXT PRIMARY KEY, at INTEGER NOT NULL DEFAULT 0, user TEXT, role TEXT, '
          'device TEXT, action TEXT NOT NULL, entity TEXT, entity_id TEXT, summary TEXT, amount REAL NOT NULL DEFAULT 0, $_sync)',
      'CREATE INDEX IF NOT EXISTS ix_audit_at ON audit_log(at)',
      'CREATE INDEX IF NOT EXISTS ix_prop_status ON properties(status, purpose, type)',
      'CREATE INDEX IF NOT EXISTS ix_prop_owner ON properties(owner_id)',
      'CREATE INDEX IF NOT EXISTS ix_photo_prop ON property_photos(property_id, sort)',
      'CREATE INDEX IF NOT EXISTS ix_req_client ON requirements(client_id)',
      'CREATE INDEX IF NOT EXISTS ix_req_status ON requirements(status, purpose)',
      'CREATE INDEX IF NOT EXISTS ix_mlog ON match_log(requirement_id, property_id)',
      'CREATE INDEX IF NOT EXISTS ix_deal_prop ON deals(property_id, status)',
      'CREATE INDEX IF NOT EXISTS ix_pay_deal ON payments(deal_id, side)',
      'CREATE INDEX IF NOT EXISTS ix_pay_date ON payments(paid_on)',
      'CREATE INDEX IF NOT EXISTS ix_exp_date ON expenses(date)',
    ];
    for (final s in stmts) {
      await db.execute(s);
    }
    for (final t in syncTables) {
      await db.execute('CREATE INDEX IF NOT EXISTS ix_${t}_dirty ON $t(dirty)');
    }
  }

  /// Table ke column names (cloud se aaye anjaan fields chhorne ke liye).
  Future<Set<String>> columnsOf(String table) async {
    final cached = _columns[table];
    if (cached != null) return cached;
    final db = await database;
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    final set = rows.map((r) => (r['name'] ?? '').toString()).where((e) => e.isNotEmpty).toSet();
    _columns[table] = set;
    return set;
  }

  static int nowMs() => DateTime.now().millisecondsSinceEpoch;

  void notifyChanged({bool local = true}) {
    changes.value++;
    if (local) onLocalWrite?.call();
  }

  /// First-run setup is allowed only while the database has no account yet.
  /// After the first account exists, all writes require an authenticated role.
  Future<void> _authorizeWrite(String table, String operation, Map<String, Object?> values) async {
    if (!Session.isLoggedIn) {
      final db = await database;
      final count = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM users WHERE deleted = 0')) ?? 0;
      final bootstrapTable = table == 'settings' || table == 'users';
      final bootstrapAdmin = table != 'users' || (values['role'] ?? '') == 'admin';
      if (count == 0 && bootstrapTable && bootstrapAdmin) return;
    }
    Perm.authorizeWrite(table, operation, values);
  }

  /// Nayi row. [values] mein `id` ho to wahi (warna naya UUID). Wapas: id.
  Future<String> insert(String table, Map<String, Object?> values) async {
    await _authorizeWrite(table, 'insert', values);
    PeriodLock.checkInsert(table, values);
    final db = await database;
    final now = nowMs();
    final row = Map<String, Object?>.from(values);
    final given = row['id'];
    final id = (given is String && given.isNotEmpty) ? given : newId();
    row['id'] = id;
    row['created_at'] = now;
    row['updated_at'] = now;
    row['deleted'] = 0;
    row['dirty'] = 1;
    await db.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
    notifyChanged();
    return id;
  }

  /// Kai nayi rows EK transaction mein (sale + items + stock: ya sab save, ya kuch nahi). Wapas: ids.
  Future<List<String>> insertAll(List<(String, Map<String, Object?>)> rows) async {
    for (final (table, values) in rows) {
      await _authorizeWrite(table, 'insert', values);
      PeriodLock.checkInsert(table, values);
    }
    final db = await database;
    final now = nowMs();
    final ids = <String>[];
    await db.transaction((txn) async {
      for (final (table, values) in rows) {
        final row = Map<String, Object?>.from(values);
        final given = row['id'];
        final id = (given is String && given.isNotEmpty) ? given : newId();
        row['id'] = id;
        row['created_at'] = now;
        row['updated_at'] = now;
        row['deleted'] = 0;
        row['dirty'] = 1;
        await txn.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
        ids.add(id);
      }
    });
    notifyChanged();
    return ids;
  }

  /// Kai kaam EK transaction mein, jaanch samait (maslan raqam: "kitna baqi" dekho + entry). Do kaam
  /// ek saath (do button / double tap) aayen to SQLite inhein ek ke baad ek chalata hai — dono purani ginti par
  /// faisla nahi kar sakte. Ghalti par kuch bhi save nahi hota.
  Future<T> atomic<T>(Future<T> Function(GymTx tx) body) async {
    final db = await database;
    final r = await db.transaction((txn) => body(GymTx(txn)));
    notifyChanged();
    return r;
  }

  /// Maujooda row ke kuch fields badlo.
  Future<void> update(String table, String id, Map<String, Object?> values) async {
    await _authorizeWrite(table, 'update', values);
    final db = await database;
    await _lockCheckUpdate(db, table, id, values);
    final row = Map<String, Object?>.from(values)
      ..remove('id')
      ..remove('created_at');
    row['updated_at'] = nowMs();
    row['dirty'] = 1;
    await db.update(table, row, where: 'id = ?', whereArgs: [id]);
    notifyChanged();
  }

  /// Band mahine ki row ka paise wala field badalna / mitana mana.
  static Future<void> _lockCheckUpdate(DatabaseExecutor db, String table, String id, Map<String, Object?> values) async {
    if (!PeriodLock.isLocked || !PeriodLock.dateColumn.containsKey(table)) return;
    final col = PeriodLock.dateColumn[table]!;
    final r = await db.rawQuery('SELECT $col AS d FROM $table WHERE id = ?', [id]);
    PeriodLock.checkUpdate(table, values, r.isEmpty ? null : r.first['d']?.toString());
  }

  /// Delete = `deleted = 1` (row cloud par bhi "mitayi gayi" ke taur par jati hai).
  Future<void> softDelete(String table, String id) => update(table, id, {'deleted': 1});

  Future<Map<String, Object?>?> byId(String table, String id) async {
    final db = await database;
    final rows = await db.query(table, where: 'id = ? AND deleted = 0', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<Map<String, Object?>>> rows(String sql, [List<Object?> args = const []]) async {
    final db = await database;
    return db.rawQuery(sql, args);
  }

  Future<double> sum(String sql, [List<Object?> args = const []]) async {
    final r = await rows(sql, args);
    if (r.isEmpty) return 0;
    final v = r.first.values.first;
    return v is num ? v.toDouble() : 0;
  }

  Future<int> count(String sql, [List<Object?> args = const []]) async {
    final r = await rows(sql, args);
    if (r.isEmpty) return 0;
    final v = r.first.values.first;
    return v is num ? v.toInt() : 0;
  }
}

/// Map se mehfooz parhne ke helpers (DB / cloud dono ke liye).
String mStr(Map<String, Object?> m, String k) => (m[k] ?? '').toString();
String? mStrN(Map<String, Object?> m, String k) {
  final v = m[k];
  if (v == null) return null;
  final s = v.toString();
  return s.isEmpty ? null : s;
}

double mDbl(Map<String, Object?> m, String k) {
  final v = m[k];
  if (v is num) return v.toDouble();
  return double.tryParse('${v ?? ''}') ?? 0;
}

int mInt(Map<String, Object?> m, String k) {
  final v = m[k];
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}') ?? 0;
}

int? mIntN(Map<String, Object?> m, String k) {
  final v = m[k];
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse('$v');
}

bool mBool(Map<String, Object?> m, String k) => mInt(m, k) != 0;


/// [GymDb.atomic] ke andar ke kaam.
class GymTx {
  GymTx(this.txn);
  final Transaction txn;

  Future<String> insert(String table, Map<String, Object?> values) async {
    Perm.authorizeWrite(table, 'insert', values);
    PeriodLock.checkInsert(table, values);
    final now = GymDb.nowMs();
    final row = Map<String, Object?>.from(values);
    final given = row['id'];
    final id = (given is String && given.isNotEmpty) ? given : GymDb.newId();
    row['id'] = id;
    row['created_at'] = now;
    row['updated_at'] = now;
    row['deleted'] = 0;
    row['dirty'] = 1;
    await txn.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
    return id;
  }

  Future<void> update(String table, String id, Map<String, Object?> values) async {
    Perm.authorizeWrite(table, 'update', values);
    await GymDb._lockCheckUpdate(txn, table, id, values);
    final row = Map<String, Object?>.from(values)
      ..remove('id')
      ..remove('created_at');
    row['updated_at'] = GymDb.nowMs();
    row['dirty'] = 1;
    await txn.update(table, row, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> rows(String sql, [List<Object?> args = const []]) => txn.rawQuery(sql, args);

  Future<double> sum(String sql, [List<Object?> args = const []]) async {
    final r = await txn.rawQuery(sql, args);
    if (r.isEmpty) return 0;
    final v = r.first.values.first;
    return v is num ? v.toDouble() : 0;
  }

}
