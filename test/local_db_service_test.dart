import 'package:flutter_test/flutter_test.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/models/monthly_summary.dart';
import 'package:sesli_defter/services/local_db_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late LocalDbService db;

  setUp(() async {
    db = LocalDbService(
      databaseFactoryOverride: databaseFactoryFfi,
      inMemory: true,
    );
    await db.init();
  });

  tearDown(() async {
    await db.close();
  });

  test('inserts, reads, updates, and soft-deletes ledger entries', () async {
    final now = DateTime.utc(2026, 12, 8, 11, 0);
    final entry = LedgerEntry(
      id: 'aaaa1111-1111-4111-8111-111111111111',
      type: EntryType.receivable,
      amount: 6000,
      personName: 'Mehmet',
      personKey: 'mehmet',
      note: 'Bugün çalıştım',
      rawTranscript: "Mehmet'e bugün çalıştım 6 bin TL alacak var",
      entryDate: now,
      createdAt: now,
      updatedAt: now,
      syncStatus: SyncStatus.pending,
    );

    await db.upsertEntry(entry);

    final active = await db.getAllEntries();
    expect(active, hasLength(1));
    expect(active.first.amount, 6000);
    expect(active.first.syncStatus, SyncStatus.pending);

    final pending = await db.getPendingEntries();
    expect(pending, hasLength(1));

    await db.markSynced(entry.id);
    expect(await db.getPendingEntries(), isEmpty);

    await db.softDeleteEntry(entry.id);
    expect(await db.getAllEntries(), isEmpty);
    final withDeleted = await db.getAllEntries(includeDeleted: true);
    expect(withDeleted, hasLength(1));
    expect(withDeleted.first.isDeleted, isTrue);
    expect(withDeleted.first.syncStatus, SyncStatus.pending);
  });

  test('caches and updates monthly summaries', () async {
    final summary = MonthlySummary(
      monthKey: '2026-12',
      summaryText: 'Aralık özeti',
      modelUsed: 'gemma-4-31b',
      generatedAt: DateTime.utc(2026, 12, 8, 12, 0),
    );
    await db.saveSummary(summary);
    final loaded = await db.getSummary('2026-12');
    expect(loaded, isNotNull);
    expect(loaded!.summaryText, 'Aralık özeti');
  });

  test('generates and persists a stable device ownerId', () async {
    final first = await db.getOrCreateOwnerId();
    final second = await db.getOrCreateOwnerId();
    expect(first, isNotEmpty);
    expect(second, first);
  });
}
