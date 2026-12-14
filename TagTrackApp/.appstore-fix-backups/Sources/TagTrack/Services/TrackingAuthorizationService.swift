import AppTrackingTransparency
import GoogleMobileAds

/// AdMob, kişiselleştirilmiş reklamlar için IDFA'yı kullanabildiğinden (App Store'un
/// "tracking" tanımına girer), reklam SDK'sı yalnızca ATT izin diyaloğu kullanıcıya
/// gösterilip yanıtlandıktan (veya durum zaten belirlenmiş olduktan) SONRA başlatılır.
/// Bu sıralama, "ATT izni herhangi bir izleme başlamadan önce gösterilmelidir"
/// kuralını garanti eder.
@MainActor
enum TrackingAuthorizationService {
    private static var didStartAds = false
    /// `requestAndStartAdsIfNeeded()` iki ayrı yerden tetiklenir (ContentView.onAppear ve
    /// scenePhase == .active); ATT diyaloğunun kendisi de bir scenePhase geçişine yol
    /// açabildiğinden, kullanıcı henüz yanıt vermemişken (.notDetermined) ikinci bir
    /// tetiklemenin requestTrackingAuthorization'ı tekrar çağırmasını (ve zaten ekranda olan
    /// diyaloğu bozmasını/diyaloğun hiç görünmemesini) önlemek için bu bayrak kullanılır.
    private static var isRequestingAuthorization = false

    static func requestAndStartAdsIfNeeded() {
        guard !didStartAds, !isRequestingAuthorization else { return }

        guard #available(iOS 14, *) else {
            startAds()
            return
        }

        switch ATTrackingManager.trackingAuthorizationStatus {
        case .notDetermined:
            isRequestingAuthorization = true
            ATTrackingManager.requestTrackingAuthorization { _ in
                Task { @MainActor in
                    isRequestingAuthorization = false
                    startAds()
                }
            }
        default:
            startAds()
        }
    }

    private static func startAds() {
        guard !didStartAds else { return }
        didStartAds = true
        GADMobileAds.sharedInstance().start { _ in
            Task { @MainActor in
                AdService.shared.preloadAll()
            }
        }
    }
}
