enum EntryType {
  income('income', 'Aldım'),
  expense('expense', 'Verdim'),
  receivable('receivable', 'Alacağım Var'),
  payable('payable', 'Borcum Var');

  const EntryType(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static EntryType fromDbValue(String value) {
    for (final item in EntryType.values) {
      if (item.dbValue == value) return item;
    }
    return EntryType.expense;
  }
}

enum SyncStatus {
  pending('pending'),
  synced('synced');

  const SyncStatus(this.dbValue);

  final String dbValue;

  static SyncStatus fromDbValue(String? value) {
    if (value == 'synced') return SyncStatus.synced;
    return SyncStatus.pending;
  }
}

/// Normalizes Turkish strings safely so "İSMAİL", "ismail", "Işık", and "isik"
/// map consistently without Dart's ASCII-only `.toLowerCase()` pitfalls.
String normalizeTurkishKey(String raw) {
  final trimmed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (trimmed.isEmpty) return '';

  final buffer = StringBuffer();
  for (final rune in trimmed.runes) {
    final ch = String.fromCharCode(rune);
    switch (ch) {
      case 'İ':
      case 'I':
      case 'ı':
      case 'i':
        buffer.write('i');
      case 'Ş':
      case 'ş':
        buffer.write('s');
      case 'Ğ':
      case 'ğ':
        buffer.write('g');
      case 'Ü':
      case 'ü':
        buffer.write('u');
      case 'Ö':
      case 'ö':
        buffer.write('o');
      case 'Ç':
      case 'ç':
        buffer.write('c');
      default:
        buffer.write(ch.toLowerCase());
    }
  }
  return buffer.toString();
}

String turkishLowerCase(String raw) {
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    final ch = String.fromCharCode(rune);
    if (ch == 'İ') {
      buffer.write('i');
    } else if (ch == 'I') {
      buffer.write('ı');
    } else {
      buffer.write(ch.toLowerCase());
    }
  }
  return buffer.toString();
}

String capitalizeTurkishWords(String raw) {
  final cleaned = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (cleaned.isEmpty) return '';
  return cleaned.split(' ').map((word) {
    if (word.isEmpty) return '';
    final lower = turkishLowerCase(word);
    final first = lower[0];
    final upperFirst = switch (first) {
      'i' => 'İ',
      'ı' => 'I',
      'ş' => 'Ş',
      'ğ' => 'Ğ',
      'ü' => 'Ü',
      'ö' => 'Ö',
      'ç' => 'Ç',
      _ => first.toUpperCase(),
    };
    return '$upperFirst${lower.substring(1)}';
  }).join(' ');
}

String formatTurkishCurrency(double amount) {
  final isNegative = amount < 0;
  final absVal = amount.abs();
  final rounded = (absVal * 100).round();
  final whole = rounded ~/ 100;
  final cents = rounded % 100;

  final wholeStr = whole.toString();
  final grouped = StringBuffer();
  for (var i = 0; i < wholeStr.length; i++) {
    final fromRight = wholeStr.length - i;
    grouped.write(wholeStr[i]);
    if (fromRight > 1 && fromRight % 3 == 1) {
      grouped.write('.');
    }
  }

  final sign = isNegative ? '-' : '';
  if (cents == 0) {
    return '$sign${grouped.toString()} ₺';
  }
  final centsStr = cents.toString().padLeft(2, '0');
  return '$sign${grouped.toString()},$centsStr ₺';
}

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.type,
    required this.amount,
    required this.note,
    required this.entryDate,
    required this.createdAt,
    required this.updatedAt,
    this.ownerId = 'default',
    this.personName,
    this.personKey,
    this.rawTranscript,
    this.isDeleted = false,
    this.syncStatus = SyncStatus.pending,
  });

  final String id;
  final String ownerId;
  final EntryType type;
  final double amount;
  final String? personName;
  final String? personKey;
  final String note;
  final String? rawTranscript;
  final DateTime entryDate;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;
  final SyncStatus syncStatus;

  LedgerEntry copyWith({
    String? id,
    String? ownerId,
    EntryType? type,
    double? amount,
    String? personName,
    bool clearPerson = false,
    String? personKey,
    String? note,
    String? rawTranscript,
    DateTime? entryDate,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
    SyncStatus? syncStatus,
  }) {
    final nextPersonName = clearPerson ? null : (personName ?? this.personName);
    final nextPersonKey = clearPerson
        ? null
        : (personKey ??
            (nextPersonName != null && nextPersonName.trim().isNotEmpty
                ? normalizeTurkishKey(nextPersonName)
                : null));
    return LedgerEntry(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      personName: nextPersonName,
      personKey: nextPersonKey,
      note: note ?? this.note,
      rawTranscript: rawTranscript ?? this.rawTranscript,
      entryDate: entryDate ?? this.entryDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }

  Map<String, Object?> toLocalMap() {
    return {
      'id': id,
      'owner_id': ownerId,
      'type': type.dbValue,
      'amount': amount,
      'person_name': personName,
      'person_key': personKey,
      'note': note,
      'raw_transcript': rawTranscript,
      'entry_date': entryDate.toUtc().toIso8601String(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'is_deleted': isDeleted ? 1 : 0,
      'sync_status': syncStatus.dbValue,
    };
  }

  factory LedgerEntry.fromLocalMap(Map<String, Object?> map) {
    final rawPerson = map['person_name'] as String?;
    final rawKey = map['person_key'] as String?;
    return LedgerEntry(
      id: map['id']! as String,
      ownerId: (map['owner_id'] as String?) ?? 'default',
      type: EntryType.fromDbValue(map['type']! as String),
      amount: (map['amount']! as num).toDouble(),
      personName: rawPerson,
      personKey: rawKey ??
          (rawPerson != null && rawPerson.trim().isNotEmpty
              ? normalizeTurkishKey(rawPerson)
              : null),
      note: (map['note'] as String?) ?? '',
      rawTranscript: map['raw_transcript'] as String?,
      entryDate: DateTime.parse(map['entry_date']! as String).toLocal(),
      createdAt: DateTime.parse(map['created_at']! as String).toLocal(),
      updatedAt: DateTime.parse(map['updated_at']! as String).toLocal(),
      isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
      syncStatus: SyncStatus.fromDbValue(map['sync_status'] as String?),
    );
  }

  Map<String, Object?> toRemoteJson() {
    return {
      'id': id,
      'owner_id': ownerId,
      'type': type.dbValue,
      'amount': amount,
      'person_name': personName,
      'person_key': personKey,
      'note': note,
      'raw_transcript': rawTranscript,
      'entry_date': entryDate.toUtc().toIso8601String(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'is_deleted': isDeleted,
    };
  }

  factory LedgerEntry.fromRemoteJson(Map<String, dynamic> json) {
    final rawPerson = json['person_name'] as String?;
    final rawKey = json['person_key'] as String?;
    final rawAmount = json['amount'];
    final parsedAmount = rawAmount is num
        ? rawAmount.toDouble()
        : double.tryParse(rawAmount.toString()) ?? 0;

    return LedgerEntry(
      id: json['id'] as String,
      ownerId: (json['owner_id'] as String?) ?? 'default',
      type: EntryType.fromDbValue(json['type'] as String),
      amount: parsedAmount,
      personName: rawPerson,
      personKey: rawKey ??
          (rawPerson != null && rawPerson.trim().isNotEmpty
              ? normalizeTurkishKey(rawPerson)
              : null),
      note: (json['note'] as String?) ?? '',
      rawTranscript: json['raw_transcript'] as String?,
      entryDate: DateTime.parse(json['entry_date'] as String).toLocal(),
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toLocal(),
      isDeleted: (json['is_deleted'] as bool?) ?? false,
      syncStatus: SyncStatus.synced,
    );
  }
}
