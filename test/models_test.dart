import 'package:flutter_test/flutter_test.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/models/monthly_summary.dart';

void main() {
  test('normalizeTurkishKey handles Turkish I/i/İ/ı and whitespace', () {
    expect(normalizeTurkishKey('  İSMAİL  '), 'ismail');
    expect(normalizeTurkishKey('Işık Usta'), 'isik usta');
    expect(normalizeTurkishKey('Mehmet'), 'mehmet');
    expect(normalizeTurkishKey('ŞÜKRÜ ÖZTÜRK'), 'sukru ozturk');
  });

  test('formatTurkishCurrency formats whole and fractional TL amounts', () {
    expect(formatTurkishCurrency(6000), '6.000 ₺');
    expect(formatTurkishCurrency(450.5), '450,50 ₺');
    expect(formatTurkishCurrency(0), '0 ₺');
  });

  test('LedgerEntry round-trips local SQLite map and remote Supabase JSON', () {
    final now = DateTime.utc(2026, 12, 8, 10, 30);
    final entry = LedgerEntry(
      id: '11111111-1111-4111-8111-111111111111',
      ownerId: 'device-baba',
      type: EntryType.receivable,
      amount: 6000,
      personName: 'Mehmet',
      personKey: 'mehmet',
      note: 'Bugün çalıştım',
      rawTranscript: "Mehmet'e bugün çalıştım 6 bin TL alacak var",
      entryDate: now,
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: SyncStatus.pending,
    );

    final fromLocal = LedgerEntry.fromLocalMap(entry.toLocalMap());
    expect(fromLocal.id, entry.id);
    expect(fromLocal.ownerId, 'device-baba');
    expect(fromLocal.type, EntryType.receivable);
    expect(fromLocal.amount, 6000);
    expect(fromLocal.syncStatus, SyncStatus.pending);
    expect(fromLocal.isDeleted, isFalse);

    final fromRemote = LedgerEntry.fromRemoteJson(entry.toRemoteJson());
    expect(fromRemote.ownerId, 'device-baba');
    expect(fromRemote.personName, 'Mehmet');
    expect(fromRemote.personKey, 'mehmet');
    expect(fromRemote.syncStatus, SyncStatus.synced);
  });

  test('LedgerEntry.copyWith recomputes personKey when personName changes', () {
    final now = DateTime.utc(2026, 12, 8, 10, 30);
    final original = LedgerEntry(
      id: '11111111-1111-4111-8111-111111111111',
      type: EntryType.receivable,
      amount: 6000,
      personName: 'Mehmet',
      personKey: 'mehmet',
      note: 'İş',
      entryDate: now,
      createdAt: now,
      updatedAt: now,
    );

    final renamed = original.copyWith(personName: 'İsmail');
    expect(renamed.personName, 'İsmail');
    expect(renamed.personKey, 'ismail');
  });

  test('MonthlySummary serializes cleanly', () {
    final summary = MonthlySummary(
      monthKey: '2026-12',
      summaryText: 'Bu ay güzel geçti.',
      modelUsed: 'gemma-4-31b',
      generatedAt: DateTime.utc(2026, 12, 8, 12, 0),
    );
    final decoded = MonthlySummary.fromMap(summary.toMap());
    expect(decoded.monthKey, '2026-12');
    expect(decoded.modelUsed, 'gemma-4-31b');
    expect(decoded.summaryText, 'Bu ay güzel geçti.');
  });
}
