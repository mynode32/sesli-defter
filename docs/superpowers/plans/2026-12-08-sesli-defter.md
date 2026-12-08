# Sesli Defter Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Baba için tek dokunuşla Türkçe sesli gelir/gider/alacak/borç kaydeden, offline-first SQLite + Supabase senkronizasyonlu ve Evren AI aylık sesli özetli Android APK uygulaması (`Sesli Defter`) geliştirip GitHub Releases üzerinden indirilebilir şekilde teslim etmek.

**Architecture:** Tek kod tabanlı Flutter (Dart) Android uygulaması; saf Dart alan servisleri (`TurkishParser`, `BalanceCalculator`) UI ve ağdan tamamen izole edilmiştir. Veriler önce yerel SQLite veritabanına yazılır (`LocalDbService`), ardından arka planda Supabase PostgREST API (`SupabaseSyncService`) ile senkronize edilir; aylık Türkçe özetler Evren LLM OpenAI-uyumlu `/v1/chat/completions` API (`EvrenSummaryService`) ile üretilip önbelleğe alınır ve `flutter_tts` ile sesli okutulabilir.

**Tech Stack:** Flutter 3.50 / Dart 3.14, `sqflite` (+ `sqflite_common_ffi` testler için), `http`, `speech_to_text`, `flutter_tts`, `intl`, `uuid`, Supabase PostgreSQL + PostgREST, Evren LLM API (`gemma-4-31b` / `auto`), GitHub Actions (Release APK + GitHub Releases).

**Spec:** [2026-12-08-sesli-defter-design.md](../specs/2026-12-08-sesli-defter-design.md)

## Global Constraints

- **Uygulama adı:** `Sesli Defter`, paket adı `com.seslidefter.app`, Android `minSdk = 23`.
- **İşlem türleri:** Yalnızca 4 tür (`income`, `expense`, `receivable`, `payable`) — Türkçe etiketleri sırasıyla `Aldım`, `Verdim`, `Alacağım Var`, `Borcum Var`.
- **Gizli anahtarlar:** `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `EVREN_API_BASE_URL`, `EVREN_API_KEY`, `EVREN_MODEL` kaynak kodda asla düz metin olarak yer almaz; yalnızca `String.fromEnvironment(...)` (`--dart-define`) üzerinden okunur.
- **Offline-first:** Kayıt, düzenleme ve silme internet veya Supabase olmadan da anında SQLite'a yazılır; ağ hataları babaya bloklayıcı hata penceresi açmaz.
- **Erişilebilirlik:** Sıcak krem arka plan (`#FAF8F5`), ana metin `#1C1917`, buton yüksekliği en az `56dp`, ana mikrofon butonu en az `72dp`, giriş/şifre ekranı yok.
- **Test & analiz:** Her teslimat öncesi `flutter analyze` sıfır hata ve `flutter test` tamamen yeşil olmalıdır.

## Review Focus

1. **Türkçe `İ/ı` büyük-küçük harf normalizasyonu:** *"İSMAİL'e 2 bin alacak"* ile *"ismail'den 500 aldım"* cümleleri standart Dart `.toLowerCase()` yüzünden iki ayrı kişiye bölünmemeli; Türkçe duyarlı `normalizeTurkishKey` her ikisini de `ismail` olarak birleştirmelidir. (Pinned in Task 1 & Task 3 tests.)
2. **Malzeme satın alma vs. para tahsilatı ayrımı:** *"Nalburdan 450 liraya boya aldım"* cümlesi `aldım` fiili yüzünden gelir (`income`) değil gider (`expense`) olarak sınıflandırılmalı; *"Mehmet'ten 2 bin TL aldım"* ise gelir (`income`) olmalıdır. (Pinned in Task 2 tests.)
3. **Tutarsız / sıfır tutarlı konuşma:** Baba tutar söylemeden konuşursa (örn. *"Mehmet'e yarın gidilecek"*) ayrıştırıcı çökmemeli, `amount: null` dönmeli ve onay kartı tutar `<= 0` iken kaydetmeyi engelleyip tutar girişine yönlendirmelidir. (Pinned in Task 2 & Task 5 tests.)
4. **Fazla tahsilatta negatif alacak koruması:** Mehmet'te `4.000 ₺` alacak varken `5.000 ₺` tahsilat girilirse Mehmet'in kalan alacağı `-1.000 ₺` değil `0 ₺` olmalı, toplam tahsilat doğru kaydedilmelidir. (Pinned in Task 3 tests.)
5. **Çevrimdışı / başarısız Evren AI ve Supabase dayanıklılığı:** Evren API 500/timeout döndüğünde veya cihaz çevrimdışıyken aylık özet çökmemeli, yerel deterministik Türkçe özet dönmeli; Supabase erişilemezken `pending` kayıtlar yerelde korunup sonraki senkronizasyonda gönderilmelidir. (Pinned in Task 4 tests.)

---

### Task 1: Flutter Proje İskeleti, Android İzinleri, Tema ve Veri Modelleri

**Files:**
- Create: `pubspec.yaml` (via `flutter create` + güncellenmiş bağımlılıklar)
- Modify: `android/app/src/main/AndroidManifest.xml`
- Modify: `android/app/build.gradle.kts`
- Create: `lib/config/app_config.dart`
- Create: `lib/theme/app_theme.dart`
- Create: `lib/models/ledger_entry.dart`
- Create: `lib/models/person_balance.dart`
- Create: `lib/models/monthly_summary.dart`
- Create: `test/models_test.dart`

**Interfaces:**
- Consumes: Yok (kök katman).
- Produces:
  - `AppConfig`: `supabaseUrl`, `supabasePublishableKey`, `evrenApiBaseUrl`, `evrenApiKey`, `evrenModel`, `hasSupabaseConfig`, `hasEvrenConfig`
  - `EntryType` enum (`income`, `expense`, `receivable`, `payable`) + `.dbValue`, `.label`, `.fromDbValue(String)`
  - `normalizeTurkishKey(String raw)` → `String`
  - `formatTurkishCurrency(double amount)` → `String`
  - `LedgerEntry` (`id`, `type`, `amount`, `personName`, `personKey`, `note`, `rawTranscript`, `entryDate`, `createdAt`, `updatedAt`, `isDeleted`, `syncStatus`) + `toLocalMap()`, `fromLocalMap()`, `toRemoteJson()`, `fromRemoteJson()`, `copyWith()`
  - `PersonBalance` (`personKey`, `displayName`, `remainingReceivable`, `remainingPayable`, `totalCollected`, `totalPaid`, `entries`)
  - `MonthlySummary` (`monthKey`, `summaryText`, `modelUsed`, `generatedAt`) + `toMap()`, `fromMap()`

- [ ] **Step 1: Flutter projesini oluştur ve bağımlılıkları ekle**

Run:
```powershell
flutter create --org com.seslidefter --project-name sesli_defter --platforms android .
```

`pubspec.yaml` bağımlılıklarını ekle: `sqflite`, `path`, `http`, `speech_to_text`, `flutter_tts`, `intl`, `uuid`; `dev_dependencies` içine `sqflite_common_ffi`.

- [ ] **Step 2: AndroidManifest izinlerini ve `minSdk = 23` ayarını yapılandır**

`android/app/src/main/AndroidManifest.xml` içine:
- `RECORD_AUDIO`, `INTERNET` izinleri
- `android:label="Sesli Defter"`
- Android 11+ `<queries>` bloğu (`android.speech.RecognitionService` ve `android.intent.action.TTS_SERVICE`).

`android/app/build.gradle.kts` içinde `minSdk = 23` ve `applicationId = "com.seslidefter.app"` ayarla.

- [ ] **Step 3: Önce başarısız olacak model testini yaz (`test/models_test.dart`)**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sesli_defter/models/ledger_entry.dart';
import 'package:sesli_defter/models/monthly_summary.dart';

void main() {
  test('normalizeTurkishKey handles Turkish I/i/İ/ı and whitespace', () {
    expect(normalizeTurkishKey('  İSMAİL  '), 'ismail');
    expect(normalizeTurkishKey('Işık Usta'), 'isik usta');
    expect(normalizeTurkishKey('Mehmet'), 'mehmet');
    expect(normalizeTurkishKey('ŞÜKRÜ ÖZTÜRK'), 'sukru ozturk');
  });

  test('LedgerEntry round-trips local SQLite map and remote Supabase JSON', () {
    final now = DateTime.utc(2026, 12, 8, 10, 30);
    final entry = LedgerEntry(
      id: '11111111-1111-4111-8111-111111111111',
      type: EntryType.receivable,
      amount: 6000,
      personName: 'Mehmet',
      personKey: 'mehmet',
      note: 'Bugün çalıştım',
      rawTranscript: "Mehmet'e bugün çalıştım 6 bin TL alacak var",
      entryDate: now,
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: SyncStatus.pending,
    );

    final fromLocal = LedgerEntry.fromLocalMap(entry.toLocalMap());
    expect(fromLocal.id, entry.id);
    expect(fromLocal.type, EntryType.receivable);
    expect(fromLocal.amount, 6000);
    expect(fromLocal.syncStatus, SyncStatus.pending);

    final fromRemote = LedgerEntry.fromRemoteJson(entry.toRemoteJson());
    expect(fromRemote.personName, 'Mehmet');
    expect(fromRemote.syncStatus, SyncStatus.synced);
  });

  test('MonthlySummary serializes cleanly', () {
    final summary = MonthlySummary(
      monthKey: '2026-12',
      summaryText: 'Bu ay güzel geçti.',
      modelUsed: 'gemma-4-31b',
      generatedAt: DateTime.utc(2026, 12, 8, 12, 0),
    );
    final decoded = MonthlySummary.fromMap(summary.toMap());
    expect(decoded.monthKey, '2026-12');
    expect(decoded.modelUsed, 'gemma-4-31b');
  });
}
```

- [ ] **Step 4: Testin başarısız olduğunu doğrula**

Run: `flutter test test/models_test.dart`
Expected: FAIL (model dosyaları henüz yok).

- [ ] **Step 5: `app_config.dart`, `app_theme.dart` ve 3 model dosyasını yaz**

- `lib/config/app_config.dart`: `--dart-define` sabitleri (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `EVREN_API_BASE_URL` varsayılan `https://evren-llmapi.ssyz.org.tr/v1`, `EVREN_API_KEY`, `EVREN_MODEL` varsayılan `gemma-4-31b`).
- `lib/models/ledger_entry.dart`: `EntryType`, `SyncStatus`, `normalizeTurkishKey`, `formatTurkishCurrency`, `LedgerEntry`.
- `lib/models/person_balance.dart`: `PersonBalance`.
- `lib/models/monthly_summary.dart`: `MonthlySummary`.
- `lib/theme/app_theme.dart`: Sıcak krem zemin (`#FAF8F5`), yüksek kontrast tipografi, 4 işlem türü rengi.

- [ ] **Step 6: Testleri çalıştır ve commit et**

Run: `flutter test test/models_test.dart`
Expected: PASS.

```bash
git add -A
git commit -m "feat: scaffold Flutter app, Android config, theme, and core models"
```

---

### Task 2: Yerel Türkçe Sesli Cümle Ayrıştırıcı (`turkish_parser.dart`)

**Files:**
- Create: `lib/services/turkish_parser.dart`
- Create: `test/turkish_parser_test.dart`

**Interfaces:**
- Consumes: `EntryType`, `normalizeTurkishKey` from `lib/models/ledger_entry.dart`.
- Produces:
  - `ParsedEntry` (`type`, `amount`, `personName`, `note`, `rawTranscript`, `isConfident`)
  - `TurkishParser.parse(String transcript, {List<String> knownPeople = const []})` → `ParsedEntry`

- [ ] **Step 1: Kapsamlı başarısız test dosyasını yaz (`test/turkish_parser_test.dart`)**

20+ gerçekçi Türkçe esnaf/usta cümlesini ve Review Focus edge case'lerini kapsayan testler:
- `"Mehmet'e bugün çalıştım 6 bin TL alacak var"` → `receivable`, `6000`, `Mehmet`
- `"Mehmet'ten 2 bin TL aldım"` → `income`, `2000`, `Mehmet`
- `"Nalburdan 450 liraya boya aldım"` → `expense`, `450`, `Nalbur` (veya null/Nalbur)
- `"Hasan abiye 1 buçuk bin verdim"` → `expense`, `1500`, `Hasan Abi`
- `"Ali'ye iki yüz elli lira borcum var"` → `payable`, `250`, `Ali`
- `"İSMAİL'e 3.500 TL iş yaptım alacağım var"` (knownPeople: `['İsmail']`) → `receivable`, `3500`, `İsmail`
- `"üç bin beş yüz lira yevmiye aldım"` → `income`, `3500`
- `"1250,50 tl mazot aldım"` → `expense`, `1250.5`
- `"Ahmet 4 bin lira verdi"` → `income`, `4000`, `Ahmet`
- `"Mehmet'e yarın gidilecek"` (tutar yok) → `amount == null`, çökmez.
- `""` (boş metin) → `amount == null`, çökmez.

- [ ] **Step 2: Testin başarısız olduğunu doğrula**

Run: `flutter test test/turkish_parser_test.dart`
Expected: FAIL.

- [ ] **Step 3: `lib/services/turkish_parser.dart` implementasyonunu yaz**

Ayrıştırıcı adımları:
1. Türkçe yazıyla sayı çözümleyici (`bir`..`dokuz`, `on`..`doksan`, `yüz`, `bin`, `buçuk`) + rakam/nokta/virgül/bin kombinasyonları (`6 bin`, `1,5 bin`, `1 buçuk bin`, `4.500`, `450,50`).
2. İşlem türü sınıflandırıcı:
   - Önce `receivable` kalıpları (`alacağım var`, `alacak var`, `alacağım`, `alacak`, `hak ediş`, tutar + `çalıştım` ve `aldım` yok).
   - Sonra `payable` kalıpları (`borcum var`, `vereceğim var`, `vereceğim`, `borcum`, `borçlandım`).
   - Sonra `expense` kalıpları (`verdim`, `ödedim`, `harcadım`, `masraf`, `gider`, veya `aldım` + malzeme/harcama kelimeleri: `boya`, `mazot`, `benzin`, `malzeme`, `çimento`, `fayans`, `nalbur`, `market`, `yemek`, `ekmek`, `fatura`, `elektrik`, `su`, `kablo`, `vida`, `alçı`, `sıva`, `alet`, `tamir`, `parça`, `harç`, `kum`, `tuğla`, `lira ya`, `liraya`, `tl'ye`, `tlye`).
   - Sonra `income` kalıpları (`aldım`, `tahsil`, `geldi`, `kazandım`, `ödeme aldım`, `yevmiye`, `<kişi> ... verdi`).
3. Kişi adı çıkarıcı:
   - Önce bilinen kişi adlarında (`knownPeople`) Türkçe normalize kök eşleşmesi arar (ör. `mehmet` -> `Mehmet`, `ismail` -> `İsmail`).
   - Yoksa Türkçe yönelme/ayrılma ekli kelimeyi (`'e`, `'a`, `'ye`, `'ya`, `'ten`, `'tan`, `'den`, `'dan`, `abiye`, `abiden`, `ustaya`, `ustadan`) veya cümle başındaki kişi/yer ismini (stopword olmayan: `bugün`, `dün`, `yarın`, `bir`, `iki`, vb. hariç) çıkarır ve baş harfini büyütür.
4. Kısa, temiz not çıkarıcı (ham cümleyi kırpıp anlamlı özet bırakır).

- [ ] **Step 4: Testleri çalıştır ve commit et**

Run: `flutter test test/turkish_parser_test.dart`
Expected: PASS (tüm senaryolar yeşil).

```bash
git add lib/services/turkish_parser.dart test/turkish_parser_test.dart
git commit -m "feat: add offline Turkish voice ledger parser with unit tests"
```

---

### Task 3: Kasa ve Kişi Bakiye Hesaplayıcı (`balance_calculator.dart`)

**Files:**
- Create: `lib/services/balance_calculator.dart`
- Create: `test/balance_calculator_test.dart`

**Interfaces:**
- Consumes: `LedgerEntry`, `EntryType`, `PersonBalance`, `normalizeTurkishKey`.
- Produces:
  - `MonthlyStats` (`monthKey`, `totalIncome`, `totalExpense`, `netCash`, `monthlyReceivablesAdded`, `openReceivablesTotal`, `openPayablesTotal`, `entryCount`)
  - `BalanceCalculator.calculateMonthlyStats(List<LedgerEntry> allEntries, String monthKey)` → `MonthlyStats`
  - `BalanceCalculator.calculatePersonBalances(List<LedgerEntry> allEntries)` → `List<PersonBalance>`
  - `BalanceCalculator.entriesForMonth(List<LedgerEntry> allEntries, String monthKey)` → `List<LedgerEntry>`
  - `BalanceCalculator.monthKeyFor(DateTime date)` → `String`

- [ ] **Step 1: Başarısız testleri yaz (`test/balance_calculator_test.dart`)**

Test senaryoları:
- Mehmet: `6.000 ₺` alacak + `2.000 ₺` tahsilat (`income`) → `remainingReceivable == 4000`, `totalCollected == 2000`.
- Fazla tahsilat: Mehmet `4.000 ₺` alacak + `5.000 ₺` tahsilat → `remainingReceivable == 0` (eksiye düşmez!).
- Borç kapatma: Nalbur Hasan `1.500 ₺` borç (`payable`) + `500 ₺` ödeme (`expense`) → `remainingPayable == 1000`.
- Türkçe normalizasyon birleştirme: `İSMAİL` ve `ismail` tek `PersonBalance` altında toplanır.
- Silinmiş (`isDeleted == true`) kayıtlar hem aylık özetten hem kişi hesabından tamamen dışlanır.
- Farklı aylara ait kayıtlar sadece ilgili ayın gelir/gider toplamına girer; `openReceivablesTotal` tüm zamanların kapanmamış alacaklarını gösterir.

- [ ] **Step 2: Testin başarısız olduğunu doğrula**

Run: `flutter test test/balance_calculator_test.dart`
Expected: FAIL.

- [ ] **Step 3: `lib/services/balance_calculator.dart` implementasyonunu yaz**

- [ ] **Step 4: Testleri çalıştır ve commit et**

Run: `flutter test test/balance_calculator_test.dart`
Expected: PASS.

```bash
git add lib/services/balance_calculator.dart test/balance_calculator_test.dart
git commit -m "feat: add monthly cashflow and person balance calculator"
```

---

### Task 4: SQLite, Supabase PostgreSQL Kurulumu & Sync ve Evren AI Özet Servisi

**Files:**
- Create: `supabase/schema.sql`
- Create: `lib/services/local_db_service.dart`
- Create: `lib/services/supabase_sync_service.dart`
- Create: `lib/services/evren_summary_service.dart`
- Create: `test/local_db_service_test.dart`
- Create: `test/supabase_sync_service_test.dart`
- Create: `test/evren_summary_service_test.dart`

**Interfaces:**
- Consumes: `AppConfig`, `LedgerEntry`, `MonthlySummary`, `BalanceCalculator`, `MonthlyStats`, `PersonBalance`.
- Produces:
  - `LocalDbService`: `init()`, `getAllEntries({bool includeDeleted})`, `upsertEntry(LedgerEntry)`, `softDeleteEntry(String id)`, `getPendingEntries()`, `markSynced(String id)`, `getSummary(String monthKey)`, `saveSummary(MonthlySummary)`, `close()`
  - `SupabaseSyncService`: `syncNow()` → `SyncResult(pushedCount, pulledCount, succeeded, errorMessage)`
  - `EvrenSummaryService`: `generateMonthlySummary({required String monthKey, required List<LedgerEntry> allEntries})` → `MonthlySummary`

- [ ] **Step 1: `supabase/schema.sql` dosyasını yaz ve canlı Supabase PostgreSQL'de çalıştır**

Tablolar:
- `public.ledger_entries` (`id uuid primary key`, `type text`, `amount numeric(12,2)`, `person_name text`, `person_key text`, `note text`, `raw_transcript text`, `entry_date timestamptz`, `created_at timestamptz`, `updated_at timestamptz`, `is_deleted boolean default false`) + indeksler (`entry_date desc`, `person_key`, `updated_at`).
- `public.monthly_summaries` (`month_key text primary key`, `summary_text text`, `model_used text`, `generated_at timestamptz`).
- RLS açık + `anon` ve `authenticated` rolleri için okuma/yazma politikaları.

Python veya geçici script ile kullanıcı tarafından paylaşılan pooler bağlantısı üzerinden SQL'i uygula (şifre/URI asla repo dosyasına yazılmaz!), tabloların oluşturulduğunu ve PostgREST API'nin `sb_publishable_...` anahtarıyla `GET /rest/v1/ledger_entries` döndüğünü doğrula.

- [ ] **Step 2: SQLite, Sync ve Evren AI için başarısız testleri yaz**

- `test/local_db_service_test.dart` (`sqflite_common_ffi` + in-memory DB): CRUD, soft delete, pending listesi, summary cache.
- `test/supabase_sync_service_test.dart` (`http.MockClient`): pending kayıtları Supabase'e POST/upsert eder, uzaktaki daha yeni kayıtları çeker; 500/SocketException durumunda çökmez ve `pending` durumu korunur.
- `test/evren_summary_service_test.dart` (`http.MockClient`): `gemma-4-31b` 200 yanıtı → özet döner; ilk model hata verirse `auto` modeline düşer; ikisi de başarısızsa yerel deterministik Türkçe özet üretir (`modelUsed: 'local'`).

- [ ] **Step 3: Testlerin başarısız olduğunu doğrula**

Run: `flutter test test/local_db_service_test.dart test/supabase_sync_service_test.dart test/evren_summary_service_test.dart`
Expected: FAIL.

- [ ] **Step 4: `local_db_service.dart`, `supabase_sync_service.dart` ve `evren_summary_service.dart` dosyalarını yaz**

- [ ] **Step 5: Testleri çalıştır ve commit et**

Run: `flutter test test/local_db_service_test.dart test/supabase_sync_service_test.dart test/evren_summary_service_test.dart`
Expected: PASS.

```bash
git add supabase/schema.sql lib/services/local_db_service.dart lib/services/supabase_sync_service.dart lib/services/evren_summary_service.dart test/local_db_service_test.dart test/supabase_sync_service_test.dart test/evren_summary_service_test.dart
git commit -m "feat: add SQLite persistence, Supabase sync, and Evren AI monthly summary service"
```

---

### Task 5: Ses Servisi, Controller ve Babanın Kullanacağı Arayüz Ekranları

**Files:**
- Create: `lib/services/voice_service.dart`
- Create: `lib/state/ledger_controller.dart`
- Create: `lib/ui/widgets/entry_tile.dart`
- Create: `lib/ui/widgets/voice_record_sheet.dart`
- Create: `lib/ui/widgets/entry_confirm_sheet.dart`
- Create: `lib/ui/screens/ledger_screen.dart`
- Create: `lib/ui/screens/people_screen.dart`
- Create: `lib/ui/screens/summary_screen.dart`
- Create: `lib/ui/home_shell.dart`
- Modify: `lib/main.dart`
- Modify: `test/widget_test.dart`

**Interfaces:**
- Consumes: `AppConfig`, `AppTheme`, `LedgerEntry`, `PersonBalance`, `MonthlySummary`, `TurkishParser`, `BalanceCalculator`, `LocalDbService`, `SupabaseSyncService`, `EvrenSummaryService`.
- Produces: Çalışır tam Flutter UI (`SesliDefterApp`).

- [ ] **Step 1: `voice_service.dart` ve `ledger_controller.dart` yaz**

- `VoiceService`: `speech_to_text` (`tr_TR` locale, otomatik en uygun Türkçe locale seçimi, 30sn listenFor, 4sn pauseFor, hata yönetimi) + `flutter_tts` (`tr-TR`, `setSpeechRate(0.46)` anlaşılır hız, `speak`, `stop`). Soyut arayüz (`VoiceEngine`) ile widget testlerinde mocklanabilir.
- `LedgerController` (`ChangeNotifier`):
  - `loadInitial()` → yerel SQLite'tan yükle, ardından arka planda `syncNow()`.
  - `addEntry(...)`, `updateEntry(...)`, `deleteEntry(id)` → önce yerel SQLite + UI anında güncellenir, sonra sessiz arka plan sync.
  - `selectMonth(monthKey)`, `loadOrGenerateSummary({bool forceRefresh = false})`.
  - `knownPeople` listesi (ayrıştırıcıya verilir).

- [ ] **Step 2: UI Widget'larını ve 3 Ana Ekranı yaz**

1. **`entry_tile.dart`:** Büyük okunaklı kart; solda renkli ikon/rozet, ortada kişi + açıklama + saat/tarih, sağda büyük `tabularFigures` tutar; dokununca düzenleme/silme açılır.
2. **`voice_record_sheet.dart`:** Kocaman nabız atan mikrofon animasyonu, canlı konuşulan metin kutusu, **"Tamam / Kayda Geç"** ve **"İptal"** tuşları.
3. **`entry_confirm_sheet.dart`:** 4 büyük renkli tür hapı (*Aldım*, *Verdim*, *Alacağım Var*, *Borcum Var*), kişi metin kutusu + mevcut kişilerden hızlı seçim çipleri, kocaman tutar girişi (`₺`), not kutusu, yeşil **KAYDET** (`56dp+`) ve **Tekrar Söyle** butonu. Tutar `<= 0` ise nazik uyarı gösterir, kaydetmez.
4. **`ledger_screen.dart` (Defter):**
   - Üst başlık: `Sesli Defter` + ay seçici okları (`< Aralık 2026 >`) + sakin bulut senkronizasyon durumu ikonu (tıklayınca manuel eşitleme).
   - 3 büyük özet kutusu: **Gelen (Aldım)**, **Giden (Verdim)**, **Bekleyen Alacak**.
   - Gün gün gruplanmış kayıt listesi (boşken babaya 2 örnek cümle gösteren sıcak yönlendirme kartı: *"Mehmet'e bugün çalıştım 6 bin TL alacak var"*).
   - Alt kısımda sabit, başparmak hizasında kocaman **Söyle, Kaydedeyim** mikrofon butonu (`72dp`) + yanında **Elle Yaz** butonu.
5. **`people_screen.dart` (Kişiler):**
   - Her kişi için kart: İsim + sağda büyük kalan alacak/borç rozeti.
   - Kişiye dokununca açılan detay sayfası/sheet'i: Kişinin tüm geçmişi + üstte tek dokunuşla **"Tahsilat Ekle"** (kalan alacak tutarı hazır dolu) veya **"Ödeme Yap"** (kalan borç tutarı hazır dolu) butonları.
6. **`summary_screen.dart` (Aylık Özet):**
   - Ay seçici + o ayın 4 sade istatistiği (Aldım, Verdim, Net Kasa, Yeni Alacaklar).
   - **Evren AI Aylık Özet Kartı:** Büyük, ferah puntolu sade Türkçe rapor + altta büyük **"Sesli Dinle / Durdur"** (`flutter_tts`) ve **"Özeti Yenile"** butonları.
7. **`home_shell.dart` ve `main.dart`:** 3 sekmeli büyük etiketli alt navigasyon çubuğu (`Defter`, `Kişiler`, `Aylık Özet`), Türkçe tarih formatı (`initializeDateFormatting('tr_TR')`).

- [ ] **Step 3: Widget testlerini yaz ve tüm test paketini çalıştır (`test/widget_test.dart`)**

Test senaryoları:
- Uygulama açılır, 3 sekme (`Defter`, `Kişiler`, `Aylık Özet`) ve büyük `Söyle, Kaydedeyim` butonu görünür.
- `Elle Yaz` ile `Mehmet`, `Alacağım Var`, `6000` kaydedilir → Defter'de `6.000 ₺` ve Kişiler sekmesinde `Mehmet` / `6.000 ₺ Alacak` görünür.
- Tutar boş bırakıldığında onay kartı kaydetmez ve uyarı gösterir.
- Aylık Özet sekmesine geçilip özet üretildiğinde özet metni ve `Sesli Dinle` butonu görünür.

Run: `flutter analyze` ve `flutter test`
Expected: 0 analiz uyarısı/hatası, tüm testler PASS.

- [ ] **Step 4: Commit et**

```bash
git add -A
git commit -m "feat: implement voice service, ledger controller, and accessible UI screens"
```

---

### Task 6: GitHub Repo, Secrets, GitHub Actions Release APK & Canlı Doğrulama

**Files:**
- Create: `.github/workflows/build-apk.yml`
- Create: `README.md` (kurulum, kullanım, APK indirme rehberi — hiçbir gizli anahtar içermez)

**Interfaces:**
- Consumes: Tam test edilmiş Flutter projesi + kullanıcı tarafından sağlanan gizli anahtarlar (yalnızca `gh secret set` ile GitHub Secrets'a gönderilir).
- Produces: GitHub reposu (`mynode32/sesli-defter`) + GitHub Releases üzerinde doğrudan indirilebilir `sesli-defter-v1.0.0.apk`.

- [ ] **Step 1: `.github/workflows/build-apk.yml` ve `README.md` oluştur**

Workflow adımları:
1. `actions/checkout@v4`
2. `actions/setup-java@v4` (temurin, Java 17)
3. `subosito/flutter-action@v2` (stable)
4. `flutter pub get`
5. `flutter analyze`
6. `flutter test`
7. `flutter build apk --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=... --dart-define=EVREN_API_BASE_URL=https://evren-llmapi.ssyz.org.tr/v1 --dart-define=EVREN_API_KEY=... --dart-define=EVREN_MODEL=gemma-4-31b`
8. Release APK'yı `sesli-defter-v1.0.0.apk` olarak yeniden adlandır ve `softprops/action-gh-release@v2` (veya `gh release create`) ile GitHub Release'a yükle + artifact olarak da ekle.

- [ ] **Step 2: GitHub reposunu oluştur, secret'ları tanımla ve push et**

```powershell
git add .github/workflows/build-apk.yml README.md
git commit -m "ci: add GitHub Actions workflow for tested release APK builds"
gh repo create mynode32/sesli-defter --public --source=. --remote=origin --push
```
*(Gizli anahtarları `gh secret set` ile ayarla, ardından `v1.0.0` tag'i veya `workflow_dispatch` ile APK derlemesini tetikle.)*

- [ ] **Step 3: Canlı workflow ve Release APK doğrulaması**

- `gh run watch` ile build'in yeşil bittiğini doğrula.
- `gh release view v1.0.0` ile APK asset'inin ve doğrudan indirme URL'sinin hazır olduğunu teyit et.
- Kullanıcıya doğrudan APK indirme linkini ve repo linkini teslim et.
