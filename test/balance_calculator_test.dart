import 'package:flutter_test/flutter_test.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/services/balance_calculator.dart';

LedgerEntry _entry({
  required String id,
  required EntryType type,
  required double amount,
  String? person,
  DateTime? date,
  bool isDeleted = false,
}) {
  final ts = date ?? DateTime(2026, 12, 8, 10, 0);
  return LedgerEntry(
    id: id,
    type: type,
    amount: amount,
    personName: person,
    personKey: person != null ? normalizeTurkishKey(person) : null,
    note: 'Not $id',
    entryDate: ts,
    createdAt: ts,
    updatedAt: ts,
    isDeleted: isDeleted,
  );
}

void main() {
  test('reduces person receivable when partial income is collected', () {
    final entries = [
      _entry(
        id: '1',
        type: EntryType.receivable,
        amount: 6000,
        person: 'Mehmet',
      ),
      _entry(
        id: '2',
        type: EntryType.income,
        amount: 2000,
        person: 'Mehmet',
      ),
    ];

    final people = BalanceCalculator.calculatePersonBalances(entries);
    expect(people, hasLength(1));
    expect(people.first.displayName, 'Mehmet');
    expect(people.first.remainingReceivable, 4000);
    expect(people.first.totalCollected, 2000);
    expect(people.first.remainingPayable, 0);
  });

  test('never produces negative receivable on overpayment', () {
    final entries = [
      _entry(
        id: '1',
        type: EntryType.receivable,
        amount: 4000,
        person: 'Mehmet',
      ),
      _entry(
        id: '2',
        type: EntryType.income,
        amount: 5000,
        person: 'Mehmet',
      ),
    ];

    final people = BalanceCalculator.calculatePersonBalances(entries);
    expect(people.first.remainingReceivable, 0);
    expect(people.first.totalCollected, 5000);
  });

  test('reduces payable when expense payment is made to person', () {
    final entries = [
      _entry(
        id: '1',
        type: EntryType.payable,
        amount: 1500,
        person: 'Nalbur Hasan',
      ),
      _entry(
        id: '2',
        type: EntryType.expense,
        amount: 500,
        person: 'Nalbur Hasan',
      ),
    ];

    final people = BalanceCalculator.calculatePersonBalances(entries);
    expect(people.first.remainingPayable, 1000);
    expect(people.first.totalPaid, 500);
  });

  test('merges Turkish casing variants like İSMAİL and ismail under one person',
      () {
    final entries = [
      _entry(
        id: '1',
        type: EntryType.receivable,
        amount: 2000,
        person: 'İSMAİL',
      ),
      _entry(
        id: '2',
        type: EntryType.income,
        amount: 500,
        person: 'ismail',
      ),
    ];

    final people = BalanceCalculator.calculatePersonBalances(entries);
    expect(people, hasLength(1));
    expect(people.first.personKey, 'ismail');
    expect(people.first.remainingReceivable, 1500);
  });

  test('excludes soft-deleted entries from monthly stats and person balances',
      () {
    final entries = [
      _entry(
        id: '1',
        type: EntryType.receivable,
        amount: 6000,
        person: 'Mehmet',
      ),
      _entry(
        id: '2',
        type: EntryType.receivable,
        amount: 9999,
        person: 'Mehmet',
        isDeleted: true,
      ),
      _entry(
        id: '3',
        type: EntryType.expense,
        amount: 500,
        isDeleted: true,
      ),
    ];

    final stats = BalanceCalculator.calculateMonthlyStats(entries, '2026-12');
    expect(stats.totalExpense, 0);
    expect(stats.openReceivablesTotal, 6000);

    final people = BalanceCalculator.calculatePersonBalances(entries);
    expect(people.first.remainingReceivable, 6000);
  });

  test('computes monthly income/expense for target month and all-time open receivables',
      () {
    final entries = [
      // Previous month open receivable
      _entry(
        id: '1',
        type: EntryType.receivable,
        amount: 3000,
        person: 'Ali',
        date: DateTime(2026, 11, 20),
      ),
      // Previous month income (should NOT count in Dec income)
      _entry(
        id: '2',
        type: EntryType.income,
        amount: 1000,
        date: DateTime(2026, 11, 25),
      ),
      // Current month entries
      _entry(
        id: '3',
        type: EntryType.income,
        amount: 4500,
        person: 'Mehmet',
        date: DateTime(2026, 12, 2),
      ),
      _entry(
        id: '4',
        type: EntryType.expense,
        amount: 1200,
        date: DateTime(2026, 12, 3),
      ),
      _entry(
        id: '5',
        type: EntryType.receivable,
        amount: 6000,
        person: 'Mehmet',
        date: DateTime(2026, 12, 8),
      ),
      // Unnamed receivable
      _entry(
        id: '6',
        type: EntryType.receivable,
        amount: 700,
        date: DateTime(2026, 12, 8),
      ),
    ];

    final stats = BalanceCalculator.calculateMonthlyStats(entries, '2026-12');
    expect(stats.totalIncome, 4500);
    expect(stats.totalExpense, 1200);
    expect(stats.netCash, 3300);
    expect(stats.monthlyReceivablesAdded, 6700);
    // Ali (3000) + Mehmet (6000 - 4500 = 1500) + Unnamed (700) = 5200
    expect(stats.openReceivablesTotal, 5200);
  });
}
