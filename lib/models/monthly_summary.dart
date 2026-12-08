class MonthlySummary {
  const MonthlySummary({
    required this.monthKey,
    required this.summaryText,
    required this.modelUsed,
    required this.generatedAt,
  });

  final String monthKey;
  final String summaryText;
  final String modelUsed;
  final DateTime generatedAt;

  Map<String, Object?> toMap() {
    return {
      'month_key': monthKey,
      'summary_text': summaryText,
      'model_used': modelUsed,
      'generated_at': generatedAt.toUtc().toIso8601String(),
    };
  }

  factory MonthlySummary.fromMap(Map<String, dynamic> map) {
    return MonthlySummary(
      monthKey: map['month_key'] as String,
      summaryText: map['summary_text'] as String,
      modelUsed: (map['model_used'] as String?) ?? 'local',
      generatedAt: DateTime.parse(map['generated_at'] as String).toLocal(),
    );
  }
}
