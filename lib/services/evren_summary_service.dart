import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:sesli_defter/config/app_config.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/models/monthly_summary.dart';
import 'package:sesli_defter/models/person_balance.dart';
import 'package:sesli_defter/services/balance_calculator.dart';

class EvrenSummaryService {
  EvrenSummaryService({
    required this.config,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  final AppConfig config;
  final http.Client _http;

  Future<MonthlySummary> generateMonthlySummary({
    required String monthKey,
    required List<LedgerEntry> allEntries,
  }) async {
    final stats = BalanceCalculator.calculateMonthlyStats(allEntries, monthKey);
    final monthEntries = BalanceCalculator.entriesForMonth(allEntries, monthKey);
    final people = BalanceCalculator.calculatePersonBalances(allEntries);

    if (monthEntries.isEmpty &&
        stats.openReceivablesTotal == 0 &&
        stats.openPayablesTotal == 0) {
      return MonthlySummary(
        monthKey: monthKey,
        summaryText:
            'Bu ay için henüz kayıt yok. Mikrofon tuşuna basıp ilk işini veya harcamanı söylediğinde aylık özetin burada hazırlanacak.',
        modelUsed: 'local',
        generatedAt: DateTime.now(),
      );
    }

    if (config.hasEvrenConfig) {
      final prompt = _buildPrompt(monthKey, stats, monthEntries, people);
      final models = <String>[
        config.evrenModel,
        if (config.evrenModel != 'auto') 'auto',
      ];

      for (final model in models) {
        final aiText = await _callEvren(model: model, userPrompt: prompt);
        if (aiText != null && aiText.trim().isNotEmpty) {
          return MonthlySummary(
            monthKey: monthKey,
            summaryText: aiText.trim(),
            modelUsed: model,
            generatedAt: DateTime.now(),
          );
        }
      }
    }

    return MonthlySummary(
      monthKey: monthKey,
      summaryText: _buildLocalFallbackSummary(stats, people),
      modelUsed: 'local',
      generatedAt: DateTime.now(),
    );
  }

  Future<String?> _callEvren({
    required String model,
    required String userPrompt,
  }) async {
    try {
      final base =
          config.evrenApiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      final uri = Uri.parse('$base/chat/completions');
      final resp = await _http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer ${config.evrenApiKey.trim()}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': model,
              'temperature': 0.3,
              'max_tokens': 1024,
              'messages': [
                {
                  'role': 'system',
                  'content':
                      'Sen bir ustanın / babanın günlük hesap defterini özetleyen samimi, sade ve net bir Türkçe asistansın. '
                          'Teknik muhasebe jargonu kullanma, madde işareti veya markdown yıldızı kullanma. '
                          'Sesli okunacak şekilde akıcı 3 ila 5 kısa Türkçe cümle yaz. '
                          'Toplam gelen parayı, harcanan parayı, elde kalan net parayı ve varsa kimde ne kadar alacak/borç beklediğini açıkça söyle.',
                },
                {
                  'role': 'user',
                  'content': userPrompt,
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 25));

      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        return null;
      }

      final decoded = jsonDecode(
        utf8.decode(resp.bodyBytes, allowMalformed: true),
      );
      if (decoded is! Map<String, dynamic>) return null;
      final choices = decoded['choices'];
      if (choices is! List || choices.isEmpty) return null;
      final message = choices.first['message'];
      if (message is! Map<String, dynamic>) return null;
      final content = message['content'];
      if (content is String && content.trim().isNotEmpty) {
        return content.trim();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  String _buildPrompt(
    String monthKey,
    MonthlyStats stats,
    List<LedgerEntry> monthEntries,
    List<PersonBalance> people,
  ) {
    final openReceivables = people
        .where((p) => p.remainingReceivable > 0)
        .take(5)
        .map((p) => '${p.displayName}: ${formatTurkishCurrency(p.remainingReceivable)}')
        .join(', ');
    final openPayables = people
        .where((p) => p.remainingPayable > 0)
        .take(5)
        .map((p) => '${p.displayName}: ${formatTurkishCurrency(p.remainingPayable)}')
        .join(', ');

    final recentLines = monthEntries.take(25).map((e) {
      final who = e.personName != null && e.personName!.isNotEmpty
          ? '${e.personName} - '
          : '';
      return '- ${e.type.label}: $who${formatTurkishCurrency(e.amount)} (${e.note})';
    }).join('\n');

    return '''
Ay: $monthKey
Bu ay gelen (Aldım): ${formatTurkishCurrency(stats.totalIncome)}
Bu ay giden (Verdim): ${formatTurkishCurrency(stats.totalExpense)}
Bu ay net elde kalan: ${formatTurkishCurrency(stats.netCash)}
Bu ay yazılan yeni alacak: ${formatTurkishCurrency(stats.monthlyReceivablesAdded)}
Toplam bekleyen alacaklar: ${formatTurkishCurrency(stats.openReceivablesTotal)}${openReceivables.isNotEmpty ? ' ($openReceivables)' : ''}
Toplam bekleyen borçlar: ${formatTurkishCurrency(stats.openPayablesTotal)}${openPayables.isNotEmpty ? ' ($openPayables)' : ''}

Bu ayın kayıtları:
$recentLines

Yukarıdaki verilere göre 3-5 kısa cümlelik samimi, anlaşılır bir aylık özet yaz.
''';
  }

  String _buildLocalFallbackSummary(
    MonthlyStats stats,
    List<PersonBalance> people,
  ) {
    final buffer = StringBuffer();
    buffer.write(
      'Bu ay toplam ${formatTurkishCurrency(stats.totalIncome)} aldın ve '
      '${formatTurkishCurrency(stats.totalExpense)} harcadın. ',
    );
    if (stats.netCash >= 0) {
      buffer.write('Elde net ${formatTurkishCurrency(stats.netCash)} kaldı. ');
    } else {
      buffer.write(
        'Giderler gelirden ${formatTurkishCurrency(stats.netCash.abs())} fazla görünüyor. ',
      );
    }

    final debtors = people.where((p) => p.remainingReceivable > 0).take(3).toList();
    if (stats.openReceivablesTotal > 0) {
      buffer.write(
        'Toplam ${formatTurkishCurrency(stats.openReceivablesTotal)} alacağın bekliyor',
      );
      if (debtors.isNotEmpty) {
        final detail = debtors
            .map((p) => '${p.displayName} (${formatTurkishCurrency(p.remainingReceivable)})')
            .join(', ');
        buffer.write(': $detail');
      }
      buffer.write('. ');
    }

    if (stats.openPayablesTotal > 0) {
      buffer.write(
        'Ödenmesi gereken toplam ${formatTurkishCurrency(stats.openPayablesTotal)} borç görünüyor.',
      );
    }

    return buffer.toString().trim();
  }
}
