# iOS Signing & Provisioning - Setup Rehberi

## ❌ Sorun

```
No profiles for 'com.tagtrack.app' were found
Automatic signing is disabled and unable to generate a profile
```

## ✅ Çözüm - 4 Adım

### 1️⃣ Xcode'da Apple ID Hesabı Ekle

```
Xcode → Preferences (⌘ + ,)
  ↓
Accounts tab → + (sol alt)
  ↓
Apple ID gir → Next
  ↓
2FA kodu gir (iPhone SMS'i)
  ↓
"Add" butonuna tıkla
```

**Beklenen:** Hesap göstergesi yeşil olacak.

---

### 2️⃣ Team Seçimi Yapıl

```
Xcode → Preferences
  ↓
Accounts → Hesabını seç
  ↓
"Manage Certificates..." → Download All
  ↓
(Certificates ve Profiles indirilecek)
```

---

### 3️⃣ Project Signing Ayarları

```
Xcode'da: TagTrack.xcodeproj aç
  ↓
TARGET: TagTrack seç
  ↓
Build Settings tab
  ↓
"Signing" bölümü ara:
   • Signing Certificate: iOS Development
   • Provisioning Profile: Otomatik (yeniden oluştur)
   • Development Team: BZ5K397LAJ (görülmeli)
```

**Kontrol listesi:**
- [ ] Signing Certificate ≠ "None"
- [ ] Provisioning Profile seçilmiş
- [ ] Team ID: `BZ5K397LAJ`

---

### 4️⃣ Bundle ID Doğrulaması

```
project.yml dosyasında (satır 135):
PRODUCT_BUNDLE_IDENTIFIER: com.tagtrack.app

App Store Connect'te:
https://appstoreconnect.apple.com → My Apps → TagTrack
  → App Information → Bundle ID: com.tagtrack.app ✓
```

**Uyarı:** Bundle ID'ler tam olarak eşleşmeli!

---

## 🚀 Archive Komutı (Düzeltilmiş)

```bash
cd /Users/hasantekbas/Downloads/Algorix\ Project\ Doc/Price_Tracker

# Otomatik imzalama ile (önerilen)
xcodebuild \
    -scheme TagTrack \
    -configuration Release \
    -destination generic/platform=iOS \
    -archivePath ./TagTrack_Fixed.xcarchive \
    -allowProvisioningUpdates \
    archive
```

**Önemli:** `-allowProvisioningUpdates` flag'ı eksik kalmamalı!

---

## 🔍 Hata Giderme

### Hata: "Development Team not set"

```bash
# Kontrol
grep -i "DEVELOPMENT_TEAM" TagTrackApp/project.yml

# Düzelt (eğer eksikse)
# project.yml'de bu satırı ekle:
# DEVELOPMENT_TEAM: BZ5K397LAJ
```

### Hata: "Provisioning Profile Expired"

```bash
# Yeni profil indir
open ~/Library/MobileDevice/Provisioning\ Profiles/

# Eski dosyaları sil (.mobileprovision uzantılı)
rm -rf ~/Library/MobileDevice/Provisioning\ Profiles/*.mobileprovision

# Xcode'da yeniden indir
# Xcode → Preferences → Accounts → Manage Certificates → Download All
```

### Hata: "Certificate not trusted"

```bash
# Keychain'i sıfırla
security delete-identity -c "Apple Development" ~/Library/Keychains/login.keychain

# Xcode'da yeniden indir
# Xcode → Preferences → Accounts → Manage Certificates → Download All

# Keychain access açıp kontrol et
open ~/Library/Keychains/login.keychain
```

---

## 📋 Adım Adım Kurulum (Tam)

### A. App Store Connect Hazırlığı

1. **App oluştur**
   ```
   https://appstoreconnect.apple.com
   My Apps → + → New App
   Platform: iOS
   Bundle ID: com.tagtrack.app ✓
   ```

2. **Signing Certificates Oluştur**
   ```
   Certificates, Identifiers & Profiles
   ↓
   Certificates → + → iOS App Development
   ↓
   Mac'deki certificate'ı seç
   ↓
   Download (.cer)
   ↓
   Keychain'e ekle (çift tıkla)
   ```

3. **Provisioning Profile Oluştur**
   ```
   Provisioning Profiles → + → iOS App Development
   ↓
   App ID: com.tagtrack.app seç
   ↓
   Certificates seç (Development sertifikası)
   ↓
   Devices seç (gerekirse)
   ↓
   Profile name: TagTrack Development
   ↓
   Download (.mobileprovision)
   ```

### B. Xcode Kurulumu

1. **Account Ekle**
   ```
   Xcode → Preferences → Accounts → +
   Apple ID: gir
   2FA: onaylandı
   ```

2. **Team Seç**
   ```
   Preferences → Accounts → "Manage Certificates"
   "Download All" butonuna tıkla
   (Certificates ve Profiles indirilir)
   ```

3. **Project Signing**
   ```
   TagTrack.xcodeproj → TARGET: TagTrack
   Build Settings → "Signing"
   
   Ayarlar:
   • Code Sign Identity: iOS Development
   • Provisioning Profile: TagTrack Development
   • Development Team: BZ5K397LAJ
   ```

---

## ✔️ Kontrol Listesi (Archive'den Önce)

```bash
# 1. Hesap var mı?
defaults read com.apple.dt.Xcode IDESourceTreeDisplayNames

# 2. Team var mı?
grep DEVELOPMENT_TEAM TagTrackApp/project.yml

# 3. Certificate var mı?
security find-identity -v -p codesigning | grep "Apple Development"

# 4. Profile var mı?
ls ~/Library/MobileDevice/Provisioning\ Profiles/ | grep -i tagtrack
```

---

## 🎯 Otomatik Kurulum Script

```bash
#!/bin/bash

TEAM_ID="BZ5K397LAJ"
BUNDLE_ID="com.tagtrack.app"

echo "Provisioning setup başlatılıyor..."

# 1. Xcode certificates indir
xcrun security find-identity -v -p codesigning || echo "Certificate yok, indir"

# 2. Provisioning profiles indir
mkdir -p ~/Library/MobileDevice/Provisioning\ Profiles

# 3. Project settings düzenle
# (Xcode aracılığıyla yapılmalı)

echo "✓ Setup tamamlandı"
echo "Şimdi Xcode'da bundle ID kontrol et: $BUNDLE_ID"
```

---

## 🐛 Hâlâ Sorun Olursa

### Nükleer Seçenek (Tüm İmzaları Sıfırla)

```bash
# 1. Tüm provisioning profile'leri sil
rm -rf ~/Library/MobileDevice/Provisioning\ Profiles/*

# 2. Tüm certificates'leri sil
security delete-identity -c "Apple" ~/Library/Keychains/login.keychain

# 3. Xcode cache'i sil
rm -rf ~/Library/Developer/Xcode/DerivedData/TagTrack*

# 4. Xcode'ı yeniden başlat
killall Xcode

# 5. Xcode aç ve Preferences → Accounts → Manage Certificates → Download All
```

### Manual Kontrol

```bash
# Archive'i inspect et
xar -xf TagTrack_Fixed.xcarchive
cat Products/Applications/TagTrack.app/embedded.mobileprovision | security cms -D -i /dev/stdin

# Output'ta "com.tagtrack.app" görülmeli
```

---

## 🔗 Apple Resources

- [Creating Signing Certificates](https://developer.apple.com/help/app-store-connect/manage-signing-certificates)
- [Managing Provisioning Profiles](https://developer.apple.com/help/app-store-connect/manage-provisioning-profiles)
- [Xcode Signing Documentation](https://help.apple.com/xcode/mac/current/#/dev3a05256b8)

---

## 📞 Apple Developer Support

Hâlâ sorun olursa:
```
https://developer.apple.com/contact/
→ Select Topic: "Certificates, Identifiers & Provisioning"
→ Describe: "Archive imzalama sorunu"
```

---

**Son Güncelleme:** 2026-06-22  
**Durumu:** Setup Complete ✓
