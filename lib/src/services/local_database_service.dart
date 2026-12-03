import 'dart:io' show Platform;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;

class LocalDatabaseService {
  LocalDatabaseService._();
  static final LocalDatabaseService instance = LocalDatabaseService._();

  static const String _dbName = 'memorialkeeper.db';
  static const int _dbVersion = 4;
  static const String tableMemorials = 'memorials';
  static const String tableDeletedMemorials = 'deleted_memorials';

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    // sqflite has no desktop implementation; use the FFI-backed factory there.
    // Desktop also stores the DB in app-support (AppData) rather than the
    // user's visible Documents folder.
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    if (isDesktop) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final baseDir = isDesktop
        ? await getApplicationSupportDirectory()
        : await getApplicationDocumentsDirectory();
    final dbPath = p.join(baseDir.path, _dbName);

    return await openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        'ALTER TABLE $tableMemorials ADD COLUMN mapStyle TEXT NOT NULL DEFAULT \'streets\'',
      );
    }
    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS $tableDeletedMemorials (
          id TEXT PRIMARY KEY,
          deletedAt TEXT NOT NULL
        )
      ''');
    }
    if (oldVersion < 4) {
      await _removeLegacySampleMemorials(db);
    }
  }

  /// Builds before v4 filled a new database with these fictional sample
  /// memorials (name -> note). They may still sit on old installs and in
  /// cloud backups.
  static const Map<String, String> _legacySamples = {
    'Haji Abdul Gafur':
        'A deeply pious elder who built the village madrasa. May Allah grant him Jannatul Firdaus.',
    'Begum Rokeya Khatun':
        'Gentle soul who always recited the Quran at dawn. Remember her in your daily prayers.',
    'Muhammad Shamsul Huda':
        'Loving father and guide. Always emphasized honesty, compassion, and prayer.',
    'Fatema Zohra Begum':
        'A mother whose warmth was a sanctuary for our family. O Allah, make her grave a garden of paradise.',
    'Prof. Dr. Jamaluddin Ahmed':
        'Inspiring academic and humanitarian. Left an indelible mark on generations of students.',
    'Shafiqur Rahman':
        'True friend who stood by through thick and thin. May Allah reunite us in Jannah.',
    'Maulana Abdul Hai':
        'Led prayers for over 40 years. Known for his soft-spoken wisdom and generosity.',
  };

  /// True for an old sample memorial the user never edited (same name and
  /// note, and `createdAt == updatedAt`).
  static bool isLegacySample({
    required String fullName,
    required String? notesOrDua,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) {
    final note = _legacySamples[fullName];
    return note != null && note == notesOrDua && createdAt == updatedAt;
  }

  /// Deletes unedited old sample memorials from this device, leaving a
  /// tombstone for each so the next sync also deletes the cloud copy.
  Future<int> removeLegacySampleMemorials() async =>
      _removeLegacySampleMemorials(await database);

  Future<int> _removeLegacySampleMemorials(Database db) async {
    final now = DateTime.now().toIso8601String();
    var removed = 0;
    for (final MapEntry(key: name, value: note) in _legacySamples.entries) {
      final rows = await db.query(
        tableMemorials,
        columns: ['id'],
        where: 'fullName = ? AND notesOrDua = ? AND createdAt = updatedAt',
        whereArgs: [name, note],
      );
      for (final row in rows) {
        final id = row['id'] as String;
        await db.insert(
          tableDeletedMemorials,
          {'id': id, 'deletedAt': now},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await db.delete(tableMemorials, where: 'id = ?', whereArgs: [id]);
        removed++;
      }
    }
    return removed;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tableMemorials (
        id TEXT PRIMARY KEY,
        fullName TEXT NOT NULL,
        arabicName TEXT,
        gender TEXT NOT NULL DEFAULT 'male',
        category TEXT NOT NULL,
        relationship TEXT NOT NULL,
        customRelation TEXT,
        dateOfBirth TEXT,
        birthYear INTEGER,
        dateOfDeath TEXT,
        passingYear INTEGER,
        age INTEGER,
        cemeteryName TEXT,
        cemeteryArea TEXT,
        gravePlot TEXT,
        latitude REAL,
        longitude REAL,
        mapStyle TEXT NOT NULL DEFAULT 'streets',
        profilePhotoPath TEXT,
        gravePhotoPath TEXT,
        memoryPhotoPaths TEXT,
        notesOrDua TEXT,
        isFavorite INTEGER NOT NULL DEFAULT 0,
        syncStatus TEXT NOT NULL DEFAULT 'synced',
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableDeletedMemorials (
        id TEXT PRIMARY KEY,
        deletedAt TEXT NOT NULL
      )
    ''');
  }

  // --- CRUD Operations ---

  Future<int> insertMemorial(Map<String, dynamic> data) async {
    final db = await database;
    return await db.insert(
      tableMemorials,
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> updateMemorial(String id, Map<String, dynamic> data) async {
    final db = await database;
    return await db.update(
      tableMemorials,
      data,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteMemorial(String id) async {
    final db = await database;
    // Record tombstone before deleting from memorials table
    await db.insert(
      tableDeletedMemorials,
      {
        'id': id,
        'deletedAt': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return await db.delete(
      tableMemorials,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<String>> getDeletedMemorialIds() async {
    final db = await database;
    final rows = await db.query(tableDeletedMemorials);
    return rows.map((r) => r['id'].toString()).toList();
  }

  Future<void> clearDeletedMemorial(String id) async {
    final db = await database;
    await db.delete(
      tableDeletedMemorials,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, dynamic>>> getAllMemorialsRaw() async {
    final db = await database;
    return await db.query(
      tableMemorials,
      orderBy: 'isFavorite DESC, createdAt DESC',
    );
  }

  Future<void> upsertMemorial(Map<String, dynamic> data) async {
    final db = await database;
    await db.insert(
      tableMemorials,
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> markMemorialSynced(String id) async {
    final db = await database;
    await db.update(
      tableMemorials,
      {'syncStatus': 'synced'},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, dynamic>>> getMemorials({
    String? category,
    String? searchQuery,
  }) async {
    final db = await database;
    String? whereClause;
    List<dynamic>? whereArgs;

    final conditions = <String>[];
    final args = <dynamic>[];

    if (category != null && category.isNotEmpty && category != 'all') {
      conditions.add('category = ?');
      args.add(category);
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final query = '%${searchQuery.trim()}%';
      conditions.add(
        '(fullName LIKE ? OR customRelation LIKE ? OR cemeteryName LIKE ? OR relationship LIKE ?)',
      );
      args.addAll([query, query, query, query]);
    }

    if (conditions.isNotEmpty) {
      whereClause = conditions.join(' AND ');
      whereArgs = args;
    }

    return await db.query(
      tableMemorials,
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'isFavorite DESC, createdAt DESC',
    );
  }

  Future<Map<String, dynamic>?> getMemorialById(String id) async {
    final db = await database;
    final results = await db.query(
      tableMemorials,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  Future<int> toggleFavorite(String id) async {
    final db = await database;
    final current = await getMemorialById(id);
    if (current == null) return 0;

    final currentFav = (current['isFavorite'] as int?) ?? 0;
    final newFav = currentFav == 1 ? 0 : 1;

    return await db.update(
      tableMemorials,
      {
        'isFavorite': newFav,
        'syncStatus': 'pending_update',
        'updatedAt': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
