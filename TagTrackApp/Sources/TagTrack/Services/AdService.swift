import Foundation
import GoogleMobileAds
import UIKit

@MainActor
class AdService: NSObject, ObservableObject {
    static let shared = AdService()

    private enum TestAdUnitID {
        static let publisherPrefix = "3940256099942544"
        static let banner       = "ca-app-pub-3940256099942544/2934735716"
        static let rewarded     = "ca-app-pub-3940256099942544/1712485313"
        static let interstitial = "ca-app-pub-3940256099942544/4411468910"
    }

    private var isTestingMode: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// Release'te henüz production interstitial yoksa Google test birimi yüklenmesin.
    private var interstitialAdsEnabled: Bool {
        if isTestingMode { return false }
        return !AdUnitID.interstitial.contains(TestAdUnitID.publisherPrefix)
    }

    enum AdUnitID {
        static var banner: String { resolvedPlistID("GADBannerAdUnitID", fallback: TestAdUnitID.banner) }
        static var rewarded: String { resolvedPlistID("GADRewardedAdUnitID", fallback: TestAdUnitID.rewarded) }
        static var interstitial: String { resolvedPlistID("GADInterstitialAdUnitID", fallback: TestAdUnitID.interstitial) }

        private static func resolvedPlistID(_ key: String, fallback: String) -> String {
            let value = Bundle.main.object(forInfoDictionaryKey: key) as? String
            guard let value, !value.isEmpty, !value.hasPrefix("$(") else { return fallback }
            return value
        }
    }

    @Published var rewardedAdReady     = false
    @Published var interstitialAdReady = false
    /// GADMobileAds.start() tamamlanana kadar (yani ATT kararı verilene kadar) false kalır.
    /// BannerAdView bu bayrağı bekleyerek ATT diyaloğundan önce reklam isteği atılmasını önler.
    @Published private(set) var isSDKReady = false

    private var rewardedAd:     GADRewardedAd?
    private var interstitialAd: GADInterstitialAd?

    private var openCount: Int {
        get { UserDefaults.standard.integer(forKey: "adOpenCount") }
        set { UserDefaults.standard.set(newValue, forKey: "adOpenCount") }
    }

    private let interstitialEvery = 4

    override private init() {
        super.init()
    }

    var bannerAdUnitID: String {
        isTestingMode ? TestAdUnitID.banner : AdUnitID.banner
    }

    func preloadAll() {
        // Premium kullanıcılar için hiçbir reklam isteği atılmaz (banner/interstitial/
        // rewarded). isSDKReady false kalır: BannerAdView yükleme yapmaz; ProductsView
        // zaten Premium'da BannerAdView'ı görünüm ağacından tamamen çıkarır.
        //
        // Not: Bu kontrol, açılışta StoreKit entitlement kontrolü (refreshEntitlements)
        // henüz tamamlanmadan preloadAll() çağrılırsa isPremium hâlâ varsayılan false
        // olabileceğinden kusursuz değildir — Premium bir kullanıcı için nadiren tek bir
        // reklam isteği yine de atılabilir. Bu yarış durumu, refreshEntitlements
        // tamamlandığında çağrılan disableAdsForPremium() ile anında temizlenir (aşağıya
        // bakın); hiçbir reklam SUNULMAZ. StoreKit'in ağ turu tamamlanana kadar reklam
        // SDK başlatmasını bloke etmek, ücretsiz kullanıcıların açılışta reklam
        // doluluğunu gecikmeye uğratırdı — bu yüzden bilinçli olarak tercih edilmedi.
        guard !PremiumStoreService.shared.isPremium else { return }
        isSDKReady = true
        loadRewarded()
        if interstitialAdsEnabled { loadInterstitial() }
    }

    /// `PremiumStoreService.refreshEntitlements()` doğrulanmış bir Premium bulduğunda
    /// çağrılır (satın alma, geri yükleme ya da açılıştaki entitlement kontrolü sonrası).
    /// Önbellekte bekleyen reklam nesnelerini atar; bu olmadan, satın alma anında zaten
    /// yüklenmiş bir rewarded/interstitial reklam Premium aktivasyonundan SONRA hâlâ
    /// sunulabilirdi.
    func disableAdsForPremium() {
        rewardedAd = nil
        rewardedAdReady = false
        interstitialAd = nil
        interstitialAdReady = false
    }

    private func loadRewarded() {
        // UMP consent henüz reklam isteğine izin vermiyorsa hiçbir istek atılmaz. Bu üç
        // çağrı yolunun TEK, yetkili kontrol noktasıdır: preloadAll() (zaten startAds()
        // üzerinden canRequestAds'i kontrol etmiş olsa da), showRewarded()'ın "reklam hazır
        // değil" dalı (ÖNCEDEN bu kontrol OLMADAN doğrudan çağırıyordu — consent olmadan
        // gerçek bir ağ isteği atılabiliyordu) ve sunumdan sonraki otomatik yeniden yükleme.
        guard ConsentService.shared.canRequestAds else { return }

        GADRewardedAd.load(
            withAdUnitID: AdUnitID.rewarded,
            request: GADRequest()
        ) { [weak self] ad, _ in
            guard let self else { return }
            Task { @MainActor in
                self.rewardedAd = ad
                self.rewardedAdReady = ad != nil
            }
        }
    }

    func showRewarded(
        from viewController: UIViewController,
        onRewarded: @escaping () -> Void,
        onSkipped:  @escaping () -> Void
    ) {
        // Savunma amaçlı ikinci kontrol: çağıran taraf (ör. ProductsView) zaten Premium'u
        // kendi tarafında kontrol ediyor, ama bu servis kendi başına da Premium bir
        // kullanıcıya reklam sunmamalı — satın alma, bu ekran açıkken tamamlanmış olabilir.
        guard !PremiumStoreService.shared.isPremium else {
            onRewarded()
            return
        }

        guard let ad = rewardedAd else {
            // loadRewarded() artık kendi içinde canRequestAds kontrolü yapıyor (yukarıya
            // bakın) — consent yoksa bu çağrı hiçbir ağ isteği atmadan no-op olur.
            onRewarded()
            loadRewarded()
            return
        }

        // Ekranda zaten bir modal (sheet/alert) varsa üstüne reklam sunmaya çalışmak
        // çakışan sunuma yol açar; reklamı atlayıp akışı sürdür.
        guard viewController.presentedViewController == nil else {
            onSkipped()
            return
        }

        rewardedAd = nil
        rewardedAdReady = false

        ad.present(fromRootViewController: viewController) {
            DispatchQueue.main.async { onRewarded() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.loadRewarded()
        }
    }

    private func loadInterstitial() {
        guard interstitialAdsEnabled else { return }
        GADInterstitialAd.load(
            withAdUnitID: AdUnitID.interstitial,
            request: GADRequest()
        ) { [weak self] ad, _ in
            guard let self else { return }
            Task { @MainActor in
                self.interstitialAd = ad
                self.interstitialAdReady = ad != nil
            }
        }
    }

    func handleAppLaunch(from viewController: UIViewController) {
        guard interstitialAdsEnabled else { return }
        guard !PremiumStoreService.shared.isPremium else { return }
        openCount += 1
        guard interstitialEvery > 0,
              openCount % interstitialEvery == 0,
              let ad = interstitialAd else { return }

        // scenePhase her ön plana geçişte (ör. StoreKit satın alma sayfası kapanınca da)
        // .active olur; o an ekranda zaten bir sheet/alert (ör. Premium ekranı) açıksa
        // üstüne interstitial sunmaya çalışmak çakışan bir sunuma yol açar.
        guard viewController.presentedViewController == nil else { return }

        ad.present(fromRootViewController: viewController)
        interstitialAd = nil
        interstitialAdReady = false
        loadInterstitial()
    }
}

extension UIApplication {
    /// Reklam SDK'sının sunum için kullanacağı kök view controller.
    ///
    /// Yalnızca `isKeyWindow`'a güvenilemiyor: iPad'de modal bir sunum sırasında veya
    /// açılışın ilk anlarında hiçbir pencere key olmayabiliyor ve bu durumda nil dönüyordu
    /// (BannerAdView'ın `rootViewController`'ı nil kalıyor, banner hiç yüklenmiyordu).
    /// Önce ön plandaki aktif sahnenin key penceresi, bulunamazsa o sahnenin görünür ilk
    /// penceresi kullanılır.
    var rootViewController: UIViewController? {
        let scenes = connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .sorted { $0.activationState.presentationRank < $1.activationState.presentationRank }

        for scene in scenes {
            if let keyRoot = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController {
                return keyRoot
            }
            if let visibleRoot = scene.windows.first(where: { !$0.isHidden })?.rootViewController {
                return visibleRoot
            }
        }
        return nil
    }
}

private extension UIScene.ActivationState {
    /// Ön plandaki aktif sahne her zaman önce denensin.
    var presentationRank: Int {
        switch self {
        case .foregroundActive:   return 0
        case .foregroundInactive: return 1
        case .background:         return 2
        case .unattached:         return 3
        @unknown default:         return 4
        }
    }
}
