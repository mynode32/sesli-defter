import 'package:flutter/material.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/theme/app_theme.dart';

class EntryFormResult {
  const EntryFormResult({
    required this.type,
    required this.amount,
    required this.personName,
    required this.note,
    this.retryVoice = false,
    this.deleteRequested = false,
  });

  final EntryType type;
  final double amount;
  final String? personName;
  final String note;
  final bool retryVoice;
  final bool deleteRequested;
}

class EntryConfirmSheet extends StatefulWidget {
  const EntryConfirmSheet({
    super.key,
    required this.initialType,
    this.initialAmount,
    this.initialPerson,
    this.initialNote = '',
    this.rawTranscript,
    this.knownPeople = const [],
    this.isEditing = false,
    this.allowVoiceRetry = false,
  });

  final EntryType initialType;
  final double? initialAmount;
  final String? initialPerson;
  final String initialNote;
  final String? rawTranscript;
  final List<String> knownPeople;
  final bool isEditing;
  final bool allowVoiceRetry;

  static Future<EntryFormResult?> show(
    BuildContext context, {
    required EntryType initialType,
    double? initialAmount,
    String? initialPerson,
    String initialNote = '',
    String? rawTranscript,
    List<String> knownPeople = const [],
    bool isEditing = false,
    bool allowVoiceRetry = false,
  }) {
    return showModalBottomSheet<EntryFormResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => EntryConfirmSheet(
        initialType: initialType,
        initialAmount: initialAmount,
        initialPerson: initialPerson,
        initialNote: initialNote,
        rawTranscript: rawTranscript,
        knownPeople: knownPeople,
        isEditing: isEditing,
        allowVoiceRetry: allowVoiceRetry,
      ),
    );
  }

  @override
  State<EntryConfirmSheet> createState() => _EntryConfirmSheetState();
}

class _EntryConfirmSheetState extends State<EntryConfirmSheet> {
  late EntryType _selectedType;
  late final TextEditingController _amountController;
  late final TextEditingController _personController;
  late final TextEditingController _noteController;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialType;
    final initialAmountText = widget.initialAmount != null &&
            widget.initialAmount! > 0
        ? (widget.initialAmount! % 1 == 0
            ? widget.initialAmount!.toInt().toString()
            : widget.initialAmount!.toStringAsFixed(2).replaceAll('.', ','))
        : '';
    _amountController = TextEditingController(text: initialAmountText);
    _personController = TextEditingController(text: widget.initialPerson ?? '');
    _noteController = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _personController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  double? _parseAmountInput(String raw) {
    final cleaned = raw.trim().replaceAll('₺', '').replaceAll(' ', '');
    if (cleaned.isEmpty) return null;
    if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(cleaned)) {
      return double.tryParse(cleaned.replaceAll('.', ''));
    }
    if (RegExp(r'^\d{1,3}(\.\d{3})+,\d{1,2}$').hasMatch(cleaned)) {
      return double.tryParse(
        cleaned.replaceAll('.', '').replaceAll(',', '.'),
      );
    }
    return double.tryParse(cleaned.replaceAll(',', '.'));
  }

  void _submit() {
    final amount = _parseAmountInput(_amountController.text);
    if (amount == null || !amount.isFinite || amount <= 0 || amount >= 1e9) {
      setState(() {
        _validationError = 'Lütfen geçerli bir tutar girin (ör. 6000).';
      });
      return;
    }

    final person = _personController.text.trim();
    Navigator.of(context).pop(
      EntryFormResult(
        type: _selectedType,
        amount: amount,
        personName: person.isEmpty ? null : person,
        note: _noteController.text.trim(),
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kaydı Sil'),
        content: const Text('Bu kaydı silmek istediğine emin misin?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.expenseColor,
              minimumSize: const Size(100, 44),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      Navigator.of(context).pop(
        const EntryFormResult(
          type: EntryType.expense,
          amount: 0,
          personName: null,
          note: '',
          deleteRequested: true,
        ),
      );
    }
  }

  Widget _buildTypePill(EntryType type) {
    final selected = _selectedType == type;
    final color = AppTheme.colorForType(type);
    final bg = AppTheme.bgForType(type);
    return InkWell(
      key: Key('type_chip_${type.dbValue}'),
      onTap: () => setState(() => _selectedType = type),
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? color : bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : color.withValues(alpha: 0.35),
            width: selected ? 2 : 1.2,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              AppTheme.iconForType(type),
              color: selected ? Colors.white : color,
              size: 20,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  type.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : color,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.isEditing ? 'Kaydı Düzenle' : 'Kaydı Onayla',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                if (widget.isEditing)
                  IconButton(
                    tooltip: 'Sil',
                    onPressed: _confirmDelete,
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppTheme.expenseColor,
                      size: 28,
                    ),
                  ),
              ],
            ),
            if (widget.rawTranscript != null &&
                widget.rawTranscript!.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Text(
                  'Duyulan: "${widget.rawTranscript}"',
                  style: const TextStyle(
                    fontSize: 14,
                    fontStyle: FontStyle.italic,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _buildTypePill(EntryType.income)),
                    const SizedBox(width: 8),
                    Expanded(child: _buildTypePill(EntryType.expense)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _buildTypePill(EntryType.receivable)),
                    const SizedBox(width: 8),
                    Expanded(child: _buildTypePill(EntryType.payable)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('amount_field'),
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
              decoration: InputDecoration(
                labelText: 'Tutar (TL)',
                suffixText: '₺',
                suffixStyle: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textSecondary,
                ),
                errorText: _validationError,
              ),
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('person_field'),
              controller: _personController,
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                labelText: 'Kişi / Yer (İsteğe bağlı)',
                hintText: 'Örn: Mehmet, Nalbur Hasan',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
            ),
            if (widget.knownPeople.isNotEmpty) ...[
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: widget.knownPeople.take(8).map((name) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        label: Text(
                          name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () {
                          _personController.text = name;
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              key: const Key('note_field'),
              controller: _noteController,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 17),
              decoration: const InputDecoration(
                labelText: 'Açıklama',
                hintText: 'Örn: Bugün çalıştım, boya aldım',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                if (widget.allowVoiceRetry) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop(
                          const EntryFormResult(
                            type: EntryType.expense,
                            amount: 0,
                            personName: null,
                            note: '',
                            retryVoice: true,
                          ),
                        );
                      },
                      icon: const Icon(Icons.mic_rounded),
                      label: const Text('Tekrar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    key: const Key('save_entry_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryGreen,
                    ),
                    onPressed: _submit,
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: Text(widget.isEditing ? 'GÜNCELLE' : 'KAYDET'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
