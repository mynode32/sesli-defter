import 'package:flutter/material.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/models/person_balance.dart';
import 'package:sesli_defter/state/ledger_controller.dart';
import 'package:sesli_defter/theme/app_theme.dart';
import 'package:sesli_defter/ui/widgets/entry_confirm_sheet.dart';
import 'package:sesli_defter/ui/widgets/entry_tile.dart';

class PeopleScreen extends StatelessWidget {
  const PeopleScreen({
    super.key,
    required this.controller,
  });

  final LedgerController controller;

  void _openPersonDetail(BuildContext context, PersonBalance person) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.78,
          minChildSize: 0.5,
          maxChildSize: 0.94,
          expand: false,
          builder: (_, scrollController) {
            return AnimatedBuilder(
              animation: controller,
              builder: (_, __) {
                final matches = controller.personBalances
                    .where((p) => p.personKey == person.personKey);
                if (matches.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          person.displayName,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Bu kişiye ait aktif kayıt kalmadı.',
                          style: TextStyle(
                            fontSize: 16,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => Navigator.of(sheetCtx).pop(),
                          child: const Text('Kapat'),
                        ),
                      ],
                    ),
                  );
                }
                final fresh = matches.first;

                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 48,
                          height: 5,
                          decoration: BoxDecoration(
                            color: AppTheme.border,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        fresh.displayName,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          if (fresh.remainingReceivable > 0)
                            Expanded(
                              child: _PersonStatBadge(
                                label: 'Kalan Alacak',
                                value: formatTurkishCurrency(
                                  fresh.remainingReceivable,
                                ),
                                color: AppTheme.receivableColor,
                                bg: AppTheme.receivableBg,
                              ),
                            ),
                          if (fresh.remainingReceivable > 0 &&
                              fresh.remainingPayable > 0)
                            const SizedBox(width: 10),
                          if (fresh.remainingPayable > 0)
                            Expanded(
                              child: _PersonStatBadge(
                                label: 'Kalan Borç',
                                value: formatTurkishCurrency(
                                  fresh.remainingPayable,
                                ),
                                color: AppTheme.payableColor,
                                bg: AppTheme.payableBg,
                              ),
                            ),
                          if (!fresh.hasOpenBalance)
                            Expanded(
                              child: _PersonStatBadge(
                                label: 'Durum',
                                value: 'Hesap Kapalı',
                                color: AppTheme.incomeColor,
                                bg: AppTheme.incomeBg,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          if (fresh.remainingReceivable > 0)
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.incomeColor,
                                ),
                                onPressed: () => _quickRecord(
                                  sheetCtx,
                                  type: EntryType.income,
                                  personName: fresh.displayName,
                                  amount: fresh.remainingReceivable,
                                  note: '${fresh.displayName} tahsilat',
                                ),
                                icon: const Icon(Icons.payments_outlined),
                                label: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('Tahsilat Ekle'),
                                ),
                              ),
                            ),
                          if (fresh.remainingReceivable > 0 &&
                              fresh.remainingPayable > 0)
                            const SizedBox(width: 10),
                          if (fresh.remainingPayable > 0)
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.expenseColor,
                                ),
                                onPressed: () => _quickRecord(
                                  sheetCtx,
                                  type: EntryType.expense,
                                  personName: fresh.displayName,
                                  amount: fresh.remainingPayable,
                                  note: '${fresh.displayName} ödeme',
                                ),
                                icon: const Icon(Icons.outbox_rounded),
                                label: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('Ödeme Yap'),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'İşlem Geçmişi',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView.separated(
                          controller: scrollController,
                          itemCount: fresh.entries.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, idx) {
                            final entry = fresh.entries[idx];
                            return EntryTile(
                              entry: entry,
                              showDate: true,
                              onTap: () => _editEntry(sheetCtx, entry),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _quickRecord(
    BuildContext context, {
    required EntryType type,
    required String personName,
    required double amount,
    required String note,
  }) async {
    final res = await EntryConfirmSheet.show(
      context,
      initialType: type,
      initialPerson: personName,
      initialAmount: amount,
      initialNote: note,
      knownPeople: controller.knownPeople,
    );
    if (res == null) return;
    await controller.addEntry(
      type: res.type,
      amount: res.amount,
      personName: res.personName,
      note: res.note,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Kaydedildi: ${res.type.label} • ${formatTurkishCurrency(res.amount)}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          backgroundColor: AppTheme.primaryGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _editEntry(BuildContext context, LedgerEntry entry) async {
    final res = await EntryConfirmSheet.show(
      context,
      initialType: entry.type,
      initialAmount: entry.amount,
      initialPerson: entry.personName,
      initialNote: entry.note,
      rawTranscript: entry.rawTranscript,
      knownPeople: controller.knownPeople,
      isEditing: true,
    );
    if (res == null) return;
    if (res.deleteRequested) {
      await controller.deleteEntry(entry.id);
      return;
    }
    await controller.updateEntry(
      entry.copyWith(
        type: res.type,
        amount: res.amount,
        personName: res.personName,
        clearPerson: res.personName == null,
        note: res.note,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final people = controller.personBalances;

    return Scaffold(
      appBar: AppBar(title: const Text('Kişiler ve Hesaplar')),
      body: people.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Text(
                  'Kişi adıyla kayıt söylediğinde (ör. "Mehmet\'e 6 bin TL alacak var") burada otomatik hesap kartı oluşacak.',
                  style: TextStyle(fontSize: 17, color: AppTheme.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: people.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final person = people[index];
                final initial = person.displayName.isNotEmpty
                    ? person.displayName[0].toUpperCase()
                    : '?';

                final Color badgeColor;
                final Color badgeBg;
                final String badgeText;
                if (person.remainingReceivable > 0) {
                  badgeColor = AppTheme.receivableColor;
                  badgeBg = AppTheme.receivableBg;
                  badgeText =
                      '${formatTurkishCurrency(person.remainingReceivable)} Alacak';
                } else if (person.remainingPayable > 0) {
                  badgeColor = AppTheme.payableColor;
                  badgeBg = AppTheme.payableBg;
                  badgeText =
                      '${formatTurkishCurrency(person.remainingPayable)} Borç';
                } else {
                  badgeColor = AppTheme.incomeColor;
                  badgeBg = AppTheme.incomeBg;
                  badgeText = 'Hesap Kapalı';
                }

                return Card(
                  child: InkWell(
                    onTap: () => _openPersonDetail(context, person),
                    borderRadius: BorderRadius.circular(18),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: badgeBg,
                            child: Text(
                              initial,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: badgeColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  person.displayName,
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${person.entries.length} kayıt',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: badgeBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  badgeText,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: badgeColor,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _PersonStatBadge extends StatelessWidget {
  const _PersonStatBadge({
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
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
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
