import 'package:sesli_defter/models/ledger_entry.dart';

class PersonBalance {
  const PersonBalance({
    required this.personKey,
    required this.displayName,
    required this.remainingReceivable,
    required this.remainingPayable,
    required this.totalReceivableRecorded,
    required this.totalPayableRecorded,
    required this.totalCollected,
    required this.totalPaid,
    required this.entries,
  });

  final String personKey;
  final String displayName;
  final double remainingReceivable;
  final double remainingPayable;
  final double totalReceivableRecorded;
  final double totalPayableRecorded;
  final double totalCollected;
  final double totalPaid;
  final List<LedgerEntry> entries;

  bool get hasOpenBalance => remainingReceivable > 0 || remainingPayable > 0;
}
