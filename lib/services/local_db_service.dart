import 'package:path/path.dart' as p;
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/models/monthly_summary.dart';
import 'package:sqflite/sqflite.dart';

class LocalDbService {
  LocalDbService({
    DatabaseFactory? databaseFactoryOverride,
    this.inMemory = false,
  }) : _factoryOverride = databaseFactoryOverride;

  final DatabaseFactory? _factoryOverride;
  final bool inMemory;
  Database? _db;

  Future<void> init() async {
    if (_db != null) return;

    final factory = _factoryOverride ?? databaseFactory;
    final String dbPath;
    if (inMemory) {
      dbPath = inMemoryDatabasePath;
    } else {
      final dir = await factory.getDatabasesPath();
      dbPath = p.join(dir, 'sesli_defter.db');
    }

    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE ledger_entries (
              id TEXT PRIMARY KEY,
              type TEXT NOT NULL,
              amount REAL NOT NULL,
              person_name TEXT,
              person_key TEXT,
              note TEXT NOT NULL DEFAULT '',
              raw_transcript TEXT,
              entry_date TEXT NOT NULL,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL,
              is_deleted INTEGER NOT NULL DEFAULT 0,
              sync_status TEXT NOT NULL DEFAULT 'pending'
            )
          ''');
          await db.execute(
            'CREATE INDEX idx_entries_date ON ledger_entries(entry_date DESC)',
          );
          await db.execute(
            'CREATE INDEX idx_entries_person ON ledger_entries(person_key)',
          );
          await db.execute('''
            CREATE TABLE monthly_summaries (
              month_key TEXT PRIMARY KEY,
              summary_text TEXT NOT NULL,
              model_used TEXT NOT NULL,
              generated_at TEXT NOT NULL
            )
          ''');
        },
      ),
    );
  }

  Database get _database {
    final db = _db;
    if (db == null) {
      throw StateError('LocalDbService.init() must be called before use.');
    }
    return db;
  }

  Future<List<LedgerEntry>> getAllEntries({bool includeDeleted = false}) async {
    final rows = await _database.query(
      'ledger_entries',
      where: includeDeleted ? null : 'is_deleted = 0',
      orderBy: 'entry_date DESC',
    );
    return rows.map(LedgerEntry.fromLocalMap).toList();
  }

  Future<LedgerEntry?> getEntryById(String id) async {
    final rows = await _database.query(
      'ledger_entries',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LedgerEntry.fromLocalMap(rows.first);
  }

  Future<void> upsertEntry(LedgerEntry entry) async {
    await _database.insert(
      'ledger_entries',
      entry.toLocalMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> softDeleteEntry(String id) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await _database.update(
      'ledger_entries',
      {
        'is_deleted': 1,
        'updated_at': nowIso,
        'sync_status': SyncStatus.pending.dbValue,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<LedgerEntry>> getPendingEntries() async {
    final rows = await _database.query(
      'ledger_entries',
      where: 'sync_status = ?',
      whereArgs: [SyncStatus.pending.dbValue],
    );
    return rows.map(LedgerEntry.fromLocalMap).toList();
  }

  Future<void> markSynced(String id) async {
    await _database.update(
      'ledger_entries',
      {'sync_status': SyncStatus.synced.dbValue},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> markSyncedIfUnchanged(
    String id,
    DateTime expectedUpdatedAt,
  ) async {
    await _database.update(
      'ledger_entries',
      {'sync_status': SyncStatus.synced.dbValue},
      where: 'id = ? AND updated_at = ?',
      whereArgs: [id, expectedUpdatedAt.toUtc().toIso8601String()],
    );
  }

  Future<MonthlySummary?> getSummary(String monthKey) async {
    final rows = await _database.query(
      'monthly_summaries',
      where: 'month_key = ?',
      whereArgs: [monthKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MonthlySummary.fromMap(rows.first);
  }

  Future<void> saveSummary(MonthlySummary summary) async {
    await _database.insert(
      'monthly_summaries',
      summary.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
