# ⚡ Hızlı Başlangıç - Imza Sorunu Çözümü

## 🚨 Durumun Özeti

```
❌ Archive başarısız: "No provisioning profiles found"
✅ Çözüm: Xcode imza ayarları yapılandırılması gerekli
```

---

## 🎯 3 DAKIKADA ÇÖZÜM

### Adım 1: Xcode'ı Aç
```
Cmd + , (Preferences aç)
  ↓
Accounts tab
  ↓
+ butonuna tıkla
  ↓
Apple ID'nizi girin
  ↓
2FA kodu onaylayın
```

**Beklenen:** Hesap yeşil durumda görülecek ✓

---

### Adım 2: Certificates İndir
```
Accounts → "Manage Certificates..."
  ↓
"Download All" butonuna tıkla
```

**Beklenen:** İndirme tamamlandı ✓

---

### Adım 3: Project Ayarları
```
TagTrackApp/TagTrack.xcodeproj aç
  ↓
TARGET: TagTrack seç
  ↓
Build Settings tab
  ↓
Arama: "signing"
  ↓
Kontroller:
  ✓ Code Sign Identity = iOS Development
  ✓ Development Team = BZ5K397LAJ
  ✓ Provisioning Profile = (otomatik)
```

---

### Adım 4: Archive Tekrar Dene
```
Xcode → Product → Archive
```

**Beklenen:** ✓ Archive oluşturuldu, Organizer'da görünüyor

**Not:** Archive/upload sırasında "Upload Symbols Failed (GoogleMobileAds / UserMessagingPlatform)" uyarısı görürseniz görmezden gelebilirsiniz — bu framework'ler Google tarafından derlenmiş hazır binary olduğu için Xcode onlara dSYM üretemiyor; upload'u engellemez.

---

## ❓ Hâlâ Sorun?

### 1. "Signing Certificate" None gösteriyorsa
```
→ Xcode kapatıp aç
→ Preferences → Accounts → hesabı sil ve ekle
→ "Download All" tekrar tıkla
```

### 2. Bundle ID hâlâ yanlış
```
→ project.yml'de bundle ID'yi kontrol et:
  PRODUCT_BUNDLE_IDENTIFIER: com.tagtrack.app

→ App Store Connect'te:
  My Apps → TagTrack → App Information → Bundle ID
  (İkisi de tam olarak eşleşmeli)
```

### 3. Hâlâ hata alıyorsan
```
→ Tüm profilleri temizle:
   rm -rf ~/Library/MobileDevice/Provisioning\ Profiles/*

→ Xcode cache temizle:
   rm -rf ~/Library/Developer/Xcode/DerivedData/*TagTrack*

→ Xcode kapatıp aç

→ Preferences → Accounts → "Download All"

→ Tekrar dene
```

---

## 📊 Şu Anda Ne Var

| İtem | Durum |
|------|-------|
| Bundle ID | ✓ `com.tagtrack.app` |
| Team ID | ✓ `BZ5K397LAJ` |
| Dokümantasyon | ✓ SIGNING_SETUP.md |

---

## ✅ Kontrol Listesi

### Xcode Ayarları
- [ ] Apple ID hesabı eklendi
- [ ] "Manage Certificates" → "Download All" tıklandı
- [ ] Xcode kapatıp açıldı
- [ ] Build Settings → Signing kontrol edildi

### Archive
- [ ] Xcode → Product → Archive çalıştırıldı
- [ ] Archive başarıyla oluşturuldu
- [ ] dSYM dosyası kontrol edildi

### App Store Connect
- [ ] Bundle ID eşleşiyor: `com.tagtrack.app`
- [ ] App oluşturuldu
- [ ] Provisioning Profile ayarlandı

---

## 🎬 Video Kılavuzu (Alternatif)

Apple'ın resmi kılavuzu:
https://developer.apple.com/help/app-store-connect/manage-signing-certificates

(5 dakikalık, Türkçe subtitle mevcut değil ama visual açıktır)

---

## 💬 Sonraki Adım

Archive başarılı olduğunda:
```bash
# 1. Validate et
open TagTrackApp/TagTrack_Fixed.xcarchive

# 2. Xcode Organizer'da:
#    Product → Build Folder → Show in Finder
#    TagTrack_Fixed.xcarchive seç
#    → Distribute App
#    → App Store Connect
#    → Upload

# 3. Hata yoksa:
#    "Upload Successful" mesajı görülecek
```

---

**Sorular? Bunları kontrol et:**

1. Apple ID doğru mu? (App Store hesabının aynısı olmalı)
2. 2FA kodu onaylandı mı?
3. Internet bağlantısı var mı?
4. Xcode güncel mi? (Xcode → Check for Updates)

---

📞 Bunlar yapıldıktan sonra hâlâ sorun olursa:
→ Bana error mesajını gönder
→ Adım adım yardımcı olacağım
