import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../db/gym_db.dart';
import '../db/user_repository.dart';
import 'session.dart';

/// Ek branch = ek alag gym: apni DB file (members, fees, stock, staff), apna Gym Code (cloud sync).
class Branch {
  final String id;
  final String name;
  final String file;
  const Branch({required this.id, required this.name, required this.file});

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'file': file};
  factory Branch.fromJson(Map<String, Object?> m) =>
      Branch(id: '${m['id'] ?? ''}', name: '${m['name'] ?? ''}', file: '${m['file'] ?? GymDb.fileName}');
}

/// Multi-branch (ek maalik, kai gym): is device par kaun si branch khuli hai, aur branches ki fehrist.
///
/// * Har branch ki alag DB file — ek branch ka data doosri mein kabhi nahi milta.
/// * Cloud: sab branches ek hi Firebase project mein, har branch ka apna Gym Code. Owner ke device ko
///   Firebase `gym_members/<device>` mein `branches: ["CODE-2", …]` dein (docs/CLOUD_SYNC_SETUP.md).
/// * Branch badalne par login dobara (har branch ke apne staff / password).
class BranchService {
  BranchService._();

  static const _kList = 'branches_list';
  static const _kActive = 'branch_active';
  static const mainId = 'main';

  /// Har branch ke apne sync prefs (Gym Code waghera) — branch badalne par yeh badal jate hain.
  /// Biometric bhi: har branch ki apni machine (IP / password / aakhri punch).
  static const _scopedKeys = [
    'sync_gym_code', 'sync_last_ok', 'sync_member_ok', 'sync_member_ok_at', 'sync_device_owner',
    'bio_ip', 'bio_port', 'bio_pass', 'bio_auto', 'bio_every', 'bio_last_ms', 'bio_unknown', 'bio_last_run',
  ];

  static List<Branch> _list = const [];
  static String _active = mainId;

  static List<Branch> get all => List.unmodifiable(_list);
  static bool get isMulti => _list.length > 1;
  static Branch get active => _list.firstWhere((b) => b.id == _active, orElse: () => _list.first);

  /// main() mein GymDb kholne se pehle.
  static Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kList);
    var list = <Branch>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        list = [for (final m in (jsonDecode(raw) as List)) Branch.fromJson(Map<String, Object?>.from(m as Map))];
      } catch (_) {}
    }
    if (!list.any((b) => b.id == mainId)) {
      list.insert(0, const Branch(id: mainId, name: 'Main branch', file: GymDb.fileName));
    }
    _list = list;
    _active = p.getString(_kActive) ?? mainId;
    if (!_list.any((b) => b.id == _active)) _active = mainId;
    GymDb.activeFile = active.file;
  }

  static Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kList, jsonEncode([for (final b in _list) b.toJson()]));
  }

  /// Nayi branch (khali DB; pehli dafa kholne par owner ka account / setup).
  static Future<Branch> add(String name) async {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError('Enter the branch name');
    if (_list.any((b) => b.name.toLowerCase() == n.toLowerCase())) throw ArgumentError('A branch with this name already exists');
    final id = GymDb.newId().substring(0, 8);
    final b = Branch(id: id, name: n, file: 'hanna_property_$id.db');
    _list = [..._list, b];
    await _save();
    return b;
  }

  static Future<void> rename(String id, String name) async {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError('Enter the branch name');
    _list = [for (final b in _list) b.id == id ? Branch(id: b.id, name: n, file: b.file) : b];
    await _save();
  }

  /// Is device par doosri branch kholo. Baad mein LoginScreen par bhejein.
  static Future<void> switchTo(String id) async {
    if (id == _active || !_list.any((b) => b.id == id)) return;
    final p = await SharedPreferences.getInstance();
    // Maujooda branch ke sync prefs sambhal kar, nayi branch ke wapas.
    for (final k in _scopedKeys) {
      final v = p.get(k);
      final scoped = 'branch_${_active}_$k';
      if (v == null) {
        await p.remove(scoped);
      } else if (v is String) {
        await p.setString(scoped, v);
      } else if (v is int) {
        await p.setInt(scoped, v);
      } else if (v is bool) {
        await p.setBool(scoped, v);
      }
      final saved = p.get('branch_${id}_$k');
      if (saved == null) {
        await p.remove(k);
      } else if (saved is String) {
        await p.setString(k, saved);
      } else if (saved is int) {
        await p.setInt(k, saved);
      } else if (saved is bool) {
        await p.setBool(k, saved);
      }
    }
    await Session.clear();
    await GymDb.instance.close();
    _active = id;
    await p.setString(_kActive, id);
    GymDb.activeFile = active.file;
    await GymDb.instance.database;
    await GymSettings.load();
  }
}
