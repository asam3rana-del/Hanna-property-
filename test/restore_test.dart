import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hanna_property/db/gym_db.dart';
import 'package:hanna_property/db/property_repo.dart';
import 'package:hanna_property/models/property_models.dart';
import 'package:hanna_property/services/backup_service.dart';
import 'package:hanna_property/sync/gym_sync.dart';

import 'helpers.dart';

/// Yaad-dasht wala cloud (Firestore ki jagah).
class FakeCloud implements SyncCloud {
  final Map<String, Map<String, Map<String, Object?>>> data = {};
  final Map<String, Map<String, int>> at = {};
  final List<String> pushedIds = [];
  int _clock = 1000;
  Completer<void>? block; // pull ko atkane ke liye
  bool offline = false;

  void put(String table, Map<String, Object?> row) {
    final id = '${row['id']}';
    (data[table] ??= {})[id] = {...row}..remove('dirty');
    (at[table] ??= {})[id] = ++_clock;
  }

  @override
  String get uid => 'me';
  @override
  Future<Map<String, Object?>?> getTop(String path) async => {'gym': '', 'owner': true};
  @override
  Future<void> deleteTop(String path) async {}
  @override
  Future<List<CloudDoc>> membersOf(String code) async => [];
  @override
  Future<Map<String, int>> readState() async => {};
  @override
  Future<void> setAll(String table, Map<String, Map<String, Object?>> docs) async {
    if (offline) throw StateError('offline');
    docs.forEach((id, r) {
      put(table, r);
      pushedIds.add(id);
    });
  }

  @override
  Future<List<CloudDoc>> pageAfter(String table, int since, String lastId, int limit) async {
    if (offline) throw StateError('offline');
    await block?.future;
    final l = [for (final e in (data[table] ?? {}).entries) CloudDoc(e.key, e.value, at[table]![e.key]!)]
      ..sort((a, b) => a.serverMicros.compareTo(b.serverMicros));
    return l.where((d) => d.serverMicros > since).take(limit).toList();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeCloud cloud;
  late Directory tmp;

  setUp(() async {
    await freshDb();
    tmp = await Directory.systemTemp.createTemp('hp_restore');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (c) async => tmp.path);
    cloud = FakeCloud();
    GymSync.testCloud = cloud;
    await GymSync.setSyncMode('manual');
  });
  tearDown(() => GymSync.testCloud = null);

  Future<String> client(String name) => ClientRepo.save(Client(id: '', name: name));
  Future<String> nameOf(String id) async => (await ClientRepo.get(id))?.name ?? '-';
  Future<File> backup() async {
    final f = File('${tmp.path}/b${DateTime.now().microsecondsSinceEpoch}.hfbackup');
    await (await GymDb.instance.database).execute('VACUUM INTO ?', [f.path]);
    return f;
  }

  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

  test('purana backup cloud ke naye record ko nahi dabata; jo cloud par nahi wo chala jata hai', () async {
    final a = await client('Purana naam'), same = await client('Wohi');
    await GymSync.instance.syncNow();
    final old = await backup(); // is waqt tak: Purana naam
    final db = await GymDb.instance.database;

    await tick();
    await ClientRepo.save(Client(id: a, name: 'Naya naam'));
    final later = await client('Baad mein bana');
    await GymSync.instance.syncNow();
    expect(cloud.data['clients']![a]!['name'], 'Naya naam');
    // Cloud se ek record ghaib (kabhi pohncha hi nahi) — backup mein hai.
    cloud.data['clients']!.remove(same);
    expect(db.isOpen, isTrue);

    expect((await BackupService.restoreFrom(old)).ok, isTrue);
    expect(await nameOf(a), 'Purana naam');
    expect(await nameOf(later), '-');

    cloud.pushedIds.clear();
    await GymSync.instance.syncNow();
    expect(cloud.data['clients']![a]!['name'], 'Naya naam', reason: 'cloud ka naya record mehfooz');
    expect(await nameOf(a), 'Naya naam');
    expect(await nameOf(later), 'Baad mein bana');
    expect(cloud.data['clients']!.containsKey(same), isTrue, reason: 'cloud par na tha to bheja');
    expect(cloud.pushedIds, isNot(contains(a)));
    expect(cloud.pushedIds, isNot(contains(later)));
  });

  test('restore ke waqt atki hui sync baad mein apna nishan nahi likhti', () async {
    final a = await client('Ek');
    await GymSync.instance.syncNow();
    cloud.put('clients', {...cloud.data['clients']![a]!, 'name': 'Doosre phone se', 'updated_at': DateTime.now().millisecondsSinceEpoch + 5000});
    cloud.block = Completer<void>();
    final stuck = GymSync.instance.syncNow();
    await tick();
    await GymSync.instance.holdForRestore(wait: const Duration(milliseconds: 50));
    expect(await GymSync.instance.syncNow(), contains('restored'), reason: 'restore ke dauran nayi sync nahi');
    await GymSync.resetMarkers();
    cloud.block!.complete();
    cloud.block = null;
    await stuck;
    final p = await SharedPreferences.getInstance();
    expect(p.getKeys().where((k) => k.startsWith('sync_pull_')), isEmpty);
    expect(await nameOf(a), 'Ek');
    GymSync.instance.releaseAfterRestore();
    await GymSync.instance.syncNow();
    expect(await nameOf(a), 'Doosre phone se');
  });

  test('milaan ke beech net jaye to kuch upar nahi jata; agli dafa poora hota hai', () async {
    final a = await client('Naya');
    await GymSync.instance.syncNow();
    await GymSync.resetMarkers();
    cloud.pushedIds.clear();
    cloud.offline = true;
    await GymSync.instance.syncNow();
    expect(cloud.pushedIds, isEmpty);
    cloud.offline = false;
    await GymSync.instance.syncNow();
    expect(cloud.pushedIds, isNot(contains(a)), reason: 'wohi record dobara nahi bhejta (quota)');
  });

  test('na-bheja data ginta hai', () async {
    await GymSync.instance.syncNow();
    await client('Bheja nahi');
    cloud.offline = true;
    expect(await GymSync.instance.sendUnsent(), greaterThan(0));
    cloud.offline = false;
    expect(await GymSync.instance.sendUnsent(), 0);
  });

  test('restore ke beech screens DB maangen to bhi sahi data; ek waqt mein ek hi restore', () async {
    final a = await client('Backup wala');
    final f = await backup();
    await tick();
    await ClientRepo.save(Client(id: a, name: 'Badla hua'));
    var stop = false;
    final reads = () async {
      while (!stop) {
        try {
          await ClientRepo.list();
        } catch (_) {/* band hoti DB par adhi query — screen dobara parh leti hai */}
        await Future<void>.delayed(Duration.zero);
      }
    }();
    final r = await Future.wait([BackupService.restoreFrom(f), BackupService.restoreFrom(f)]);
    stop = true;
    await reads;
    expect(r.where((e) => e.ok), hasLength(1));
    expect(await nameOf(a), 'Backup wala');
  });

  test('kharab file: data wahi rehta hai aur sync wapas chalti hai', () async {
    final a = await client('Mehfooz');
    final bad = File('${tmp.path}/bad.hfbackup')..writeAsStringSync('ye database nahi');
    expect((await BackupService.restoreFrom(bad)).ok, isFalse);
    expect(await nameOf(a), 'Mehfooz');
    expect(await GymSync.instance.syncNow(), contains('Synced'));
  });

  test('doosri agency ka backup pehchana jata hai', () async {
    await client('Hamara');
    final ours = await backup();
    expect(await BackupService.sharesNothing(ours), isFalse);
    await GymDb.instance.close();
    await freshDb();
    await client('Kisi aur ka');
    expect(await BackupService.sharesNothing(ours), isTrue);
  });
}
