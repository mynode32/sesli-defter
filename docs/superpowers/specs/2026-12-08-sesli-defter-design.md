# Sesli Defter — Tasarım Dokümanı (Spec)

**Tarih:** 2026-12-08  
**Hedef Platform:** Android (Release APK, GitHub Releases üzerinden dağıtım)  
**Hedef Kullanıcı:** Hesap kitap tutmakla uğraşmak istemeyen, günlük gelir/gider ve alacak/vereceklerini tek dokunuşla Türkçe sesli söyleyip kaydetmek isteyen kullanıcı (baba için sade, büyük puntolu, göz yormayan arayüz).

---

## 1. Kapsam ve Temel İlkeler

- **Tek dokunuşla kayıt:** Ana ekranda başparmak hizasında büyük bir mikrofon tuşu. Konuş → otomatik ayrıştır → büyük onay kartında tek bakışta doğrula → **KAYDET**.
- **Dört net işlem türü:**
  1. `income` (**Aldım** — Gelen para / Tahsilat, yeşil)
  2. `expense` (**Verdim** — Giden para / Harcama, kırmızı)
  3. `receivable` (**Alacağım Var** — Yapılan iş / Hak ediş / Veresiye alacak, kehribar/turuncu)
  4. `payable` (**Borcum Var** — Vereceğim / Borç, mor/lacivert)
- **Kişi bazlı hesap takibi:** Bir kişiye alacak yazılıp (örn. *"Mehmet'e bugün çalıştım 6 bin TL alacak var"* → `+6.000 ₺` alacak) sonradan o kişiden tahsilat yapıldığında (örn. *"Mehmet'ten 2 bin TL aldım"*) kişinin kalan alacağı otomatik `4.000 ₺` olarak güncellenir.
- **Offline-first + Supabase bulut yedekleme:** Her işlem anında telefonun yerel SQLite veritabanına yazılır (şantiyede/internetsiz ortamda sıfır kesinti). İnternet olduğunda arka planda Supabase PostgreSQL'e senkronize edilir.
- **Evren AI Aylık Özet + Sesli Dinle:** Seçili ayın işlemleri Evren LLM API (`https://evren-llmapi.ssyz.org.tr/v1`, model: `gemma-4-31b`, fallback: `auto`) üzerinden babaya hitap eden 4–5 cümlelik sade Türkçe özet haline getirilir, önbelleğe alınır ve istenirse telefonun Türkçe TTS motoruyla sesli okutulur. İnternet yoksa yerel kural tabanlı özet devreye girer.
- **Sıfır gizli anahtar sızıntısı:** Supabase URL/Publishable Key ve Evren API Key asla kaynak kodda yer almaz; `--dart-define` aracılığıyla GitHub Actions Secrets'tan derleme anında enjekte edilir.

---

## 2. Mimari ve Modül Sınırları

Flutter (Dart) tek kod tabanı, net ayrılmış 4 katman:

```text
lib/
├── main.dart
├── config/
│   └── app_config.dart             # --dart-define üzerinden env okuma (Supabase + Evren)
├── models/
│   ├── ledger_entry.dart           # İşlem veri modeli (id, type, amount, person, note, transcript, tarih, sync)
│   ├── person_balance.dart         # Kişi bazlı özet (toplam alacak, tahsilat, borç, net bakiye)
│   └── monthly_summary.dart        # Aylık AI özet modeli (month_key, summary_text, generated_at)
├── services/
│   ├── turkish_parser.dart         # Saf Dart yerel Türkçe sesli cümle ayrıştırıcı (UI/DB bağımsız)
│   ├── balance_calculator.dart     # Saf Dart aylık kasa ve kişi bakiye hesaplayıcı
│   ├── local_db_service.dart       # SQLite (sqflite) kalıcı yerel depolama + sync kuyruğu
│   ├── supabase_sync_service.dart  # Supabase REST/client çift yönlü senkronizasyon
│   ├── voice_service.dart          # speech_to_text (tr_TR) + flutter_tts (tr-TR) sarmalayıcı
│   └── evren_summary_service.dart  # Evren LLM API aylık özet üretici + offline yedek özet
├── state/
│   └── ledger_controller.dart      # ChangeNotifier uygulama durumu (işlemler, kişiler, özet, sync)
├── theme/
│   └── app_theme.dart              # Sıcak krem palet, yüksek kontrast, büyük okunaklı tipografi
└── ui/
    ├── home_shell.dart             # 3 sekmeli alt navigasyon (Defter, Kişiler, Aylık Özet)
    ├── screens/
    │   ├── ledger_screen.dart      # Ana ekran: aylık 3 özet kutusu, gün gruplu liste, büyük mikrofon
    │   ├── people_screen.dart      # Kişiler listesi + kişi detay bottom sheet / ekranı
    │   └── summary_screen.dart     # Ay seçici, özet kartları, Evren AI rapor, Sesli Dinle
    └── widgets/
        ├── voice_record_sheet.dart # Canlı dinleme animasyonu + metin önizleme
        ├── entry_confirm_sheet.dart# Büyük onay/düzenleme kartı (4 tür hapı, kişi, tutar, not)
        └── entry_tile.dart         # Tek işlem satırı (renkli rozet, büyük tutar, silme/düzenleme)
```

Her servisin tek bir sorumluluğu vardır; `turkish_parser.dart` ve `balance_calculator.dart` saf Dart olduğu için Flutter motoru veya ağ gerektirmeden hızlıca birim testine tabi tutulur.

---

## 3. Türkçe Sesli Cümle Ayrıştırıcı (`turkish_parser.dart`)

Girdi: Ham Türkçe ses metni (ör. *"Mehmet'e bugün çalıştım 6 bin TL alacak var"*).  
Çıktı: `ParsedEntry(type, amount, personName, note, rawTranscript, confidence)`.

### 3.1. Tutar Çıkarımı
- Sayısal ifadeler: `6000`, `6.000`, `6,000`, `450,50`, `6 bin`, `1,5 bin`, `1 buçuk bin`, `2 buçuk milyon` (eski alışkanlık değil TL bazlı: `bin` = ×1000, `yüz` = ×100).
- Yazıyla sayılar: `bir`..`dokuz`, `on`..`doksan`, `yüz`, `bin`, `buçuk` kombinasyonları (ör. *"üç bin beş yüz lira"* → `3500`, *"iki yüz elli tl"* → `250`, *"bir buçuk bin"* → `1500`).
- Para birimi temizliği: `tl`, `lira`, `türk lirası`, `₺` tutardan sonra/önce gelebilir.

### 3.2. İşlem Türü Tespiti (Öncelik Sırasıyla)
1. **Alacağım Var (`receivable`):** `alacağım var`, `alacak var`, `alacağım`, `alacak`, `çalıştım` (tutarla birlikte ve `aldım` yoksa), `hak ediş`, `yaz` / `borç yaz` (kişiye).
2. **Borcum Var (`payable`):** `borcum var`, `vereceğim var`, `vereceğim`, `borçlandım`, `borcum`.
3. **Verdim / Gider (`expense`):** `verdim`, `ödedim`, `harcadım`, `masraf`, `gider`, `aldım` + malzeme/eşya bağlamı (örn. `boya aldım`, `mazot aldım`, `malzeme aldım`, `nalburdan ... aldım`, `marketten ... aldım` — yani kişiden para tahsil etme değil, bir şey satın alma).
4. **Aldım / Gelir (`income`):** `aldım` (para/kişiden tahsilat bağlamı, örn. `Mehmet'ten 2 bin aldım`, `yevmiye aldım`, `para aldım`), `tahsil ettim`, `geldi`, `kazandım`, `ödeme aldım`, `verdi` (ör. `Mehmet 2 bin verdi`).
5. **Belirsizse varsayılan:** Kullanıcıya onay kartında en yakın tahmin seçili gelir, tek dokunuşla 4 tür arasında değiştirilebilir.

### 3.3. Kişi Adı Çıkarımı
- Türkçe yönelme/ayrılma ekli özel isimler: `Mehmet'e`, `Mehmete`, `Mehmet'ten`, `Mehmetten`, `Ali'ye`, `Aliye`, `Hasan abiye`, `Nalbur Hasan'a`.
- Ekler (`'e`, `'a`, `'ye`, `'ya`, `'ten`, `'tan`, `'den`, `'dan`, `e`, `a` + opsiyonel `abi`, `usta`, `bey`, `hanım`) temizlenip ilk harfi büyük normalize isim üretilir (ör. `Mehmet`, `Hasan Abi`).
- Bilinen kişi adları varsa (mevcut defterdeki kişiler) fuzzy/küçük harf eşleşmesiyle aynı kişi adı korunur ki *"Mehmet"* ve *"mehmet"* iki ayrı kişi olmasın.

### 3.4. Onay ve Düzeltme Akışı
- Ses kaydı bitince `entry_confirm_sheet.dart` açılır:
  - Üstte ham duyulan cümle küçük italik alıntı olarak görünür.
  - 4 büyük renkli tür butonu (Aldım / Verdim / Alacağım Var / Borcum Var).
  - Kişi alanı (isteğe bağlı, mevcut kişilerden hızlı seçim çipleriyle).
  - Büyük tutar girişi (`₺`).
  - Kısa not alanı (otomatik doldurulmuş, düzenlenebilir).
  - Altta geniş yeşil **KAYDET** ve ikincil **Tekrar Söyle** butonu.

---

## 4. Kişi Bakiyesi ve Aylık Kasa Hesaplama (`balance_calculator.dart`)

### Aylık Kasa Özeti (Seçili Ay)
- **Gelen (`totalIncome`):** O ay içindeki `income` kayıtlarının toplamı.
- **Giden (`totalExpense`):** O ay içindeki `expense` kayıtlarının toplamı.
- **Net Kasa (`netCash`):** `totalIncome - totalExpense`.
- **Toplam Bekleyen Alacak (`openReceivables`):** Tüm zamanlarda kişi bazlı kalan pozitif alacakların toplamı (veya isimsiz `receivable` kayıtları dahil).

### Kişi Bazlı Hesap (`person_balance.dart`)
Her kişi (`person_key = normalize(person_name)`) için tüm aktif kayıtları üzerinden:
- `receivable` → Kişinin bize olan borcunu artırır (`+tutar`).
- `income` (o kişiyle ilişkili tahsilat) → Kişinin bize olan alacağını düşürür (`-tutar` alacak kapatma; eğer alacağı yoksa veya fazlasıysa sadece tahsilat geçmişinde görünür, bekleyen alacak `0` altına düşmez; ayrıca toplam tahsilat ayrı gösterilir).
- `payable` → Bizim o kişiye borcumuzu artırır (`+tutar`).
- `expense` (o kişiye yapılan ödeme) → Bizim o kişiye borcumuzu düşürür (`-tutar` borç kapatma).
- **Kişi Kartında Gösterim:**
  - `Kalan Alacak > 0` → Turuncu rozet: `4.000 ₺ Alacak`
  - `Kalan Borç > 0` → Mor rozet: `1.500 ₺ Borç`
  - İkisi de 0 → Yeşil/gri rozet: `Hesap Kapalı` (toplam işlem hacmi alt satırda görünür)
- **Kişi Detayında Hızlı Aksiyon:** Alacağı olan kişinin ekranında tek dokunuşla **"Tahsilat Ekle"** (kalan tutar hazır dolu `income` onay kartını açar), borcu olan kişide **"Ödeme Yap"** (`expense` kartını açar).

---

## 5. Veritabanı Şeması (SQLite + Supabase PostgreSQL)

Her iki tarafta uyumlu, UUID birincil anahtarlı ve `updated_at` + soft-delete (`is_deleted`) tabanlı şema:

### Tablo 1: `ledger_entries`
| Sütun | Tür | Açıklama |
|---|---|---|
| `id` | `uuid` (PK) | Uygulamada üretilen UUID v4 |
| `type` | `text` | `'income' \| 'expense' \| 'receivable' \| 'payable'` |
| `amount` | `numeric(12,2)` | Pozitif TL tutarı |
| `person_name` | `text` (nullable) | Görünen kişi/yer adı (ör. `Mehmet`) |
| `person_key` | `text` (nullable) | Türkçe küçük harf normalize anahtar (ör. `mehmet`) |
| `note` | `text` | Kısa açıklama (ör. `Bugün çalıştım`) |
| `raw_transcript` | `text` (nullable) | Ham ses metni |
| `entry_date` | `timestamptz` | İşlem tarihi (varsayılan kayıt anı) |
| `created_at` | `timestamptz` | Oluşturulma zamanı |
| `updated_at` | `timestamptz` | Son güncelleme (çakışma çözümü: son yazan kazanır) |
| `is_deleted` | `boolean` | Soft delete bayrağı (varsayılan `false`) |

*(Yerel SQLite tablosunda ek olarak `sync_status` (`pending` | `synced`) sütunu bulunur.)*

### Tablo 2: `monthly_summaries`
| Sütun | Tür | Açıklama |
|---|---|---|
| `month_key` | `text` (PK) | `YYYY-MM` (ör. `2026-12`) |
| `summary_text` | `text` | Evren AI tarafından üretilen Türkçe özet |
| `model_used` | `text` | Kullanılan model (ör. `gemma-4-31b` veya `local`) |
| `generated_at` | `timestamptz` | Üretilme zamanı |

### Erişim Politikası (RLS)
- Baba şifre/giriş ekranıyla uğraşmasın diye uygulama açılır açılmaz doğrudan kullanıma hazırdır (kişisel tek defter).
- Supabase üzerinde `ledger_entries` ve `monthly_summaries` tablolarında RLS etkinleştirilir ve uygulamanın publishable (`anon`) anahtarı için okuma/yazma politikaları tanımlanır.

### Senkronizasyon ve Hata Yönetimi
- Kayıt/düzenleme/silme önce SQLite'a `sync_status = 'pending'` ile yazılır → kullanıcı anında sonucu görür.
- Arka planda `supabase_sync_service`:
  1. Tüm `pending` kayıtları Supabase'e `upsert` eder, başarılı olanları `synced` yapar.
  2. Supabase'ten güncel kayıtları çekip `updated_at` daha yeniyse yerel SQLite'ı günceller.
- İnternet yoksa veya Supabase geçici uyku modundaysa hata pop-up'ı ile babayı rahatsız etmez; üstte küçük, sakin bir bulut ikonu (`Bekleyen yedek var`) gösterir, bağlantı gelince otomatik tamamlar.

---

## 6. Evren AI Aylık Özet Tasarımı

- **Endpoint:** `POST https://evren-llmapi.ssyz.org.tr/v1/chat/completions` (OpenAI uyumlu)
- **Model:** Birincil `gemma-4-31b`, yedek `auto`.
- **İstek İçeriği:** Seçili ayın özet rakamları (toplam gelir, toplam gider, net kasa, yeni alacaklar, kişi bazlı bekleyen alacaklar) + o ayın en önemli kayıt listesi.
- **Sistem İstemi:** Babaya hitap eden, teknik terimsiz, samimi, net, 4–5 cümlelik Türkçe muhasebe özeti; rakamları net yazar, en çok çalışılan kişiyi ve tahsil bekleyen alacakları hatırlatır.
- **Önbellek & Maliyet Kontrolü:** Üretilen özet hem SQLite'a hem Supabase `monthly_summaries` tablosuna kaydedilir; aynı ay tekrar açıldığında API çağrısı yapılmaz, sadece kullanıcı **"Özeti Yenile"** tuşuna basarsa yeniden üretilir.
- **Sesli Dinle (TTS):** Özet kartının altında büyük **"Sesli Dinle / Durdur"** butonu (`flutter_tts`, `tr-TR` dili, anlaşılır okuma hızı).
- **Offline Yedek:** İnternet veya API erişilemezse yerel deterministik Türkçe özet şablonu anında üretilir.

---

## 7. Görsel Tasarım ve Erişilebilirlik

- **Renk Paleti:**
  - Arka plan: `#FAF8F5` (sıcak kırık beyaz)
  - Kart yüzeyi: `#FFFFFF` (ince `#EAE4DC` kenarlık, hafif gölge)
  - Ana metin: `#1C1917` (koyu kömür, yüksek kontrast)
  - İkincil metin: `#57534E`
  - Vurgu / Mikrofon: `#1B5E20` (derin güven veren yeşil) / dinlerken `#D97706` (sıcak kehribar nabız animasyonu)
  - İşlem renkleri: Aldım `#15803D`, Verdim `#B91C1C`, Alacağım Var `#C2410C`, Borcum Var `#6D28D9`
- **Tipografi & Dokunma Hedefleri:**
  - Tutarlar büyük ve net (`tabularFigures`), en az 18–26 sp.
  - Tüm ana butonlar en az `56dp` yükseklikte; ana mikrofon butonu `72dp` yuvarlak/hap yüksekliğinde.
  - Karmaşık grafikler, küçük ikonlar, ayar kalabalığı yok.

---

## 8. Test ve APK Teslimat Stratejisi

- **Otomatik Testler (`flutter test`):**
  - `test/turkish_parser_test.dart`: 20+ gerçekçi Türkçe esnaf/usta cümlesi (ör. *"Mehmet'e bugün çalıştım 6 bin TL alacak var"*, *"Mehmet'ten 2 bin aldım"*, *"Nalburdan 450 liraya boya aldım"*, *"iki yüz elli lira mazot"*, *"Hasan'a 1 buçuk bin borcum var"*).
  - `test/balance_calculator_test.dart`: Aylık toplamlar, kişi bazlı alacak-tahsilat düşümü, sıfır altı koruma, silinmiş kayıt hariç tutma.
  - `test/widget_test.dart`: Ana ekran render, onay kartı akışı ve manuel kayıt testi.
- **Canlı Altyapı Doğrulaması:**
  - Supabase PostgreSQL üzerinde `ledger_entries` ve `monthly_summaries` tablolarının ve RLS politikalarının kurulumu + okuma/yazma doğrulaması.
  - Evren AI API ile örnek bir aylık özet çağrısının canlı doğrulaması.
- **GitHub + APK Derleme:**
  - `mynode32/sesli-defter` GitHub reposu oluşturulur.
  - Gizli anahtarlar (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `EVREN_API_KEY`) GitHub Actions Secrets olarak tanımlanır.
  - `.github/workflows/build-apk.yml` workflow'u `flutter test`, `flutter analyze`, `flutter build apk --release --dart-define=...` adımlarını çalıştırır ve oluşan `sesli-defter-v1.0.0.apk` dosyasını **GitHub Releases**'a yükler.
  - Kullanıcıya doğrudan APK indirme linki teslim edilir.
