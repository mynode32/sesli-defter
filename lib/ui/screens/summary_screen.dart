import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/services/voice_service.dart';
import 'package:sesli_defter/state/ledger_controller.dart';
import 'package:sesli_defter/theme/app_theme.dart';

class SummaryScreen extends StatefulWidget {
  const SummaryScreen({
    super.key,
    required this.controller,
    required this.voiceEngine,
  });

  final LedgerController controller;
  final VoiceEngine voiceEngine;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  bool _isSpeaking = false;

  @override
  void dispose() {
    widget.voiceEngine.stopSpeaking();
    super.dispose();
  }

  String _formatMonthTitle(String monthKey) {
    final parts = monthKey.split('-');
    final date = DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
    return capitalizeTurkishWords(DateFormat('MMMM yyyy', 'tr_TR').format(date));
  }

  Future<void> _toggleSpeak(String text) async {
    if (_isSpeaking) {
      await widget.voiceEngine.stopSpeaking();
      if (mounted) setState(() => _isSpeaking = false);
      return;
    }

    setState(() => _isSpeaking = true);
    await widget.voiceEngine.speak(
      text,
      onComplete: () {
        if (mounted) setState(() => _isSpeaking = false);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final stats = widget.controller.selectedMonthStats;
    final summary = widget.controller.currentSummary;
    final isLoading = widget.controller.isLoadingSummary;

    return Scaffold(
      appBar: AppBar(title: const Text('Aylık Özet')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton.outlined(
                onPressed: () {
                  widget.voiceEngine.stopSpeaking();
                  setState(() => _isSpeaking = false);
                  widget.controller.shiftMonth(-1);
                },
                icon: const Icon(Icons.chevron_left_rounded, size: 28),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _formatMonthTitle(widget.controller.selectedMonth),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton.outlined(
                onPressed: () {
                  widget.voiceEngine.stopSpeaking();
                  setState(() => _isSpeaking = false);
                  widget.controller.shiftMonth(1);
                },
                icon: const Icon(Icons.chevron_right_rounded, size: 28),
              ),
            ],
          ),
          const SizedBox(height: 14),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _StatBox(
                    label: 'Bu Ay Aldım',
                    value: formatTurkishCurrency(stats.totalIncome),
                    color: AppTheme.incomeColor,
                    bg: AppTheme.incomeBg,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatBox(
                    label: 'Bu Ay Verdim',
                    value: formatTurkishCurrency(stats.totalExpense),
                    color: AppTheme.expenseColor,
                    bg: AppTheme.expenseBg,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _StatBox(
                    label: 'Elde Kalan Net',
                    value: formatTurkishCurrency(stats.netCash),
                    color: stats.netCash >= 0
                        ? AppTheme.primaryGreen
                        : AppTheme.expenseColor,
                    bg: AppTheme.surface,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatBox(
                    label: 'Bekleyen Alacak',
                    value: formatTurkishCurrency(stats.openReceivablesTotal),
                    color: AppTheme.receivableColor,
                    bg: AppTheme.receivableBg,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.incomeBg,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.auto_awesome_rounded,
                          color: AppTheme.primaryGreen,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Yapay Zeka Aylık Özeti',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              'Sade Türkçe rapor, ister oku ister dinle',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Column(
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 14),
                          Text(
                            'Aylık özet hazırlanıyor...',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (summary != null) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.background,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: Text(
                        summary.summaryText,
                        style: const TextStyle(
                          fontSize: 18,
                          height: 1.55,
                          color: AppTheme.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const Key('speak_summary_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _isSpeaking
                            ? AppTheme.listeningAmber
                            : AppTheme.primaryGreen,
                      ),
                      onPressed: () => _toggleSpeak(summary.summaryText),
                      icon: Icon(
                        _isSpeaking
                            ? Icons.stop_circle_outlined
                            : Icons.volume_up_rounded,
                        size: 26,
                      ),
                      label: Text(_isSpeaking ? 'Okumayı Durdur' : 'Sesli Dinle'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: const Key('refresh_summary_button'),
                      onPressed: () {
                        widget.voiceEngine.stopSpeaking();
                        setState(() => _isSpeaking = false);
                        widget.controller
                            .loadOrGenerateSummary(forceRefresh: true);
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Özeti Yenile'),
                    ),
                  ] else ...[
                    const Text(
                      'Bu ayın hesaplarını tek tuşla sade Türkçe özet haline getirelim.',
                      style: TextStyle(
                        fontSize: 16,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const Key('generate_summary_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.primaryGreen,
                      ),
                      onPressed: () =>
                          widget.controller.loadOrGenerateSummary(),
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: const Text('Aylık Özeti Hazırla'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
  });

  final String label;
  final String value;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
