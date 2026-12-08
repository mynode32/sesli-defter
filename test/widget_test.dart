import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sesli_defter/config/app_config.dart';
import 'package:sesli_defter/main.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/models/monthly_summary.dart';
import 'package:sesli_defter/services/evren_summary_service.dart';
import 'package:sesli_defter/services/local_db_service.dart';
import 'package:sesli_defter/services/supabase_sync_service.dart';
import 'package:sesli_defter/services/voice_service.dart';
import 'package:sesli_defter/state/ledger_controller.dart';

class InMemoryLocalDbService extends LocalDbService {
  final Map<String, LedgerEntry> _entries = {};
  final Map<String, MonthlySummary> _summaries = {};

  @override
  Future<void> init() async {}

  @override
  Future<String> getOrCreateOwnerId() async => 'test-device-owner';

  @override
  Future<List<LedgerEntry>> getAllEntries({bool includeDeleted = false}) async {
    final list = _entries.values
        .where((e) => includeDeleted || !e.isDeleted)
        .toList()
      ..sort((a, b) => b.entryDate.compareTo(a.entryDate));
    return list;
  }

  @override
  Future<LedgerEntry?> getEntryById(String id) async => _entries[id];

  @override
  Future<void> upsertEntry(LedgerEntry entry) async {
    _entries[entry.id] = entry;
  }

  @override
  Future<void> softDeleteEntry(String id) async {
    final existing = _entries[id];
    if (existing != null) {
      _entries[id] = existing.copyWith(
        isDeleted: true,
        updatedAt: DateTime.now(),
        syncStatus: SyncStatus.pending,
      );
    }
  }

  @override
  Future<List<LedgerEntry>> getPendingEntries() async {
    return _entries.values
        .where((e) => e.syncStatus == SyncStatus.pending)
        .toList();
  }

  @override
  Future<void> markSynced(String id) async {
    final existing = _entries[id];
    if (existing != null) {
      _entries[id] = existing.copyWith(syncStatus: SyncStatus.synced);
    }
  }

  @override
  Future<void> markSyncedIfUnchanged(
    String id,
    DateTime expectedUpdatedAt,
  ) async {
    final existing = _entries[id];
    if (existing != null &&
        existing.updatedAt.toUtc().toIso8601String() ==
            expectedUpdatedAt.toUtc().toIso8601String()) {
      _entries[id] = existing.copyWith(syncStatus: SyncStatus.synced);
    }
  }

  @override
  Future<MonthlySummary?> getSummary(String monthKey) async =>
      _summaries[monthKey];

  @override
  Future<void> saveSummary(MonthlySummary summary) async {
    _summaries[summary.monthKey] = summary;
  }

  @override
  Future<void> deleteSummary(String monthKey) async {
    _summaries.remove(monthKey);
  }

  @override
  Future<void> close() async {}
}

class FakeVoiceEngine implements VoiceEngine {
  FakeVoiceEngine({this.transcriptToEmit = ''});

  final String transcriptToEmit;
  String? lastSpokenText;

  @override
  Future<bool> startListening({
    required void Function(String recognizedText, bool isFinal) onResult,
    required void Function(String message) onError,
    required VoidCallback onDone,
  }) async {
    Future.microtask(() {
      if (transcriptToEmit.isNotEmpty) {
        onResult(transcriptToEmit, true);
      }
      onDone();
    });
    return true;
  }

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> speak(String text, {VoidCallback? onComplete}) async {
    lastSpokenText = text;
    onComplete?.call();
  }

  @override
  Future<void> stopSpeaking() async {}
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
  });

  Future<(LedgerController, FakeVoiceEngine)> createTestHarness({
    String spoken = "Mehmet'e bugün çalıştım 6 bin TL alacak var",
  }) async {
    const config = AppConfig(
      supabaseUrl: '',
      supabasePublishableKey: '',
      evrenApiBaseUrl: 'https://evren-llmapi.ssyz.org.tr/v1',
      evrenApiKey: '',
      evrenModel: 'gemma-4-31b',
    );
    final db = InMemoryLocalDbService();
    final mockHttp = MockClient((_) async => http.Response('[]', 200));
    final controller = LedgerController(
      localDb: db,
      syncService: SupabaseSyncService(
        config: config,
        localDb: db,
        httpClient: mockHttp,
      ),
      summaryService: EvrenSummaryService(
        config: config,
        httpClient: mockHttp,
      ),
      initialMonth: DateTime(2026, 12, 8),
    );
    await controller.loadInitial();
    return (controller, FakeVoiceEngine(transcriptToEmit: spoken));
  }

  testWidgets('voice flow saves Mehmet receivable and updates People + Summary',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final (controller, voice) = await createTestHarness();

    await tester.pumpWidget(
      SesliDefterApp(controller: controller, voiceEngine: voice),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sesli Defter'), findsOneWidget);
    expect(find.byKey(const Key('voice_record_button')), findsOneWidget);

    // Tap big microphone button -> auto-emits Turkish transcript -> confirm sheet
    await tester.tap(find.byKey(const Key('voice_record_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('Kaydı Onayla'), findsOneWidget);
    expect(find.text('6000'), findsOneWidget);
    expect(find.text('Mehmet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('save_entry_button')));
    await tester.pumpAndSettle();

    // Entry appears on Ledger screen
    expect(find.text('6.000 ₺'), findsWidgets);

    // Switch to People tab -> Mehmet shows 6.000 ₺ Alacak
    await tester.tap(find.text('Kişiler'));
    await tester.pumpAndSettle();

    expect(find.text('Mehmet'), findsOneWidget);
    expect(find.text('6.000 ₺ Alacak'), findsOneWidget);

    // Switch to Monthly Summary tab -> generate and speak summary
    await tester.tap(find.text('Aylık Özet'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('generate_summary_button')));
    await tester.pumpAndSettle();

    final speakBtn = find.byKey(const Key('speak_summary_button'));
    expect(speakBtn, findsOneWidget);
    await tester.ensureVisible(speakBtn);
    await tester.pumpAndSettle();
    await tester.tap(speakBtn);
    await tester.pumpAndSettle();

    expect(voice.lastSpokenText, isNotNull);
    expect(voice.lastSpokenText, contains('Mehmet'));
  });

  testWidgets('manual entry blocks save when amount is empty', (tester) async {
    final (controller, voice) = await createTestHarness(spoken: '');

    await tester.pumpWidget(
      SesliDefterApp(controller: controller, voiceEngine: voice),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('manual_add_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('save_entry_button')));
    await tester.pumpAndSettle();

    expect(find.text('Lütfen geçerli bir tutar girin (ör. 6000).'),
        findsOneWidget);
    expect(controller.allActiveEntries, isEmpty);
  });

  testWidgets('renders cleanly without overflow at 1.5x accessibility text scale',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final (controller, voice) = await createTestHarness();
    await controller.addEntry(
      type: EntryType.receivable,
      amount: 12500,
      personName: 'Mehmet Usta',
      note: 'Fayans işçilik alacağı',
      entryDate: DateTime(2026, 12, 8),
    );

    await tester.pumpWidget(
      SesliDefterApp(controller: controller, voiceEngine: voice),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kişiler'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Aylık Özet'));
    await tester.pumpAndSettle();
  });
}
