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
        purchaseError = nil
        defer { isLoadingProducts = false }

        do {
            let products = try await StoreKit.Product.products(for: [Self.productID])
            premiumProduct = products.first
            if premiumProduct == nil {
                // Sunucudan yanıt geldi ama eşleşen ürün yok — App Store Connect'te
                // ürün henüz onaylanmamış/yapılandırılmamış olabilir. Sessizce
                // kaybolmak yerine kullanıcıya bunu bildir.
                purchaseError = "Premium Not Configured".localized()
            }
        } catch {
            premiumProduct = nil
            purchaseError = storeErrorMessage(for: error)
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
                let transaction = try checkVerified(verification)
                await transaction.finish()
                await refreshEntitlements()
            case .userCancelled:
                break
            case .pending:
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
        var hasPremium = false
        for await result in StoreKit.Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result) else { continue }
            if transaction.productID == Self.productID, transaction.revocationDate == nil {
                hasPremium = true
            }
        }
        isPremium = hasPremium
        UserDefaults.standard.set(hasPremium, forKey: "isPremium")
    }

    private func listenForTransactions() -> Task<Void, Never> {
        Task {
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
