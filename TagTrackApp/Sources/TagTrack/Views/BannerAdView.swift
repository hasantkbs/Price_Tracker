import SwiftUI
import GoogleMobileAds

/// Banner reklamı, ATT kararı verilip Google Mobile Ads SDK'sı başlatılana kadar
/// (bkz. TrackingAuthorizationService) istek atmaz.
struct BannerAdView: UIViewRepresentable {
    @ObservedObject private var adService = AdService.shared

    func makeUIView(context: Context) -> GADBannerView {
        let banner = GADBannerView(adSize: GADAdSizeBanner)
        banner.adUnitID = AdService.shared.bannerAdUnitID
        banner.rootViewController = UIApplication.shared.rootViewController
        return banner
    }

    func updateUIView(_ uiView: GADBannerView, context: Context) {
        guard adService.isSDKReady, !context.coordinator.hasLoaded else { return }
        context.coordinator.hasLoaded = true
        uiView.load(GADRequest())
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var hasLoaded = false
    }
}
