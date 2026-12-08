import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/theme/app_theme.dart';

class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.entry,
    required this.onTap,
    this.showDate = false,
  });

  final LedgerEntry entry;
  final VoidCallback onTap;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final typeColor = AppTheme.colorForType(entry.type);
    final typeBg = AppTheme.bgForType(entry.type);
    final timeLabel = showDate
        ? DateFormat('d MMM HH:mm', 'tr_TR').format(entry.entryDate)
        : DateFormat('HH:mm', 'tr_TR').format(entry.entryDate);

    final hasPerson =
        entry.personName != null && entry.personName!.trim().isNotEmpty;
    final headline = hasPerson ? entry.personName! : entry.type.label;
    final subtitle = entry.note.trim().isNotEmpty ? entry.note : entry.type.label;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: typeBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  AppTheme.iconForType(entry.type),
                  color: typeColor,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: typeBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            entry.type.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: typeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$subtitle • $timeLabel',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                formatTurkishCurrency(entry.amount),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: typeColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
