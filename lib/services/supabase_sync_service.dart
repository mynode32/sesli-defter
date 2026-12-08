import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:sesli_defter/config/app_config.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/models/monthly_summary.dart';
import 'package:sesli_defter/services/local_db_service.dart';

class SyncResult {
  const SyncResult({
    required this.pushedCount,
    required this.pulledCount,
    required this.succeeded,
    this.errorMessage,
  });

  final int pushedCount;
  final int pulledCount;
  final bool succeeded;
  final String? errorMessage;
}

class SupabaseSyncService {
  SupabaseSyncService({
    required this.config,
    required this.localDb,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  final AppConfig config;
  final LocalDbService localDb;
  final http.Client _http;

  String get _baseRestUrl {
    final trimmed = config.supabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return '$trimmed/rest/v1';
  }

  Map<String, String> _headers({bool upsert = false}) {
    final key = config.supabasePublishableKey.trim();
    final map = <String, String>{
      'apikey': key,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (!key.startsWith('sb_publishable_')) {
      map['Authorization'] = 'Bearer $key';
    }
    if (upsert) {
      map['Prefer'] = 'resolution=merge-duplicates,return=minimal';
    }
    return map;
  }

  Future<SyncResult> syncNow() async {
    if (!config.hasSupabaseConfig) {
      return const SyncResult(
        pushedCount: 0,
        pulledCount: 0,
        succeeded: false,
        errorMessage: 'Supabase yapılandırılmamış',
      );
    }

    var pushed = 0;
    var pulled = 0;

    try {
      final ownerId = await localDb.getOrCreateOwnerId();

      // 1. Push pending local entries scoped strictly to this device's ownerId
      final pending = await localDb.getPendingEntries();
      if (pending.isNotEmpty) {
        final uri = Uri.parse('$_baseRestUrl/ledger_entries?on_conflict=id');
        final payload = pending
            .map((e) => e.copyWith(ownerId: ownerId).toRemoteJson())
            .toList();
        final resp = await _http
            .post(
              uri,
              headers: _headers(upsert: true),
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 12));

        if (resp.statusCode >= 200 && resp.statusCode < 300) {
          for (final entry in pending) {
            await localDb.markSyncedIfUnchanged(entry.id, entry.updatedAt);
            pushed++;
          }
        } else if (resp.statusCode >= 400 &&
            resp.statusCode < 500 &&
            pending.length > 1) {
          // Avoid one bad row poisoning the entire batch: retry row-by-row
          for (final entry in pending) {
            final singleResp = await _http
                .post(
                  uri,
                  headers: _headers(upsert: true),
                  body: jsonEncode([
                    entry.copyWith(ownerId: ownerId).toRemoteJson(),
                  ]),
                )
                .timeout(const Duration(seconds: 10));
            if (singleResp.statusCode >= 200 && singleResp.statusCode < 300) {
              await localDb.markSyncedIfUnchanged(entry.id, entry.updatedAt);
              pushed++;
            }
          }
        } else {
          return SyncResult(
            pushedCount: 0,
            pulledCount: 0,
            succeeded: false,
            errorMessage: 'Gönderme hatası (${resp.statusCode})',
          );
        }
      }

      // 2. Pull ONLY this device's remote entries and merge (last-write-wins)
      final encodedOwner = Uri.encodeQueryComponent(ownerId);
      final getUri = Uri.parse(
        '$_baseRestUrl/ledger_entries?owner_id=eq.$encodedOwner&select=*&order=updated_at.desc&limit=1000',
      );
      final getResp = await _http
          .get(getUri, headers: _headers())
          .timeout(const Duration(seconds: 12));

      if (getResp.statusCode < 200 || getResp.statusCode >= 300) {
        return SyncResult(
          pushedCount: pushed,
          pulledCount: 0,
          succeeded: false,
          errorMessage: 'Çekme hatası (${getResp.statusCode})',
        );
      }

      final decoded = jsonDecode(
        utf8.decode(getResp.bodyBytes, allowMalformed: true),
      );
      if (decoded is List) {
        for (final item in decoded) {
          if (item is! Map<String, dynamic>) continue;
          final remote = LedgerEntry.fromRemoteJson(item);
          // Defense-in-depth: never accept another device's record
          if (remote.ownerId != ownerId) continue;

          final local = await localDb.getEntryById(remote.id);
          if (local == null) {
            await localDb.upsertEntry(remote);
            pulled++;
          } else if (remote.updatedAt.isAfter(local.updatedAt)) {
            await localDb.upsertEntry(remote);
            pulled++;
          }
        }
      }

      return SyncResult(
        pushedCount: pushed,
        pulledCount: pulled,
        succeeded: true,
      );
    } catch (_) {
      return SyncResult(
        pushedCount: pushed,
        pulledCount: pulled,
        succeeded: false,
        errorMessage: 'Bağlantı yok',
      );
    }
  }

  Future<void> pushSummary(MonthlySummary summary) async {
    if (!config.hasSupabaseConfig) return;
    try {
      final ownerId = await localDb.getOrCreateOwnerId();
      final uri = Uri.parse(
        '$_baseRestUrl/monthly_summaries?on_conflict=owner_id,month_key',
      );
      await _http
          .post(
            uri,
            headers: _headers(upsert: true),
            body: jsonEncode(summary.toRemoteMap(ownerId)),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Summary is already safely cached in local SQLite.
    }
  }
}
