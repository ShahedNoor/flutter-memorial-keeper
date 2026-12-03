import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;

class LocalDatabaseService {
  LocalDatabaseService._();
  static final LocalDatabaseService instance = LocalDatabaseService._();

  static const String _dbName = 'memorialkeeper.db';
  static const int _dbVersion = 5;
  static const String tableMemorials = 'memorials';
  static const String tableDeletedMemorials = 'deleted_memorials';

  Database? _database;

  /// A service over a fresh database at [path] (e.g. `inMemoryDatabasePath`)
  /// opened with [factory], for tests.
  @visibleForTesting
  static Future<LocalDatabaseService> openForTesting(
    DatabaseFactory factory,
    String path,
  ) async {
    final service = LocalDatabaseService._();
    service._database = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _dbVersion,
        onCreate: service._onCreate,
        onUpgrade: service._onUpgrade,
      ),
    );
    return service;
  }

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
    if (oldVersion < 5) {
      // Tombstones now belong to the account that made the deletion. Older
      // ones (userId NULL) are discarded by sync instead of being applied to
      // whichever account signs in next.
      await db.execute(
        'ALTER TABLE $tableDeletedMemorials ADD COLUMN userId TEXT',
      );
      // Memorials now belong to an account (ownerId) or to nobody yet (NULL:
      // made as a guest). Existing rows start as guest; sync adopts the ones
      // already in the signed-in account's cloud.
      await db.execute(
        'ALTER TABLE $tableMemorials ADD COLUMN ownerId TEXT',
      );
      // Guest memorials the user chose to keep off this account's backup.
      await db.execute(
        'ALTER TABLE $tableMemorials ADD COLUMN backupDeclinedBy TEXT',
      );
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

  /// Deletes unedited old sample memorials from this device. With [userId],
  /// leaves a tombstone for that account so sync deletes the cloud copy too.
  Future<int> removeLegacySampleMemorials({String? userId}) async =>
      _removeLegacySampleMemorials(await database, userId: userId);

  Future<int> _removeLegacySampleMemorials(
    Database db, {
    String? userId,
  }) async {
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
        if (userId != null) {
          await db.insert(
            tableDeletedMemorials,
            {'id': id, 'deletedAt': now, 'userId': userId},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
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
        updatedAt TEXT NOT NULL,
        ownerId TEXT,
        backupDeclinedBy TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableDeletedMemorials (
        id TEXT PRIMARY KEY,
        deletedAt TEXT NOT NULL,
        userId TEXT
      )
    ''');
  }

  // --- Ownership ---
  //
  // A memorial belongs to the account that was signed in when it was made or
  // downloaded (`ownerId`), or to nobody yet (`ownerId IS NULL`, a guest
  // memorial). The app shows the signed-in account's memorials plus guest
  // ones; sync only ever reads and writes the signed-in account's.

  /// SQL condition for the memorials visible to [userId] (null: signed out).
  static ({String where, List<Object?> args}) _visibleTo(String? userId) =>
      userId == null
          ? (where: 'ownerId IS NULL', args: const [])
          : (where: '(ownerId IS NULL OR ownerId = ?)', args: [userId]);

  /// Memorials owned by [userId] (what sync reconciles with its cloud).
  Future<List<Map<String, dynamic>>> getAccountMemorialsRaw(
    String userId,
  ) async {
    final db = await database;
    return db.query(
      tableMemorials,
      where: 'ownerId = ?',
      whereArgs: [userId],
      orderBy: 'isFavorite DESC, createdAt DESC',
    );
  }

  /// Guest memorials (made while signed out, not yet in any account).
  Future<List<Map<String, dynamic>>> getGuestMemorialsRaw() async {
    final db = await database;
    return db.query(tableMemorials, where: 'ownerId IS NULL');
  }

  /// Gives guest memorials to [userId] so sync backs them up. Only [ids]
  /// when given, otherwise all of them.
  Future<int> adoptGuestMemorials(String userId, {List<String>? ids}) async {
    final db = await database;
    if (ids != null && ids.isEmpty) return 0;
    final inIds = ids == null
        ? ''
        : ' AND id IN (${List.filled(ids.length, '?').join(',')})';
    return db.rawUpdate(
      'UPDATE $tableMemorials SET ownerId = ?, backupDeclinedBy = NULL '
      'WHERE ownerId IS NULL$inIds',
      [userId, ...?ids],
    );
  }

  /// Remembers that [userId] chose not to back up the current guest
  /// memorials, so sign-in doesn't ask about them again.
  Future<void> declineGuestBackup(String userId) async {
    final db = await database;
    await db.update(
      tableMemorials,
      {'backupDeclinedBy': userId},
      where: 'ownerId IS NULL',
    );
  }

  /// Turns [userId]'s memorials on this device back into guest memorials
  /// (after that account is deleted, so they stay visible and editable).
  Future<void> releaseAccountMemorials(String userId) async {
    final db = await database;
    await db.update(
      tableMemorials,
      {'ownerId': null, 'syncStatus': 'pending_create'},
      where: 'ownerId = ?',
      whereArgs: [userId],
    );
    await db.delete(
      tableDeletedMemorials,
      where: 'userId = ?',
      whereArgs: [userId],
    );
  }

  // --- CRUD Operations ---

  /// Inserts (or replaces) a memorial owned by [ownerId] (null: guest).
  Future<int> insertMemorial(
    Map<String, dynamic> data, {
    required String? ownerId,
  }) async {
    final db = await database;
    return await db.insert(
      tableMemorials,
      {...data, 'ownerId': ownerId},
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

  /// Deletes a memorial on this device. When signed in ([userId] set), also
  /// records a tombstone for that account so sync deletes the cloud copy.
  /// Signed out, nothing is recorded: a deletion must never reach the cloud
  /// data of an account that signs in later.
  Future<int> deleteMemorial(String id, {String? userId}) async {
    final db = await database;
    if (userId != null) {
      await db.insert(
        tableDeletedMemorials,
        {
          'id': id,
          'deletedAt': DateTime.now().toIso8601String(),
          'userId': userId,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    return await db.delete(
      tableMemorials,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Tombstones recorded by [userId] (deletions still to apply to its cloud).
  Future<List<String>> getDeletedMemorialIds(String userId) async {
    final db = await database;
    final rows = await db.query(
      tableDeletedMemorials,
      where: 'userId = ?',
      whereArgs: [userId],
    );
    return rows.map((r) => r['id'].toString()).toList();
  }

  /// Drops tombstones from before v5, which don't say which account made the
  /// deletion and so must not be applied to any account.
  Future<void> discardUnownedTombstones() async {
    final db = await database;
    await db.delete(tableDeletedMemorials, where: 'userId IS NULL');
  }

  Future<void> clearDeletedMemorial(String id) async {
    final db = await database;
    await db.delete(
      tableDeletedMemorials,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Every memorial visible to [userId] (null: signed out), e.g. for export.
  Future<List<Map<String, dynamic>>> getAllMemorialsRaw({
    required String? userId,
  }) async {
    final db = await database;
    final visible = _visibleTo(userId);
    return await db.query(
      tableMemorials,
      where: visible.where,
      whereArgs: visible.args,
      orderBy: 'isFavorite DESC, createdAt DESC',
    );
  }

  /// Writes a memorial downloaded from [ownerId]'s cloud.
  Future<void> upsertMemorial(
    Map<String, dynamic> data, {
    required String ownerId,
  }) async {
    final db = await database;
    await db.insert(
      tableMemorials,
      {...data, 'ownerId': ownerId},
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

  /// Memorials visible to [userId] (null: signed out), optionally filtered.
  Future<List<Map<String, dynamic>>> getMemorials({
    required String? userId,
    String? category,
    String? searchQuery,
  }) async {
    final db = await database;
    String? whereClause;
    List<dynamic>? whereArgs;

    final visible = _visibleTo(userId);
    final conditions = <String>[visible.where];
    final args = <dynamic>[...visible.args];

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
