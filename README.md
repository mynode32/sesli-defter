# Sesli Defter

Sesli komutla çalışan, sade ve büyük puntolu kişisel hesap defteri Android uygulaması.

## Özellikler

- **Tek dokunuşla Türkçe sesli kayıt:** *"Mehmet'e bugün çalıştım 6 bin TL alacak var"*, *"Mehmet'ten 2 bin TL aldım"*, *"Nalburdan 450 liraya boya aldım"* gibi cümleleri anında ayrıştırır ve onay kartında gösterir.
- **4 net işlem türü:** Aldım (Gelir), Verdim (Gider), Alacağım Var, Borcum Var.
- **Kişiler ve otomatik bakiye:** Kişi bazlı alacak/borç kartları; tahsilat veya ödeme eklendikçe kalan tutar otomatik düşer.
- **Offline-first + Supabase bulut yedekleme:** İnternet yokken bile anında telefonun SQLite veritabanına kaydeder; bağlantı gelince Supabase PostgreSQL ile senkronize olur.
- **Evren AI Aylık Özet + Sesli Dinle:** Seçili ayın özetini sade Türkçe ile hazırlar ve telefonun sesli okuma motoruyla okur.

## Gizli Anahtarlar (GitHub Secrets)

Hiçbir API anahtarı kaynak kodda yer almaz. Release APK derlemesi için GitHub Actions Secrets içine şu değişkenler tanımlanır:

- `SUPABASE_URL`
- `SUPABASE_PUBLISHABLE_KEY`
- `EVREN_API_KEY`

## Yerel Test

```bash
flutter pub get
flutter analyze
flutter test
```
