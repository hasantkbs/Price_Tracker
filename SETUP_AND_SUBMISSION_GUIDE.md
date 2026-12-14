# TagTrack - Yapılandırma ve Gönderim Rehberi

## 🎯 Yapılan İyileştirmeler

### iOS Tarafı

#### 1. **Reklamlar - Test/Production Ayrımı**

`AdService.swift` dosyasında `#if DEBUG` makrosu eklendi:

```swift
private var isTestingMode: Bool {
    #if DEBUG
    return true
    #else
    return false
    #endif
}
```

**Etki:**
- ✅ DEBUG build'de: Reklam Unit ID'leri test tanımlayıcılarına ayarlanır
- ✅ RELEASE build'de: Production ID'lerini kullanır (Info.plist'ten)
- ✅ Simulator ve device testlerinde reklam gösterilmez

#### 2. **Dil Seçenekleri**

Geliştirilmiş `LocalizationExtensions.swift`:

```swift
// Sistem dilini otomatik algıla
func detectSystemLanguage() -> Language {
    let deviceLanguages = Locale.preferredLanguages.first ?? "en"
    return deviceLanguages.hasPrefix("tr") ? .turkish : .english
}
```

**Özellikler:**
- 🇹🇷 Türkçe ve 🇬🇧 İngilizce desteği
- 🔄 Sistem dili otomatik tespit
- 👤 Kullanıcı seçimi kaydedilir
- 🌐 Tüm view'lar dinamik localization destekler

#### 3. **Build Yapılandırması**

Yeni `BuildConfiguration.xcconfig` dosyası:

```xcconfig
DEBUG_AD_ENABLED = NO          # Debug'da reklam kapalı
RELEASE_AD_ENABLED = YES       # Release'de reklam açık
DEBUG_API_HOST = http://localhost:8001
RELEASE_API_HOST = https://api.tagtrack.com
```

**Kullanım (Xcode):**
1. Project Settings → Build Settings → Configurations
2. "User-Defined" → BuildConfiguration.xcconfig import et
3. Scheme'e göre otomatik uygulanır

---

### Python Backend Tarafı

#### 1. **Fiyat Sanity Kontrolleri Geliştirildi**

`tracker.py` optimizasyonları:

```python
# Makul fiyat aralığı
MIN_REASONABLE_PRICE = 0.1
MAX_REASONABLE_PRICE = 10_000_000.0

def _is_sane(price: float, initial_price: float | None) -> bool:
    if price <= 0:
        return False
    if price < MIN_REASONABLE_PRICE or price > MAX_REASONABLE_PRICE:
        return False
    # ... ratio check
```

**Kontroller:**
- ✅ Negatif fiyatlar reddedilir
- ✅ 0.1 TL altı reddedilir (çöp veri)
- ✅ 10M TL üstü reddedilir (hata)
- ✅ İlk fiyata oransal karşılaştırma

#### 2. **Strateji Seçim Algoritması**

İyileştirilmiş `_pick_best()` fonksiyonu:

```python
# Adım 1: Sanity check (makul fiyat?)
sane = {k: v for k, v in results.items() if _is_sane(v, initial_price)}

# Adım 2: Konsistensi kontrol (%15 tolerans)
avg = sum(values) / len(values)
consistent = {k: v for k, v in sane.items() if abs(v - avg) / avg < 0.15}

# Adım 3: Öncelik sırası
for key in ["selector", "json_ld", "meta_tags", "microdata", "class_search", "general"]:
    if key in consistent: return consistent[key], key
```

**Strateji Önceliği:**
1. 🎯 **selector** - Kalibrasyonda kaydedilen CSS seçici
2. 📋 **json_ld** - JSON-LD structured data (en güvenilir)
3. 🏷️ **meta_tags** - OG, Twitter, product meta etiketleri
4. 🔗 **microdata** - Schema.org itemprop
5. 🎨 **class_search** - HTML class'ında "price" geçen
6. 📝 **general** - Son çare: tüm kısa metinleri tara

#### 3. **Test ve Validasyon**

Yeni `price_optimizer.py`:

```bash
python price_optimizer.py
```

**Test Senaryoları:**
- Sanity check testleri
- Strateji seçim validasyonu
- Site türlerine göre performans analizi

---

## 📦 App Store Gönderim Adımları

### 1. **Hazırlık**

```bash
# Repoyu temizle
git status
git add .
git commit -m "feat: Add test/production separation and price algorithm improvements"

# Version'u güncelle
xcrun agvtool new-marketing-version 1.0.0
xcrun agvtool new-version -all 1
```

### 2. **Build Oluştur (Release)**

```bash
# Archive oluştur
xcodebuild \
  -scheme TagTrack \
  -configuration Release \
  -archivePath ./TagTrack.xcarchive \
  archive

# Validate
xcodebuild \
  -archivePath ./TagTrack.xcarchive \
  -exportOptionsPlist ExportOptions.plist \
  -exportArchive
```

### 3. **App Store Connect'e Yükle**

```bash
# Xcode Organizer:
# 1. Window → Organizer
# 2. Archives → TagTrack → Distribute App
# 3. App Store Connect → Upload
```

### 4. **Metadata Güncellemeleri**

App Store Connect'te:

- ✅ Screenshots (Türkçe ve İngilizce)
- ✅ Description (ekran görüntüsü açıklamaları)
- ✅ Privacy Policy linki
- ✅ Support URL
- ✅ Terms of Service linki

### 5. **IAP Ayarları**

```
Product ID: com.algorix.pricetracker.premium
Type: Non-Consumable
Price: Tier 5 (~49 TL)
Description: "Reklamsız ve sınırsız ürün takibi"
```

---

## 🧪 Test Checklist

### Lokal Testler

- [ ] DEBUG build'de reklam yok
- [ ] RELEASE build'de test ad'ları çalışıyor
- [ ] Dil değiştirme (Türkçe ↔ İngilizce) çalışıyor
- [ ] Sistem dili Türkçe → app Türkçe başlıyor
- [ ] Sistem dili İngilizce → app İngilizce başlıyor

### Price Tracker Testleri

```bash
# Test run
python -m pytest test_tracker.py -v

# Fiyat algoritması testleri
python price_optimizer.py

# API testleri
curl -X GET http://localhost:8001/health
curl -X POST http://localhost:8001/products \
  -H "Content-Type: application/json" \
  -d '{"url": "...", "price_text": "1.299,99 TL", "target_price": 1000}'
```

### TestFlight Testleri

1. App Store Connect → TestFlight
2. Internal Testers ekle
3. Build upload
4. Minimum 7-10 gün test et

**Test Senaryoları:**
- Ürün ekleme
- Fiyat çekme (farklı siteler)
- Bildirimler
- Premium satın alma (sandbox)
- Dil değiştirme
- Veri silme

---

## 🔐 Gizlilik ve Uyum (Compliance)

### Data Privacy

`Info.plist` izinleri:

```xml
<key>NSUserNotificationsUsageDescription</key>
<string>Takip ettiğiniz ürünlerin fiyatı düştüğünde bildirim almak için izin gerekiyor.</string>

<key>NSUserTrackingUsageDescription</key>
<string>Size uygun reklamlar gösterebilmek için cihaz tanımlayıcısına erişim izni gerekiyor.</string>
```

### Privacy Policy Gereksinimleri

Kontrol listesi:
- [ ] Veri toplama açık
- [ ] Reklam providers belirtilmiş (Google AdMob)
- [ ] Yerel depolama açıklanmış
- [ ] Kullanıcı hakkı (silme, ihraç) açıklanmış
- [ ] KVKK/GDPR uyumlu (Türkiye + EU)

---

## 📝 Dosya Özeti

### Yeni Dosyalar
- `BuildConfiguration.xcconfig` - Xcode build ayarları
- `LocalizationExtensions.swift` - Gelişmiş dil yönetimi
- `price_optimizer.py` - Fiyat algoritması testleri
- `APPSTORE_SUBMISSION_CHECKLIST.md` - Gönderim kontrol listesi
- Bu rehber dosyası

### Değiştirilmiş Dosyalar
- `AdService.swift` - DEBUG/RELEASE ayrımı
- `tracker.py` - İyileştirilmiş sanity kontrolleri
- `LanguageManager.swift` - Sistem dili tespiti (opsiyonel)

---

## 🚀 Sonraki Adımlar

1. ✅ **Testleri Çalıştır**
   ```bash
   python price_optimizer.py
   ```

2. ✅ **Xcode'da Build**
   - Product → Build for Testing
   - Hata varsa düzelt

3. ✅ **TestFlight'a Gönder**
   - Internal test first
   - Kritik testleri yap

4. ✅ **App Store'a Gönder**
   - Metadata kontrol
   - Screenshots hazır mı?
   - APPSTORE_SUBMISSION_CHECKLIST.md'yi uyguınızı kontrol et

5. ✅ **Review Bekle**
   - Typical: 24-48 saat
   - Reddedilirse: feedback geri geç

---

## 📞 Kaynaklar

- [App Store Connect](https://appstoreconnect.apple.com)
- [Apple Developer Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [TagTrack Privacy Policy](https://privacy.algorixstudio.com)
- [Google AdMob](https://admob.google.com/)

---

**Son Güncelleme:** 2026-06-22
**Versiyon:** 1.0.0
**Status:** App Store Gönderimi Hazır ✓
