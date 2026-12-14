# TagTrack — App Store Yeniden Gönderim Adımları

Bu dosya, Apple'ın 23 Haziran 2026 tarihli reddi (Submission ID `bdee925b-73b5-46fb-b979-c615092a0b1d`, build 1.0 (3)) sonrası yapılması gerekenleri sırayla listeler.

## Apple'ın 3 Reddetme Nedeni ve Durumu

| # | Guideline | Sorun | Durum |
|---|-----------|-------|-------|
| 1 | 2.1(a) Performance | Ürün linki eklerken uygulama yanıt vermiyordu (iPad Air 11" M3 / iPhone 17 Pro Max, iOS/iPadOS 26.5) | ✅ Kod düzeltildi (aşağıda) — **cihazda test edilmeli** |
| 2 | 2.1(b) Performance | "Premium" IAP ürünü incelemeye gönderilmemiş | ⏳ Manuel adım — App Store Connect'te yapılmalı |
| 3 | 1.5 Safety | Support URL çalışmıyordu (yanlışlıkla gizlilik politikası linki girilmişti, o da 404 veriyordu) | ✅ Yeni URL hazır: `https://privacy.algorixstudio.com` — **App Store Connect'te girilmeli** |

---

## 1. Kod tarafında yapılanlar (bu oturumda tamamlandı)

- `WebScraperService.fetchPrice` artık uçtan uca **30 saniyelik kesin bir zaman aşımı** ile sarmalanıyor. Önceden sadece ağ isteğinin kendisinde 25sn timeout vardı; HTML ayrıştırma adımlarının (regex) süresi sınırsızdı. Sayfa çok büyükse veya bağlantı asılı kalırsa "Fiyat çekiliyor" döngüsü artık sonsuza kadar takılı kalamaz, kullanıcıya hata mesajı gösterilir.
- `AddProductView`'da yazarken tetiklenen otomatik fiyat çekme (`autoFetchIfNeeded`) her tuş vuruşunda yeni bir ağ isteği başlatabiliyordu ama öncekini iptal etmiyordu — üst üste yığılan isteklerden kaynaklı olası kilitlenme riski giderildi (`fetchTask?.cancel()` eklendi).
- Debug ve Release build'leri (`xcodebuild ... build`) başarıyla derlendi, doğrulandı.

**Önemli:** Bu düzeltmeler statik analizle yapılan, makul ama **kesin kanıtlanmamış** bir kök neden tahminine dayanıyor. Yeniden göndermeden önce mutlaka gerçek bir cihazda (mümkünse iPhone/iPad, iOS 26.x) "Ürün Ekle" akışını uçtan uca test edin — birkaç farklı e-ticaret linki deneyin (Amazon, Trendyol, hızlı yazıp linki değiştirme senaryosu dahil).

## 2. Ayar tutarsızlıkları (bu oturumda düzeltildi)

- Bundle ID: `com.tagtrack.app` olarak teyit edildi, eski `com.algorix.pricetracker` referansları metadata dosyalarından temizlendi.
- Development Team ID: `BZ5K397LAJ` olarak teyit edildi, `project.pbxproj`'daki hatalı `U9Q5A2QGPJ` değeri düzeltildi.
- AdMob production reklam birimleri (banner/interstitial/rewarded) gerçek ID'lerle güncellendi.
- Build numarası `1` → `4` yapıldı (Apple aynı build numarasıyla ikinci bir yükleme kabul etmez, son reddedilen build 3'tü).

## 3. Şimdi yapmanız gerekenler

### A. Xcode'da Archive ve Yükleme
1. Xcode'da `TagTrackApp/TagTrack.xcodeproj` dosyasını açın.
2. Scheme: **TagTrack**, Destination: **Any iOS Device (arm64)**.
3. **Product → Archive**.
4. Organizer açıldığında **Validate App** ile önce doğrulayın (imzalama, eksik dosya vb. hataları burada yakalarsınız).
5. Sorun yoksa **Distribute App → App Store Connect → Upload**.
6. Yükleme bitince App Store Connect'te işlenmesi birkaç dakika sürebilir (TestFlight sekmesinde build'in "Processing" durumundan çıkmasını bekleyin).

### B. Support URL'yi düzeltin (Guideline 1.5)
1. App Store Connect → **Uygulamalar → TagTrack → App Information**.
2. **Support URL** alanını `https://privacy.algorixstudio.com` olarak güncelleyin.
   - Bu sayfa canlı ve çalışıyor, içinde destek/iletişim için e-posta adresi (algorixinfo@gmail.com) var — Apple'ın "kullanıcıların soru sorabileceği/destek isteyebileceği işlevsel bir sayfa" şartını karşılıyor.
3. **Privacy Policy URL** alanının da aynı adres olduğunu doğrulayın (zaten güncellemiştik).
4. Kaydedin.

### C. In-App Purchase'ı incelemeye gönderin (Guideline 2.1(b))
Bu, App Store Connect'te **elle** yapılması gereken ayrı bir adım — binary yüklemek yeterli değil.

1. App Store Connect → **Uygulamalar → TagTrack → Özellikler (Features) → In-App Purchases**.
2. "Premium" ürününüzü açın (Product ID: `com.tagtrack.app.premium`, Non-Consumable).
3. Ürün bilgilerinin eksiksiz olduğunu doğrulayın: isim, açıklama (TR/EN), fiyat kademesi.
4. **App Review Screenshot** yükleyin — bu zorunlu: Premium ekranının/satın alma diyaloğunun bir ekran görüntüsü (uygulamadan "Ayarlar → Premium" ekranını yakalayabilirsiniz).
5. **Submit for Review** / "Add to Submission" seçeneğiyle bu IAP'ı, yeni binary ile birlikte gönderilecek sürüme bağlayın.
   - Not: IAP, uygulama sürümüyle **aynı submission içinde** gönderilmelidir; ayrı ayrı gönderilirse Apple yine "eksik IAP" der.

### D. Yeni sürümü oluşturun ve gönderin
1. App Store Connect → **TagTrack → App Store** sekmesi → **+ Version or Platform** ile yeni bir sürüm girişi açın (versiyon numarası aynı `1.0.0` kalabilir, build olarak yeni yüklediğiniz `4` numaralı build'i seçin).
2. Sürüm notlarını gerekirse güncelleyin.
3. **Build** alanında yeni yüklenen build'i seçin.
4. Bölüm C'de hazırladığınız In-App Purchase'ın bu sürüme eklendiğini doğrulayın (sayfanın altında "In-App Purchases and Subscriptions" bölümünde görünmeli).
5. **Save** → **Add for Review** → **Submit to App Review**.

### E. Apple'ın mesajına yanıt verin (opsiyonel ama önerilir)
App Store Connect → **Resolution Center**'da, orijinal red mesajına kısa bir yanıt bırakabilirsiniz, örneğin:

> We fixed the responsiveness issue when adding a product link (added a hard timeout around price fetching so the UI can never hang indefinitely), submitted the Premium in-app purchase for review, and corrected the Support URL to a working page. Thank you for the detailed feedback.

Bu zorunlu değil ama incelemeyi yapan ekibe neyin değiştiğini gösterip süreci hızlandırabilir.

## 4. Gönderim öncesi son kontrol

- [ ] Gerçek cihazda "Ürün Ekle" akışı test edildi, donma/kasma yok
- [ ] Support URL güncellendi ve App Store Connect'te kaydedildi
- [ ] Premium IAP, App Review screenshot ile birlikte incelemeye gönderildi ve yeni sürüme eklendi
- [ ] Yeni build (4) yüklendi ve "Processing" aşamasını tamamladı
- [ ] Sürüme doğru build seçildi
- [ ] Submit to App Review yapıldı

## Bekleme Süresi
Typical: 24–48 saat. Red gelirse Resolution Center'daki mesajı okuyup aynı döngüyü tekrarlayın.
