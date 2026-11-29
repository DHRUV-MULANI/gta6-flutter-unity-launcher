import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Device-local persistence. Media bytes remain in Android Downloads/MediaStore;
/// this database stores metadata and app preferences only.
class AppDatabase {
  AppDatabase._();

  static final instance = AppDatabase._();
  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null) return existing;
    final root = await getDatabasesPath();
    final db = await openDatabase(
      p.join(root, 'video_downloader.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE launcher_preferences (
            key TEXT PRIMARY KEY,
            value_json TEXT NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE browser_tabs (
            id TEXT PRIMARY KEY,
            url TEXT NOT NULL,
            title TEXT NOT NULL DEFAULT '',
            is_active INTEGER NOT NULL DEFAULT 0,
            position INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE bookmarks (
            id TEXT PRIMARY KEY,
            url TEXT NOT NULL,
            title TEXT NOT NULL DEFAULT '',
            folder TEXT,
            created_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE download_metadata (
            download_id INTEGER PRIMARY KEY,
            source_url TEXT NOT NULL,
            title TEXT NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
      },
    );
    _database = db;
    return db;
  }

  Future<List<String>?> getStringList(String key) async {
    final db = await database;
    final rows = await db.query(
      'launcher_preferences',
      columns: const ['value_json'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final value = jsonDecode(rows.single['value_json']! as String);
    if (value is! List) return null;
    return value.whereType<String>().toList(growable: true);
  }

  Future<void> setStringList(String key, List<String> value) async {
    final db = await database;
    await db.insert('launcher_preferences', {
      'key': key,
      'value_json': jsonEncode(value),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
