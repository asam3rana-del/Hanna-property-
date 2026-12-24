import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:hanna_property/db/gym_db.dart';
import 'package:hanna_property/db/user_repository.dart';
import 'package:hanna_property/services/session.dart';

/// Har test ki apni khali DB, owner login ke saath.
Future<void> freshDb({String role = 'admin'}) async {
  SharedPreferences.setMockInitialValues({});
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  await GymDb.instance.close();
  final dir = await Directory.systemTemp.createTemp('hanna_property_test');
  await databaseFactory.setDatabasesPath(dir.path);
  Session.username = 'owner';
  Session.displayName = 'Asam';
  Session.role = role;
  await GymDb.instance.database;
  await GymSettings.load();
}
