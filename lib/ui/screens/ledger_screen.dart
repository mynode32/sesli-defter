import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/services/turkish_parser.dart';
import 'package:sesli_defter/services/voice_service.dart';
import 'package:sesli_defter/state/ledger_controller.dart';
import 'package:sesli_defter/theme/app_theme.dart';
import 'package:sesli_defter/ui/widgets/entry_confirm_sheet.dart';
import 'package:sesli_defter/ui/widgets/entry_tile.dart';
import 'package:sesli_defter/ui/widgets/voice_record_sheet.dart';

class LedgerScreen extends StatelessWidget {
  const LedgerScreen({
    super.key,
    required this.controller,
    required this.voiceEngine,
  });

  final LedgerController controller;
  final VoiceEngine voiceEngine;

  String _formatMonthTitle(String monthKey) {
    final parts = monthKey.split('-');
    final date = DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
    final raw = DateFormat('MMMM yyyy', 'tr_TR').format(date);
    return capitalizeTurkishWords(raw);
  }

  String _dayHeader(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Bugün';
    if (diff == 1) return 'Dün';
    return capitalizeTurkishWords(
      DateFormat('d MMMM EEEE', 'tr_TR').format(date),
    );
  }

  Future<void> _startVoiceFlow(BuildContext context) async {
    final transcript = await VoiceRecordSheet.show(
      context,
      voiceEngine: voiceEngine,
    );
    if (!context.mounted || transcript == null || transcript.trim().isEmpty) {
      return;
    }

    final parsed = TurkishParser.parse(
      transcript,
      knownPeople: controller.knownPeople,
    );

    final result = await EntryConfirmSheet.show(
      context,
      initialType: parsed.type,
      initialAmount: parsed.amount,
      initialPerson: parsed.personName,
      initialNote: parsed.note,
      rawTranscript: parsed.rawTranscript,
      knownPeople: controller.knownPeople,
      allowVoiceRetry: true,
    );

    if (!context.mounted || result == null) return;
    if (result.retryVoice) {
      await _startVoiceFlow(context);
      return;
    }

    await controller.addEntry(
      type: result.type,
      amount: result.amount,
      personName: result.personName,
      note: result.note,
      rawTranscript: parsed.rawTranscript,
    );

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Kaydedildi: ${result.type.label} • ${formatTurkishCurrency(result.amount)}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          backgroundColor: AppTheme.primaryGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _startManualFlow(BuildContext context) async {
    final result = await EntryConfirmSheet.show(
      context,
      initialType: EntryType.receivable,
      knownPeople: controller.knownPeople,
    );
    if (!context.mounted || result == null) return;

    await controller.addEntry(
      type: result.type,
      amount: result.amount,
      personName: result.personName,
      note: result.note,
    );

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Kaydedildi: ${result.type.label} • ${formatTurkishCurrency(result.amount)}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          backgroundColor: AppTheme.primaryGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _editEntry(BuildContext context, LedgerEntry entry) async {
    final result = await EntryConfirmSheet.show(
      context,
      initialType: entry.type,
      initialAmount: entry.amount,
      initialPerson: entry.personName,
      initialNote: entry.note,
      rawTranscript: entry.rawTranscript,
      knownPeople: controller.knownPeople,
      isEditing: true,
    );
    if (!context.mounted || result == null) return;

    if (result.deleteRequested) {
      await controller.deleteEntry(entry.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Kayıt silindi.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    await controller.updateEntry(
      entry.copyWith(
        type: result.type,
        amount: result.amount,
        personName: result.personName,
        clearPerson: result.personName == null,
        note: result.note,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stats = controller.selectedMonthStats;
    final entries = controller.selectedMonthEntries;

    // Group entries by calendar day
    final grouped = <String, List<LedgerEntry>>{};
    for (final entry in entries) {
      final key =
          '${entry.entryDate.year}-${entry.entryDate.month}-${entry.entryDate.day}';
      grouped.putIfAbsent(key, () => []).add(entry);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sesli Defter'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              onTap: () async {
                final res = await controller.syncNow();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        res.succeeded
                            ? 'Bulut yedeği güncel.'
                            : 'İnternet yok — kayıtlar telefonda güvende.',
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (controller.isSyncing)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Icon(
                        controller.pendingSyncCount == 0 && controller.lastSyncOk
                            ? Icons.cloud_done_outlined
                            : Icons.cloud_upload_outlined,
                        color: controller.pendingSyncCount == 0 &&
                                controller.lastSyncOk
                            ? AppTheme.incomeColor
                            : AppTheme.listeningAmber,
                        size: 24,
                      ),
                    if (controller.pendingSyncCount > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '${controller.pendingSyncCount}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.listeningAmber,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton.outlined(
                  onPressed: () => controller.shiftMonth(-1),
                  icon: const Icon(Icons.chevron_left_rounded, size: 28),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _formatMonthTitle(controller.selectedMonth),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton.outlined(
                  onPressed: () => controller.shiftMonth(1),
                  icon: const Icon(Icons.chevron_right_rounded, size: 28),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: _SummaryMiniCard(
                    title: 'Aldım',
                    value: formatTurkishCurrency(stats.totalIncome),
                    color: AppTheme.incomeColor,
                    bg: AppTheme.incomeBg,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SummaryMiniCard(
                    title: 'Verdim',
                    value: formatTurkishCurrency(stats.totalExpense),
                    color: AppTheme.expenseColor,
                    bg: AppTheme.expenseBg,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SummaryMiniCard(
                    title: 'Alacak',
                    value: formatTurkishCurrency(stats.openReceivablesTotal),
                    color: AppTheme.receivableColor,
                    bg: AppTheme.receivableBg,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: controller.isLoading
                ? const Center(child: CircularProgressIndicator())
                : entries.isEmpty
                    ? _EmptyLedgerHint(
                        onManualTap: () => _startManualFlow(context),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: grouped.length,
                        itemBuilder: (context, groupIndex) {
                          final dayEntries =
                              grouped.values.elementAt(groupIndex);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.only(top: 8, bottom: 8),
                                child: Text(
                                  _dayHeader(dayEntries.first.entryDate),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                              for (final entry in dayEntries) ...[
                                EntryTile(
                                  entry: entry,
                                  onTap: () => _editEntry(context, entry),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                          );
                        },
                      ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              border: Border(
                top: BorderSide(color: AppTheme.border, width: 1.2),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: SizedBox(
                    height: 72,
                    child: FilledButton(
                      key: const Key('voice_record_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.primaryGreen,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      onPressed: () => _startVoiceFlow(context),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.mic_rounded, size: 28),
                            SizedBox(width: 8),
                            Text(
                              'Söyle, Kaydedeyim',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 72,
                  child: OutlinedButton(
                    key: const Key('manual_add_button'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: () => _startManualFlow(context),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.edit_outlined, size: 22),
                          SizedBox(height: 2),
                          Text(
                            'Elle Yaz',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryMiniCard extends StatelessWidget {
  const _SummaryMiniCard({
    required this.title,
    required this.value,
    required this.color,
    required this.bg,
  });

  final String title;
  final String value;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 18,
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

class _EmptyLedgerHint extends StatelessWidget {
  const _EmptyLedgerHint({required this.onManualTap});

  final VoidCallback onManualTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: const BoxDecoration(
                    color: AppTheme.incomeBg,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.mic_rounded,
                    color: AppTheme.primaryGreen,
                    size: 36,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Bu ay henüz kayıt yok',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Aşağıdaki yeşil tuşa basıp şöyle söyleyebilirsin:',
                  style: TextStyle(fontSize: 16, color: AppTheme.textSecondary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                const _ExampleBubble(
                  text: '"Mehmet\'e bugün çalıştım 6 bin TL alacak var"',
                ),
                const SizedBox(height: 8),
                const _ExampleBubble(
                  text: '"Nalburdan 450 liraya boya aldım"',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExampleBubble extends StatelessWidget {
  const _ExampleBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppTheme.textPrimary,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}
