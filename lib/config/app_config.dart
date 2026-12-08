class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabasePublishableKey,
    required this.evrenApiBaseUrl,
    required this.evrenApiKey,
    required this.evrenModel,
  });

  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
      supabasePublishableKey:
          String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
      evrenApiBaseUrl: String.fromEnvironment(
        'EVREN_API_BASE_URL',
        defaultValue: 'https://evren-llmapi.ssyz.org.tr/v1',
      ),
      evrenApiKey: String.fromEnvironment('EVREN_API_KEY'),
      evrenModel: String.fromEnvironment(
        'EVREN_MODEL',
        defaultValue: 'gemma-4-31b',
      ),
    );
  }

  final String supabaseUrl;
  final String supabasePublishableKey;
  final String evrenApiBaseUrl;
  final String evrenApiKey;
  final String evrenModel;

  bool get hasSupabaseConfig =>
      supabaseUrl.trim().isNotEmpty &&
      supabasePublishableKey.trim().isNotEmpty;

  bool get hasEvrenConfig =>
      evrenApiBaseUrl.trim().isNotEmpty && evrenApiKey.trim().isNotEmpty;
}
