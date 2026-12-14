#!/bin/bash

# TagTrack - App Store Account Setup
# Bu script Xcode hesabını ve provisioning profile'lerini kurulumu otomatikleştirir

set -e

TEAM_ID="BZ5K397LAJ"
BUNDLE_ID="com.tagtrack.app"
APP_NAME="TagTrack"

echo "🔧 TagTrack - App Store Account Setup"
echo "======================================"
echo ""

# 1. Apple Account Kontrol
echo "1️⃣  Apple Account kontrol ediliyor..."
ACCOUNTS=$(defaults read com.apple.dt.Xcode IDESourceTreeDisplayNames 2>/dev/null || echo "")

if [ -z "$ACCOUNTS" ]; then
    echo "❌ Xcode'da hesap bulunamadı!"
    echo ""
    echo "Lütfen Xcode açarak hesabı ekle:"
    echo "  Xcode → Preferences (⌘,)"
    echo "  → Accounts tab"
    echo "  → + butonuna tıkla"
    echo "  → Apple ID'ni gir"
    echo "  → 2FA kodu onayla"
    echo ""
    exit 1
fi

echo "✓ Hesap var"
echo ""

# 2. Certificate Kontrol
echo "2️⃣  Apple Development Certificate kontrol ediliyor..."
CERTS=$(security find-identity -v -p codesigning | grep "Apple Development" | grep "$TEAM_ID" || echo "")

if [ -z "$CERTS" ]; then
    echo "⚠️  Certificate bulunamadı!"
    echo ""
    echo "Lütfen indir:"
    echo "  Xcode → Preferences (⌘,)"
    echo "  → Accounts tab → Manage Certificates"
    echo "  → Download All"
    echo ""
    exit 1
fi

echo "✓ Certificate var"
echo "$CERTS" | head -1
echo ""

# 3. Provisioning Profile Kontrol
echo "3️⃣  Provisioning Profile kontrol ediliyor..."
mkdir -p ~/Library/MobileDevice/Provisioning\ Profiles

PROFILES=$(ls ~/Library/MobileDevice/Provisioning\ Profiles/ 2>/dev/null | wc -l)

if [ "$PROFILES" -eq 0 ]; then
    echo "❌ Provisioning profile'leri eksik!"
    echo ""
    echo "App Store Connect'te Profile oluştur:"
    echo "  https://appstoreconnect.apple.com"
    echo "  → Certificates, Identifiers & Profiles"
    echo "  → Provisioning Profiles → +"
    echo "  → iOS App Development"
    echo "  → App ID: $BUNDLE_ID seç"
    echo "  → Certificate: Apple Development ($TEAM_ID) seç"
    echo "  → Profile name: $APP_NAME Development"
    echo "  → Download (.mobileprovision)"
    echo "  → Xcode'a sürükle veya double-click"
    echo ""
    echo "YA DA otomatik indir:"
    echo "  Xcode → Preferences → Accounts"
    echo "  → Manage Certificates → Download All"
    echo ""
    exit 1
fi

echo "✓ $PROFILES provisioning profile(s) bulundu"
echo ""

# 4. xcodebuild'i test et
echo "4️⃣  Xcode build ayarları kontrol ediliyor..."
xcodebuild -showBuildSettings -scheme TagTrack 2>/dev/null | grep -E "DEVELOPMENT_TEAM|PROVISIONING_PROFILE" | head -5

echo ""
echo "✅ Setup kontrol tamamlandı!"
echo ""
echo "📝 Sonraki adımlar:"
echo "1. App Store Connect'te app oluştur: https://appstoreconnect.apple.com"
echo "2. Bundle ID: $BUNDLE_ID (eşleşmeli)"
echo "3. Provisioning Profile indir ve Xcode'a ekle"
echo "4. Archive dene: Xcode → Product → Archive"
echo ""
