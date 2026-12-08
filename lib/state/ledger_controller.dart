import 'package:flutter/foundation.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/models/monthly_summary.dart';
import 'package:sesli_defter/models/person_balance.dart';
import 'package:sesli_defter/services/balance_calculator.dart';
import 'package:sesli_defter/services/evren_summary_service.dart';
import 'package:sesli_defter/services/local_db_service.dart';
import 'package:sesli_defter/services/supabase_sync_service.dart';
import 'package:uuid/uuid.dart';

class LedgerController extends ChangeNotifier {
  LedgerController({
    required this.localDb,
    required this.syncService,
    required this.summaryService,
    DateTime? initialMonth,
  }) : _selectedMonth =
            BalanceCalculator.monthKeyFor(initialMonth ?? DateTime.now());

  final LocalDbService localDb;
  final SupabaseSyncService syncService;
  final EvrenSummaryService summaryService;
  final Uuid _uuid = const Uuid();

  List<LedgerEntry> _allEntries = const [];
  String _ownerId = 'default';
  String _selectedMonth;
  bool _isLoading = true;
  bool _isSyncing = false;
  bool _syncQueued = false;
  int _pendingSyncCount = 0;
  bool _lastSyncOk = true;

  MonthlySummary? _currentSummary;
  bool _isLoadingSummary = false;

  List<LedgerEntry> get allActiveEntries =>
      BalanceCalculator.activeEntries(_allEntries);

  String get selectedMonth => _selectedMonth;
  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  int get pendingSyncCount => _pendingSyncCount;
  bool get lastSyncOk => _lastSyncOk;
  MonthlySummary? get currentSummary => _currentSummary;
  bool get isLoadingSummary => _isLoadingSummary;

  List<LedgerEntry> get selectedMonthEntries =>
      BalanceCalculator.entriesForMonth(_allEntries, _selectedMonth);

  MonthlyStats get selectedMonthStats =>
      BalanceCalculator.calculateMonthlyStats(_allEntries, _selectedMonth);

  List<PersonBalance> get personBalances =>
      BalanceCalculator.calculatePersonBalances(_allEntries);

  List<String> get knownPeople =>
      personBalances.map((p) => p.displayName).toList();

  Future<void> loadInitial() async {
    _isLoading = true;
    notifyListeners();

    try {
      await localDb.init();
      _ownerId = await localDb.getOrCreateOwnerId();
      await _reloadLocalState();
    } catch (_) {
      // Prevent permanent loading spinner if storage fails to initialize
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    // Sync quietly in the background without blocking UI
    await syncNow();
  }

  Future<void> _reloadLocalState() async {
    _allEntries = await localDb.getAllEntries(includeDeleted: true);
    _pendingSyncCount = (await localDb.getPendingEntries()).length;
    _currentSummary = await localDb.getSummary(_selectedMonth);
  }

  Future<void> selectMonth(String monthKey) async {
    if (_selectedMonth == monthKey) return;
    _selectedMonth = monthKey;
    _currentSummary = await localDb.getSummary(_selectedMonth);
    notifyListeners();
  }

  Future<void> shiftMonth(int deltaMonths) async {
    final parts = _selectedMonth.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final shifted = DateTime(year, month + deltaMonths, 1);
    await selectMonth(BalanceCalculator.monthKeyFor(shifted));
  }

  Future<LedgerEntry> addEntry({
    required EntryType type,
    required double amount,
    String? personName,
    required String note,
    String? rawTranscript,
    DateTime? entryDate,
  }) async {
    final now = DateTime.now();
    final trimmedPerson = personName?.trim();
    final cleanPerson = (trimmedPerson != null && trimmedPerson.isNotEmpty)
        ? capitalizeTurkishWords(trimmedPerson)
        : null;

    final entry = LedgerEntry(
      id: _uuid.v4(),
      ownerId: _ownerId,
      type: type,
      amount: amount,
      personName: cleanPerson,
      personKey: cleanPerson != null ? normalizeTurkishKey(cleanPerson) : null,
      note: note.trim().isEmpty ? type.label : note.trim(),
      rawTranscript: rawTranscript,
      entryDate: entryDate ?? now,
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: SyncStatus.pending,
    );

    await localDb.upsertEntry(entry);
    final entryMonth = BalanceCalculator.monthKeyFor(entry.entryDate);
    await localDb.deleteSummary(entryMonth);
    _selectedMonth = entryMonth;
    await _reloadLocalState();
    notifyListeners();

    // Background sync (fire and forget safely)
    syncNow();
    return entry;
  }

  Future<void> updateEntry(LedgerEntry updated) async {
    final trimmedPerson = updated.personName?.trim();
    final cleanPerson = (trimmedPerson != null && trimmedPerson.isNotEmpty)
        ? capitalizeTurkishWords(trimmedPerson)
        : null;

    final next = updated.copyWith(
      personName: cleanPerson,
      clearPerson: cleanPerson == null,
      note: updated.note.trim().isEmpty ? updated.type.label : updated.note.trim(),
      updatedAt: DateTime.now(),
      syncStatus: SyncStatus.pending,
    );

    await localDb.upsertEntry(next);
    await localDb.deleteSummary(BalanceCalculator.monthKeyFor(next.entryDate));
    await _reloadLocalState();
    notifyListeners();

    syncNow();
  }

  Future<void> deleteEntry(String id) async {
    final existing = await localDb.getEntryById(id);
    await localDb.softDeleteEntry(id);
    if (existing != null) {
      await localDb.deleteSummary(
        BalanceCalculator.monthKeyFor(existing.entryDate),
      );
    }
    await _reloadLocalState();
    notifyListeners();

    syncNow();
  }

  Future<SyncResult> syncNow() async {
    if (_isSyncing) {
      _syncQueued = true;
      return const SyncResult(
        pushedCount: 0,
        pulledCount: 0,
        succeeded: true,
      );
    }

    _isSyncing = true;
    notifyListeners();

    late SyncResult result;
    try {
      do {
        _syncQueued = false;
        result = await syncService.syncNow();
        _lastSyncOk = result.succeeded;
        await _reloadLocalState();
      } while (_syncQueued && result.succeeded);
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
    return result;
  }

  Future<MonthlySummary> loadOrGenerateSummary({
    bool forceRefresh = false,
  }) async {
    final targetMonth = _selectedMonth;
    if (!forceRefresh &&
        _currentSummary != null &&
        _currentSummary!.monthKey == targetMonth) {
      return _currentSummary!;
    }

    _isLoadingSummary = true;
    notifyListeners();

    try {
      final generated = await summaryService.generateMonthlySummary(
        monthKey: targetMonth,
        allEntries: _allEntries,
      );
      await localDb.saveSummary(generated);
      if (_selectedMonth == targetMonth) {
        _currentSummary = generated;
      }
      // Push to Supabase quietly in background
      syncService.pushSummary(generated);
      return generated;
    } finally {
      if (_selectedMonth == targetMonth) {
        _isLoadingSummary = false;
      } else {
        _isLoadingSummary = false;
      }
      notifyListeners();
    }
  }
}
