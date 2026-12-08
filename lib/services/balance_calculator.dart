import 'dart:math' as math;

import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/models/person_balance.dart';

class MonthlyStats {
  const MonthlyStats({
    required this.monthKey,
    required this.totalIncome,
    required this.totalExpense,
    required this.netCash,
    required this.monthlyReceivablesAdded,
    required this.openReceivablesTotal,
    required this.openPayablesTotal,
    required this.entryCount,
  });

  final String monthKey;
  final double totalIncome;
  final double totalExpense;
  final double netCash;
  final double monthlyReceivablesAdded;
  final double openReceivablesTotal;
  final double openPayablesTotal;
  final int entryCount;
}

class BalanceCalculator {
  static String monthKeyFor(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$year-$month';
  }

  static List<LedgerEntry> activeEntries(List<LedgerEntry> allEntries) {
    final active = allEntries.where((e) => !e.isDeleted).toList()
      ..sort((a, b) => b.entryDate.compareTo(a.entryDate));
    return active;
  }

  static List<LedgerEntry> entriesForMonth(
    List<LedgerEntry> allEntries,
    String monthKey,
  ) {
    return activeEntries(allEntries)
        .where((e) => monthKeyFor(e.entryDate) == monthKey)
        .toList();
  }

  static List<PersonBalance> calculatePersonBalances(
    List<LedgerEntry> allEntries,
  ) {
    final active = activeEntries(allEntries);
    final grouped = <String, List<LedgerEntry>>{};

    for (final entry in active) {
      final rawName = entry.personName?.trim();
      if (rawName == null || rawName.isEmpty) continue;
      final key = (entry.personKey != null && entry.personKey!.isNotEmpty)
          ? entry.personKey!
          : normalizeTurkishKey(rawName);
      if (key.isEmpty) continue;
      grouped.putIfAbsent(key, () => []).add(entry);
    }

    final balances = <PersonBalance>[];
    for (final mapEntry in grouped.entries) {
      final key = mapEntry.key;
      final personEntries = mapEntry.value
        ..sort((a, b) => b.entryDate.compareTo(a.entryDate));

      double totalReceivable = 0;
      double totalPayable = 0;
      double totalCollected = 0;
      double totalPaid = 0;

      for (final e in personEntries) {
        switch (e.type) {
          case EntryType.receivable:
            totalReceivable += e.amount;
          case EntryType.payable:
            totalPayable += e.amount;
          case EntryType.income:
            totalCollected += e.amount;
          case EntryType.expense:
            totalPaid += e.amount;
        }
      }

      final remainingReceivable =
          math.max(0.0, totalReceivable - totalCollected);
      final remainingPayable = math.max(0.0, totalPayable - totalPaid);

      // Prefer a properly cased display name (most recent entry capitalized cleanly)
      final rawDisplay = personEntries.first.personName!.trim();
      final displayName = capitalizeTurkishWords(rawDisplay);

      balances.add(
        PersonBalance(
          personKey: key,
          displayName: displayName,
          remainingReceivable: remainingReceivable,
          remainingPayable: remainingPayable,
          totalReceivableRecorded: totalReceivable,
          totalPayableRecorded: totalPayable,
          totalCollected: totalCollected,
          totalPaid: totalPaid,
          entries: personEntries,
        ),
      );
    }

    balances.sort((a, b) {
      final aOpen = a.remainingReceivable + a.remainingPayable;
      final bOpen = b.remainingReceivable + b.remainingPayable;
      if (aOpen != bOpen) return bOpen.compareTo(aOpen);
      return b.entries.first.entryDate.compareTo(a.entries.first.entryDate);
    });

    return balances;
  }

  static MonthlyStats calculateMonthlyStats(
    List<LedgerEntry> allEntries,
    String monthKey,
  ) {
    final active = activeEntries(allEntries);
    final monthEntries = entriesForMonth(active, monthKey);

    double totalIncome = 0;
    double totalExpense = 0;
    double monthlyReceivablesAdded = 0;

    for (final e in monthEntries) {
      switch (e.type) {
        case EntryType.income:
          totalIncome += e.amount;
        case EntryType.expense:
          totalExpense += e.amount;
        case EntryType.receivable:
          monthlyReceivablesAdded += e.amount;
        case EntryType.payable:
          break;
      }
    }

    final personBalances = calculatePersonBalances(active);
    double openReceivables = 0;
    double openPayables = 0;

    for (final pb in personBalances) {
      openReceivables += pb.remainingReceivable;
      openPayables += pb.remainingPayable;
    }

    // Include unnamed receivables/payables so nothing is silently lost
    for (final e in active) {
      final hasPerson = e.personName != null && e.personName!.trim().isNotEmpty;
      if (!hasPerson) {
        if (e.type == EntryType.receivable) {
          openReceivables += e.amount;
        } else if (e.type == EntryType.payable) {
          openPayables += e.amount;
        }
      }
    }

    return MonthlyStats(
      monthKey: monthKey,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      netCash: totalIncome - totalExpense,
      monthlyReceivablesAdded: monthlyReceivablesAdded,
      openReceivablesTotal: openReceivables,
      openPayablesTotal: openPayables,
      entryCount: monthEntries.length,
    );
  }
}
