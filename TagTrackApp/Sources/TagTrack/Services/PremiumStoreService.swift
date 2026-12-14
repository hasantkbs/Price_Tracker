import Foundation
import StoreKit

/// StoreKit 2 — Premium (reklamsız, sınırsız ürün) satın alma ve entitlement takibi.
@MainActor
final class PremiumStoreService: ObservableObject {
    static let shared = PremiumStoreService()

    static let productID = "TagTrackPurchase"
    static let freeProductLimit = 3

    @Published private(set) var isPremium = false
    @Published private(set) var premiumProduct: StoreKit.Product?
    @Published private(set) var isLoadingProducts = false

    /// Ürün listesi yüklenemediğinde doldurulur ve SATIR İÇİ gösterilir (bkz. `PremiumView.errorState`).
    ///
    /// Yükleme hataları kasıtlı olarak `purchaseError`'dan ayrı tutuluyor: ürün yükleme hem
    /// uygulama açılışında (`TagTrackApp.task`) hem de Premium ekranının kendi `.task`'ında
    /// tetikleniyor, yani bir yükleme hatası Premium sheet'i tam sunulurken ortaya çıkabiliyor.
    /// O hata bir `.alert`'e bağlı olduğunda UIKit, sheet'in sunum geçişiyle AYNI CA
    /// transaction'ı içinde ikinci bir modal (UIAlertController) sunmaya çalışıyor ve
    /// `+[UIAlertController _alertControllerContainedInViewController:]` assertion'ı ile
    /// NSInternalInconsistencyException fırlatıp SIGABRT'a düşüyordu — App Store review'daki
    /// (0.1 build 6, iPad Air M3 / iPadOS 26.6.1) çökmenin kök nedeni buydu.
    /// Yükleme hataları artık hiçbir zaman alert olarak sunulmaz.
    @Published private(set) var loadError: String?

    /// Yalnızca KULLANICI tetiklemeli satın alma / geri yükleme hatalarını taşır. Bunlar ekran
    /// tamamen sunulduktan sonra, bir dokunuş sonucunda oluştuğu için alert olarak gösterilebilir.
    @Published var purchaseError: String?
    @Published var isPurchasing = false

    private var updatesTask: Task<Void, Never>?

    private init() {
        updatesTask = listenForTransactions()
        Task { await refreshEntitlements() }
    }

    deinit {
        updatesTask?.cancel()
    }

    var canAddMoreProducts: Bool {
        isPremium || LocalStorageService.shared.loadProducts().count < Self.freeProductLimit
    }

    var remainingFreeSlots: Int {
        max(0, Self.freeProductLimit - LocalStorageService.shared.loadProducts().count)
    }

    func loadProducts() async {
        // Aynı anda birden fazla yükleme başlatılmasını (ör. ekran tekrar tekrar
        // görünür olduğunda) önler.
        guard !isLoadingProducts else { return }
        isLoadingProducts = true
        loadError = nil
        defer { isLoadingProducts = false }

        do {
            let products = try await StoreKit.Product.products(for: [Self.productID])
            premiumProduct = products.first
            if premiumProduct == nil {
                // Sunucudan yanıt geldi ama eşleşen ürün yok — App Store Connect'te ürün
                // henüz onaylanmamış/yapılandırılmamış olabilir. Sessizce kaybolmak yerine
                // kullanıcıya satır içi bildir (alert DEĞİL — yukarıdaki açıklamaya bakın).
                loadError = "Premium Not Configured".localized()
            }
        } catch {
            premiumProduct = nil
            loadError = storeErrorMessage(for: error)
        }
    }

    func purchase() async {
        // Hızlı art arda dokunuşların (ör. çift tıklama) aynı anda birden fazla
        // product.purchase() çağrısı başlatmasını önler — StoreKit'in eşzamanlı iki
        // satın alma arayüzü sunmaya çalışması UIKit sunum çakışmasına yol açabilir.
        guard !isPurchasing else { return }
        guard let product = premiumProduct else {
            purchaseError = "Premium Not Configured".localized()
            return
        }
        isPurchasing = true
        purchaseError = nil
        defer { isPurchasing = false }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                // `.verified`/`.unverified` burada kontrol edilir — yalnızca Apple'ın
                // imzasıyla doğrulanmış bir işlem Premium'u açar (checkVerified).
                let transaction = try checkVerified(verification)
                await transaction.finish()
                await refreshEntitlements()
            case .userCancelled:
                break
            case .pending:
                // Ör. "Satın Almayı Onayla" (Ask to Buy) ile aile paylaşımı onayı
                // bekleyen satın alma. `Transaction.updates` dinleyicisi onay geldiğinde
                // otomatik olarak devreye girer; burada Premium açılmaz.
                purchaseError = "Purchase Pending".localized()
            @unknown default:
                break
            }
        } catch {
            purchaseError = storeErrorMessage(for: error)
        }
    }

    func restorePurchases() async {
        guard !isPurchasing else { return }
        isPurchasing = true
        purchaseError = nil
        defer { isPurchasing = false }

        do {
            try await AppStore.sync()
        } catch {
            // Senkronizasyon başarısız oldu (ör. çevrimdışı) — "satın alma bulunamadı"
            // ile karıştırmamak için ayrı bir hata göster.
            purchaseError = storeErrorMessage(for: error)
            return
        }

        await refreshEntitlements()
        if !isPremium {
            purchaseError = "Restore Not Found".localized()
        }
    }

    func refreshEntitlements() async {
        // Tek otoriter kaynak StoreKit'in kendisidir (`Transaction.currentEntitlements`).
        // Kasıtlı olarak hiçbir yerde UserDefaults/yerel bir Bool'a yazılıp oradan
        // okunarak kalıcı Premium erişimi VERİLMEZ — entitlement her ihtiyaç anında
        // doğrudan StoreKit'ten yeniden türetilir: açılışta (`init`), satın alma
        // sonrası, geri yükleme sonrası ve `Transaction.updates` ile gelen her
        // iptal/refund/yenileme bildiriminde bu fonksiyon yeniden çağrılır.
        //
        // `isPremium` varsayılanı `false`'tur (üstte), yani bu ilk tamamlanana kadar
        // (uygulama her açılışta kısa bir an) kullanıcı FREE olarak davranılır — asla
        // yükleme sırasında geçici olarak sınırsız erişim VERİLMEZ.
        var hasPremium = false
        for await result in StoreKit.Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result) else { continue }
            if transaction.productID == Self.productID, transaction.revocationDate == nil {
                hasPremium = true
            }
        }
        isPremium = hasPremium
        if hasPremium {
            // Satın alınmış/geri yüklenmiş/yenilenmiş Premium'da önbellekte bekleyen
            // (zaten yüklenmiş) reklamları hemen at — Premium aktivasyonundan SONRA bir
            // reklam callback'inin hâlâ sunum yapabilmesini engeller.
            AdService.shared.disableAdsForPremium()
        }
    }

    private func listenForTransactions() -> Task<Void, Never> {
        Task {
            // Apple'ın arka planda gönderdiği her güncelleme: yeni satın alma, yenileme,
            // Ask-to-Buy onayı VE iptal/refund (revocationDate dolar). Her durumda
            // entitlement StoreKit'ten yeniden okunur — refund'da `isPremium` otomatik
            // olarak `false`'a döner.
            for await result in StoreKit.Transaction.updates {
                if let transaction = try? checkVerified(result) {
                    await transaction.finish()
                    await refreshEntitlements()
                }
            }
        }
    }

    private func storeErrorMessage(for error: Error) -> String {
        if let urlError = error as? URLError, urlError.code == .notConnectedToInternet {
            return "Store Offline".localized()
        }
        if case StoreKitError.networkError = error {
            return "Store Offline".localized()
        }
        return error.localizedDescription
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw StoreError.failedVerification
        case .verified(let safe):
            return safe
        }
    }

    private enum StoreError: Error {
        case failedVerification
    }
}
