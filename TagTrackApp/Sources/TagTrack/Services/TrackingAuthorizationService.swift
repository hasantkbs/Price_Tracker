import AppTrackingTransparency
import GoogleMobileAds
import UIKit

/// AdMob, kişiselleştirilmiş reklamlar için IDFA'yı kullanabildiğinden (App Store'un
/// "tracking" tanımına girer), reklam SDK'sı yalnızca (sırasıyla) UMP consent bilgisi
/// güncellenip gerekiyorsa consent formu sunulduktan VE ATT izin diyaloğu kullanıcıya
/// gösterilip yanıtlandıktan (veya durum zaten belirlenmiş olduktan) SONRA başlatılır.
/// Bu sıralama hem "ATT izni herhangi bir izleme başlamadan önce gösterilmelidir" hem de
/// Google'ın "reklam istemeden önce UMP consent durumu kontrol edilmelidir" kurallarını
/// aynı anda garanti eder.
@MainActor
enum TrackingAuthorizationService {
    /// Kullanıcı arayüzünde gösterilecek, AppTrackingTransparency'e bağımlı olmayan durum.
    enum Choice: Equatable {
        case notDetermined
        case authorized
        case denied
        case restricted
    }

    private static var didStartAds = false
    private static var isRequestingAuthorization = false
    private static var didBecomeActiveObserver: NSObjectProtocol?

    /// `requestAndStartAdsIfNeeded()`'in UMP consent + ATT zincirinin TAMAMI sürerken `true`
    /// olur. `isRequestingAuthorization`'dan farkı: o yalnızca `ATTrackingManager` çağrısını
    /// kapsar, bu ise UMP adımlarını (consent güncellemesi + form sunumu) da kapsayarak
    /// `requestAndStartAdsIfNeeded()`'in ikinci bir çağrısının (ör. `ContentView.onAppear` ile
    /// `scenePhase == .active` neredeyse aynı anda tetiklenirse) UMP güncellemesini veya ATT
    /// isteğini TEKRAR başlatmasını engeller. `didStartAds` korumasını DEĞİŞTİRMEZ, ona ek bir
    /// koruma katmanıdır.
    private static var isProcessingStartupFlow = false

    static var choice: Choice {
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .authorized:    return .authorized
        case .denied:        return .denied
        case .restricted:    return .restricted
        case .notDetermined: return .notDetermined
        @unknown default:    return .notDetermined
        }
    }

    /// Uygulama açılışında çağrılır (ContentView.onAppear ve scenePhase == .active).
    ///
    /// Sıra: UMP consent bilgi güncellemesi → (gerekiyorsa) UMP consent formu → ATT izni
    /// (zaten karara bağlanmışsa tekrar sorulmaz) → yalnızca
    /// `ConsentService.shared.canRequestAds == true` ise reklam SDK'sı başlatılır.
    static func requestAndStartAdsIfNeeded() {
        guard !didStartAds, !isProcessingStartupFlow else { return }

        // UMP consent formu da, ATT diyaloğu da yalnızca uygulama ön planda ve `.active`
        // iken gösterilebilir. Aktif değilsek zinciri hiç BAŞLATMIYORUZ — isteği harcamak
        // yerine bir sonraki aktifleşmeyi bekliyoruz (iPad'de Split View / Slide Over /
        // Stage Manager ya da odaklanmamış sahnede açılış senaryoları için önemli; Apple'ın
        // "iPadOS'ta ATT izin isteğini bulamadık" bulgusunun uygulama tarafındaki en olası
        // nedeni buydu).
        guard UIApplication.shared.applicationState == .active else {
            observeDidBecomeActive()
            return
        }

        isProcessingStartupFlow = true
        Task { @MainActor in
            defer { isProcessingStartupFlow = false }

            // 1-2) UMP: önce consent bilgisini güncelle, ardından gerekiyorsa formu sun.
            // İkisi de `ConsentService` içinde kendi join mekanizmasıyla korunuyor — bu dosya
            // tarafında ek bir eşzamanlılık önlemi gerekmez, yalnızca sırayla await ediyoruz.
            await ConsentService.shared.requestConsentInfoUpdate()
            await ConsentService.shared.loadAndPresentFormIfRequired()

            // UMP adımları (özellikle form sunumu, kullanıcı yanıtlayana kadar) zaman alabilir;
            // bu süre zarfında uygulama arka plana düşmüş olabilir. ATT diyaloğu arka planda
            // gösterilemeyeceğinden burada DEVAM ETMİYORUZ — bir sonraki aktifleşmeyi bekleyip
            // zinciri BAŞTAN deniyoruz (UMP'nin kendi API'si zaten gereksiz tekrarları
            // engelliyor: consent zaten alınmışsa form tekrar gösterilmez).
            guard UIApplication.shared.applicationState == .active else {
                observeDidBecomeActive()
                return
            }

            // 3) ATT: mevcut `performRequest()`/`startAds()` akışı DEĞİŞTİRİLMEDEN, yalnızca
            // async olarak beklenebilir hale getirildi.
            await requestAttAuthorizationIfNeeded()
        }
    }

    /// `requestAndStartAdsIfNeeded()`'in UMP adımlarından sonra ATT'yi (gerekiyorsa) isteyip
    /// ardından `startAds()`'i tetikleyen async sarmalayıcı. Mevcut `performRequest()` —
    /// dolayısıyla onun `startAds()` çağrısı ve `didStartAds` koruması — DEĞİŞTİRİLMEDİ.
    private static func requestAttAuthorizationIfNeeded() async {
        guard choice == .notDetermined else {
            // Karar zaten verilmiş — ATT diyaloğu TEKRAR gösterilmez. `startAds()` kendi
            // `canRequestAds` kontrolünü yapacağından doğrudan çağırmak güvenli.
            startAds()
            return
        }

        guard !isRequestingAuthorization else { return }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            performRequest {
                continuation.resume()
            }
        }
    }

    /// Ayarlar ekranındaki "Kişiselleştirilmiş Reklamlar" satırından, kullanıcı dokunuşuyla
    /// çağrılır. Durum henüz belirlenmemişse sistem ATT diyaloğunu gösterir; belirlenmişse
    /// iOS diyaloğu bir daha göstermeyeceği için kullanıcı sistem Ayarlar'ına yönlendirilir.
    ///
    /// Bu izni TEKRAR TEKRAR İSTEMEZ: `.notDetermined` dışındaki hiçbir durumda
    /// `requestTrackingAuthorization` çağrılmaz.
    /// - Parameter onDecision: Kullanıcı diyaloğu yanıtladıktan sonra ana aktörde çağrılır
    ///   (arayüzün gösterilen durumu tazelemesi için). Sistem Ayarlar'a yönlendirme
    ///   durumunda çağrılmaz; o senaryoyu `scenePhase == .active` tazeler.
    static func presentTrackingChoice(onDecision: (() -> Void)? = nil) {
        guard choice == .notDetermined else {
            openSystemSettings()
            return
        }
        guard !isRequestingAuthorization else { return }
        performRequest(onDecision: onDecision)
    }

    private static func performRequest(onDecision: (() -> Void)? = nil) {
        isRequestingAuthorization = true
        ATTrackingManager.requestTrackingAuthorization { _ in
            Task { @MainActor in
                isRequestingAuthorization = false
                // İzin verilsin ya da verilmesin reklamlar başlar (startAds() kendi
                // canRequestAds kontrolünü yapar); izin yoksa AdMob IDFA'sız (kişiselleştirilmemiş)
                // reklam sunar. İzin reddedildiğinde uygulamanın hiçbir işlevi kısıtlanmaz.
                startAds()
                onDecision?()
            }
        }
    }

    private static func observeDidBecomeActive() {
        guard didBecomeActiveObserver == nil else { return }
        didBecomeActiveObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                stopObservingDidBecomeActive()
                requestAndStartAdsIfNeeded()
            }
        }
    }

    private static func stopObservingDidBecomeActive() {
        guard let token = didBecomeActiveObserver else { return }
        NotificationCenter.default.removeObserver(token)
        didBecomeActiveObserver = nil
    }

    private static func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString),
              UIApplication.shared.canOpenURL(url) else { return }
        UIApplication.shared.open(url)
    }

    private static func startAds() {
        guard !didStartAds else { return }

        // UMP consent durumu reklam isteğine henüz izin vermiyorsa SDK BAŞLATILMAZ.
        // `didStartAds` `false` kalır — bir sonraki tetiklemede (ör. kullanıcı Ayarlar'daki
        // Gizlilik Seçenekleri'nden kararını değiştirdiğinde, ya da bir sonraki
        // `scenePhase == .active` geçişinde `requestAndStartAdsIfNeeded()` yeniden çalışıp UMP
        // durumunu tazelediğinde) yeniden denenebilir. Hata durumunda da bu kontrol aynen
        // geçerlidir: `ConsentService`, bir UMP hatasında `canRequestAds`'i asla elle `true`
        // yapmaz; burada da onun üstüne çıkılmaz.
        guard ConsentService.shared.canRequestAds else { return }

        didStartAds = true
        stopObservingDidBecomeActive()
        GADMobileAds.sharedInstance().start { _ in
            Task { @MainActor in
                AdService.shared.preloadAll()
            }
        }
    }
}
