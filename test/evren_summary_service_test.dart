import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sesli_defter/config/app_config.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/services/evren_summary_service.dart';

void main() {
  const config = AppConfig(
    supabaseUrl: '',
    supabasePublishableKey: '',
    evrenApiBaseUrl: 'https://evren-llmapi.ssyz.org.tr/v1',
    evrenApiKey: 'test_evren_key',
    evrenModel: 'gemma-4-31b',
  );

  final sampleEntries = [
    LedgerEntry(
      id: '1',
      type: EntryType.receivable,
      amount: 6000,
      personName: 'Mehmet',
      personKey: 'mehmet',
      note: 'Bugün çalıştım',
      entryDate: DateTime(2026, 12, 8),
      createdAt: DateTime(2026, 12, 8),
      updatedAt: DateTime(2026, 12, 8),
    ),
    LedgerEntry(
      id: '2',
      type: EntryType.income,
      amount: 2000,
      personName: 'Mehmet',
      personKey: 'mehmet',
      note: 'Tahsilat',
      entryDate: DateTime(2026, 12, 8),
      createdAt: DateTime(2026, 12, 8),
      updatedAt: DateTime(2026, 12, 8),
    ),
    LedgerEntry(
      id: '3',
      type: EntryType.expense,
      amount: 450,
      personName: 'Nalbur',
      personKey: 'nalbur',
      note: 'Boya aldım',
      entryDate: DateTime(2026, 12, 8),
      createdAt: DateTime(2026, 12, 8),
      updatedAt: DateTime(2026, 12, 8),
    ),
  ];

  test('generates monthly Turkish summary via primary Evren model', () async {
    final mockClient = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['model'], 'gemma-4-31b');
      expect(request.headers['Authorization'], 'Bearer test_evren_key');
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content':
                    'Bu ay 2.000 TL tahsilat yaptın, 450 TL harcadın. Mehmet’te 4.000 TL alacağın bekliyor.'
              }
            }
          ]
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final service = EvrenSummaryService(config: config, httpClient: mockClient);
    final summary = await service.generateMonthlySummary(
      monthKey: '2026-12',
      allEntries: sampleEntries,
    );

    expect(summary.modelUsed, 'gemma-4-31b');
    expect(summary.summaryText, contains('2.000 TL'));
  });

  test('falls back to auto model if primary model fails', () async {
    final modelsTried = <String>[];
    final mockClient = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final model = body['model'] as String;
      modelsTried.add(model);
      if (model == 'gemma-4-31b') {
        return http.Response('{"error":"overloaded"}', 503);
      }
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': 'Yedek modelden aylık özet hazırlandı.'}
            }
          ]
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final service = EvrenSummaryService(config: config, httpClient: mockClient);
    final summary = await service.generateMonthlySummary(
      monthKey: '2026-12',
      allEntries: sampleEntries,
    );

    expect(modelsTried, ['gemma-4-31b', 'auto']);
    expect(summary.modelUsed, 'auto');
    expect(summary.summaryText, contains('Yedek modelden'));
  });

  test('falls back to local deterministic summary when offline or 500',
      () async {
    final mockClient = MockClient(
      (_) async => http.Response('{"error":"down"}', 500),
    );

    final service = EvrenSummaryService(config: config, httpClient: mockClient);
    final summary = await service.generateMonthlySummary(
      monthKey: '2026-12',
      allEntries: sampleEntries,
    );

    expect(summary.modelUsed, 'local');
    expect(summary.summaryText, contains('2.000 ₺'));
    expect(summary.summaryText, contains('450 ₺'));
    expect(summary.summaryText, contains('Mehmet'));
  });
}
