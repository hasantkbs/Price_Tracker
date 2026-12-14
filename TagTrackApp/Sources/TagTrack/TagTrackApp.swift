import SwiftUI

@main
struct TagTrackApp: App {
    @State private var showSplash = true
    @Environment(\.scenePhase) private var scenePhase

    init() {
        BackgroundPriceCheckService.shared.register()
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if showSplash {
                    SplashView()
                        .transition(.opacity)
                } else {
                    ContentView()
                        .transition(.opacity)
                        .onAppear {
                            // scenePhase .active'e güvenmek yerine burada tetikleniyor:
                            // .onChange(of: scenePhase) soğuk başlatmada ilk .active
                            // geçişini bazı iOS sürümlerinde/cihazlarda kaçırabiliyor
                            // (Apple review'da ATT diyaloğu hiç görünmedi şikayeti buydu).
                            // onAppear, gerçek UI görünür olduğunda güvenilir şekilde ateşlenir.
                            TrackingAuthorizationService.requestAndStartAdsIfNeeded()
                        }
                }
            }
            .animation(.easeInOut(duration: 0.45), value: showSplash)
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                    showSplash = false
                }
            }
            .task {
                await PremiumStoreService.shared.loadProducts()
            }
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:
                TrackingAuthorizationService.requestAndStartAdsIfNeeded()
                BackgroundPriceCheckService.shared.scheduleNextCheck()
                Task { await PriceCheckService.shared.checkAllPrices() }
                if let vc = UIApplication.shared.rootViewController {
                    AdService.shared.handleAppLaunch(from: vc)
                }
            default:
                break
            }
        }
    }
}
