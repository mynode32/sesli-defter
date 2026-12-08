import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sesli_defter/config/app_config.dart';
import 'package:sesli_defter/services/evren_summary_service.dart';
import 'package:sesli_defter/services/local_db_service.dart';
import 'package:sesli_defter/services/supabase_sync_service.dart';
import 'package:sesli_defter/services/voice_service.dart';
import 'package:sesli_defter/state/ledger_controller.dart';
import 'package:sesli_defter/theme/app_theme.dart';
import 'package:sesli_defter/ui/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR');

  final config = AppConfig.fromEnvironment();
  final localDb = LocalDbService();
  await localDb.init();
  final syncService = SupabaseSyncService(config: config, localDb: localDb);
  final summaryService = EvrenSummaryService(config: config);
  final controller = LedgerController(
    localDb: localDb,
    syncService: syncService,
    summaryService: summaryService,
  );

  // Start loading local database immediately; UI renders smoothly
  controller.loadInitial();

  runApp(
    SesliDefterApp(
      controller: controller,
      voiceEngine: DeviceVoiceService(),
    ),
  );
}

class SesliDefterApp extends StatelessWidget {
  const SesliDefterApp({
    super.key,
    required this.controller,
    required this.voiceEngine,
  });

  final LedgerController controller;
  final VoiceEngine voiceEngine;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sesli Defter',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      home: HomeShell(
        controller: controller,
        voiceEngine: voiceEngine,
      ),
    );
  }
}
