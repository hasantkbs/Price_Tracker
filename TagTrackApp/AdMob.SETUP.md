# AdMob Production Kurulumu

## Durum (güncel)

| Ayar | Debug | Release |
|------|-------|---------|
| `GAD_APP_ID` | Google test | **Production** `ca-app-pub-2093076492549135~7958038767` |
| `GAD_BANNER_UNIT_ID` | Google test | **Production** `ca-app-pub-2093076492549135/6030032358` |
| `GAD_REWARDED_UNIT_ID` | Google test | **Production** `ca-app-pub-2093076492549135/7676110347` |
| `GAD_INTERSTITIAL_UNIT_ID` | Google test | **Production** `ca-app-pub-2093076492549135/7205337054` |

Production App ID, Banner, Rewarded ve Interstitial birimleri `project.yml` ve `TagTrack.xcodeproj` içinde Release yapılandırmasına işlendi. Debug yapılandırması yalnızca Google örnek test ID'lerini kullanır.

## 1. AdMob konsolu

1. https://admob.google.com → Uygulama ekle (veya mevcut uygulama)
2. Platform: iOS, Bundle ID: `com.tagtrack.app`
3. Reklam birimleri:
   - Banner — oluşturuldu (`6030032358`)
   - Rewarded — oluşturuldu (`7676110347`)
   - Interstitial — oluşturuldu (`7205337054`)

## 2. Xcode build settings

`TagTrack` target → Build Settings → arama: `GAD_`

Release için güncel production değerleri:

| Ayar | Production değer |
|------|------------------|
| `GAD_APP_ID` | `ca-app-pub-2093076492549135~7958038767` |
| `GAD_BANNER_UNIT_ID` | `ca-app-pub-2093076492549135/6030032358` |
| `GAD_REWARDED_UNIT_ID` | `ca-app-pub-2093076492549135/7676110347` |
| `GAD_INTERSTITIAL_UNIT_ID` | `ca-app-pub-2093076492549135/7205337054` |

## 3. Doğrulama

Archive (Release) aldıktan sonra üretilen uygulama `Info.plist` içinde:

- `GADApplicationIdentifier` → production App ID
- `GADBannerAdUnitID` / `GADRewardedAdUnitID` → production birim ID'leri
- `GADInterstitialAdUnitID` → production interstitial (test ID kalmamalı)

```bash
xcodebuild -project TagTrack.xcodeproj -scheme TagTrack \
  -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```
