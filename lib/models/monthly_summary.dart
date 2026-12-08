class MonthlySummary {
  const MonthlySummary({
    required this.monthKey,
    required this.summaryText,
    required this.modelUsed,
    required this.generatedAt,
    this.ownerId = 'default',
  });

  final String ownerId;
  final String monthKey;
  final String summaryText;
  final String modelUsed;
  final DateTime generatedAt;

  MonthlySummary copyWith({
    String? ownerId,
    String? monthKey,
    String? summaryText,
    String? modelUsed,
    DateTime? generatedAt,
  }) {
    return MonthlySummary(
      ownerId: ownerId ?? this.ownerId,
      monthKey: monthKey ?? this.monthKey,
      summaryText: summaryText ?? this.summaryText,
      modelUsed: modelUsed ?? this.modelUsed,
      generatedAt: generatedAt ?? this.generatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'month_key': monthKey,
      'summary_text': summaryText,
      'model_used': modelUsed,
      'generated_at': generatedAt.toUtc().toIso8601String(),
    };
  }

  Map<String, Object?> toRemoteMap(String effectiveOwnerId) {
    return {
      'owner_id': effectiveOwnerId,
      'month_key': monthKey,
      'summary_text': summaryText,
      'model_used': modelUsed,
      'generated_at': generatedAt.toUtc().toIso8601String(),
    };
  }

  factory MonthlySummary.fromMap(Map<String, dynamic> map) {
    return MonthlySummary(
      ownerId: (map['owner_id'] as String?) ?? 'default',
      monthKey: map['month_key'] as String,
      summaryText: map['summary_text'] as String,
      modelUsed: (map['model_used'] as String?) ?? 'local',
      generatedAt: DateTime.parse(map['generated_at'] as String).toLocal(),
    );
  }
}
