import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sesli_defter/config/app_config.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/services/local_db_service.dart';
import 'package:sesli_defter/services/supabase_sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  const config = AppConfig(
    supabaseUrl: 'https://example.supabase.co',
    supabasePublishableKey: 'sb_publishable_test_key',
    evrenApiBaseUrl: 'https://evren-llmapi.ssyz.org.tr/v1',
    evrenApiKey: '',
    evrenModel: 'gemma-4-31b',
  );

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

  test('pushes pending local entries and pulls newer remote entries', () async {
    final ownerId = await db.getOrCreateOwnerId();
    final now = DateTime.utc(2026, 12, 8, 10, 0);
    final localEntry = LedgerEntry(
      id: '11111111-1111-4111-8111-111111111111',
      ownerId: ownerId,
      type: EntryType.receivable,
      amount: 6000,
      personName: 'Mehmet',
      personKey: 'mehmet',
      note: 'Çalıştım',
      entryDate: now,
      createdAt: now,
      updatedAt: now,
      syncStatus: SyncStatus.pending,
    );
    await db.upsertEntry(localEntry);

    var postedCount = 0;
    final mockClient = MockClient((request) async {
      if (request.method == 'POST' &&
          request.url.path.endsWith('/rest/v1/ledger_entries')) {
        postedCount++;
        return http.Response('[]', 201);
      }
      if (request.method == 'GET' &&
          request.url.path.endsWith('/rest/v1/ledger_entries')) {
        return http.Response(
          jsonEncode([
            {
              'id': '22222222-2222-4222-8222-222222222222',
              'owner_id': ownerId,
              'type': 'income',
              'amount': 2000,
              'person_name': 'Mehmet',
              'person_key': 'mehmet',
              'note': 'Tahsilat',
              'raw_transcript': null,
              'entry_date': '2026-12-08T11:00:00Z',
              'created_at': '2026-12-08T11:00:00Z',
              'updated_at': '2026-12-08T11:00:00Z',
              'is_deleted': false,
            }
          ]),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('[]', 200);
    });

    final sync = SupabaseSyncService(
      config: config,
      localDb: db,
      httpClient: mockClient,
    );

    final result = await sync.syncNow();
    expect(result.succeeded, isTrue);
    expect(postedCount, 1);
    expect(result.pushedCount, 1);
    expect(result.pulledCount, 1);
    expect(await db.getPendingEntries(), isEmpty);

    final all = await db.getAllEntries();
    expect(all, hasLength(2));
  });

  test('keeps pending entries safely when remote returns 500', () async {
    final now = DateTime.utc(2026, 12, 8, 10, 0);
    await db.upsertEntry(
      LedgerEntry(
        id: '33333333-3333-4333-8333-333333333333',
        type: EntryType.expense,
        amount: 450,
        note: 'Boya aldım',
        entryDate: now,
        createdAt: now,
        updatedAt: now,
        syncStatus: SyncStatus.pending,
      ),
    );

    final mockClient = MockClient(
      (_) async => http.Response('{"error":"server down"}', 500),
    );

    final sync = SupabaseSyncService(
      config: config,
      localDb: db,
      httpClient: mockClient,
    );

    final result = await sync.syncNow();
    expect(result.succeeded, isFalse);
    expect(await db.getPendingEntries(), hasLength(1));
  });

  test('does not mark an entry synced if edited locally while push is in flight',
      () async {
    final t1 = DateTime.utc(2026, 12, 8, 10, 0);
    final t2 = DateTime.utc(2026, 12, 8, 10, 5);
    final entry = LedgerEntry(
      id: '44444444-4444-4444-8444-444444444444',
      type: EntryType.receivable,
      amount: 6000,
      personName: 'Mehmet',
      personKey: 'mehmet',
      note: 'İlk',
      entryDate: t1,
      createdAt: t1,
      updatedAt: t1,
      syncStatus: SyncStatus.pending,
    );
    await db.upsertEntry(entry);

    final mockClient = MockClient((request) async {
      if (request.method == 'POST') {
        // Simulate local edit arriving while POST is in flight
        await db.upsertEntry(
          entry.copyWith(amount: 7000, updatedAt: t2, syncStatus: SyncStatus.pending),
        );
        return http.Response('[]', 201);
      }
      return http.Response('[]', 200);
    });

    final sync = SupabaseSyncService(
      config: config,
      localDb: db,
      httpClient: mockClient,
    );

    await sync.syncNow();
    final stillPending = await db.getPendingEntries();
    expect(stillPending, hasLength(1));
    expect(stillPending.first.amount, 7000);
  });

  test('isolates push and pull requests strictly to this device owner_id',
      () async {
    final ownerId = await db.getOrCreateOwnerId();
    final now = DateTime.utc(2026, 12, 8, 10, 0);
    await db.upsertEntry(
      LedgerEntry(
        id: '55555555-5555-4555-8555-555555555555',
        ownerId: ownerId,
        type: EntryType.income,
        amount: 1000,
        note: 'Kendi kaydım',
        entryDate: now,
        createdAt: now,
        updatedAt: now,
        syncStatus: SyncStatus.pending,
      ),
    );

    String? pulledQuery;
    List<dynamic>? pushedBody;

    final mockClient = MockClient((request) async {
      if (request.method == 'POST') {
        pushedBody = jsonDecode(request.body) as List<dynamic>;
        return http.Response('[]', 201);
      }
      if (request.method == 'GET') {
        pulledQuery = request.url.query;
        // Simulate server returning only rows matching owner_id=eq.<ownerId>,
        // plus verify client ignores any stray row belonging to another owner.
        return http.Response(
          jsonEncode([
            {
              'id': '66666666-6666-4666-8666-666666666666',
              'owner_id': 'another-device-id',
              'type': 'expense',
              'amount': 9999,
              'person_name': 'Başkası',
              'person_key': 'baskasi',
              'note': 'Elemanın kaydı',
              'raw_transcript': null,
              'entry_date': '2026-12-08T12:00:00Z',
              'created_at': '2026-12-08T12:00:00Z',
              'updated_at': '2026-12-08T12:00:00Z',
              'is_deleted': false,
            }
          ]),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('[]', 200);
    });

    final sync = SupabaseSyncService(
      config: config,
      localDb: db,
      httpClient: mockClient,
    );

    final res = await sync.syncNow();
    expect(res.succeeded, isTrue);
    expect(pushedBody, isNotNull);
    expect((pushedBody!.first as Map<String, dynamic>)['owner_id'], ownerId);
    expect(pulledQuery, contains('owner_id=eq.$ownerId'));

    // Stray row from another owner must NOT be merged into this device's DB
    final localEntries = await db.getAllEntries();
    expect(localEntries, hasLength(1));
    expect(localEntries.first.id, '55555555-5555-4555-8555-555555555555');
  });
}
