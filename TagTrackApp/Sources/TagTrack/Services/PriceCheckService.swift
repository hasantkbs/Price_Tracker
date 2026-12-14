import Foundation

class PriceCheckService {
    static let shared = PriceCheckService()
    private init() {}

    /// Tüm ürünlerin fiyatını arka planda kontrol eder, alarm koşullarını değerlendirir.
    /// Ağ istekleri paralel yapılır, ama sonuçlar tek bir oku-değiştir-yaz döngüsünde
    /// diske yazılır — her ürün ayrı ayrı yazsaydı, eşzamanlı görevler birbirinin
    /// güncellemesini eski bir okumayla üzerine yazıp kaybedebilirdi.
    func checkAllPrices() async {
        let products = LocalStorageService.shared.loadProducts()
        let updates = await withTaskGroup(of: Product?.self) { group -> [Product] in
            for product in products {
                group.addTask { await self.fetchUpdatedProduct(for: product) }
            }
            var results: [Product] = []
            for await updated in group {
                if let updated { results.append(updated) }
            }
            return results
        }

        for updated in updates where updated.alertTriggered {
            NotificationService.shared.scheduleAlert(for: updated, currentPrice: updated.currentPrice ?? updated.targetPrice)
        }
        LocalStorageService.shared.updateProducts(updates)
    }

    /// Tek bir ürünün fiyatını kontrol edip kaydeder ve gerekirse bildirim gönderir.
    @discardableResult
    func checkPrice(for product: Product) async -> Product {
        guard let updated = await fetchUpdatedProduct(for: product) else { return product }

        if updated.alertTriggered {
            NotificationService.shared.scheduleAlert(for: updated, currentPrice: updated.currentPrice ?? updated.targetPrice)
        }
        LocalStorageService.shared.updateProduct(updated)
        return updated
    }

    /// Fiyatı ağdan çeker ve ürün modelini günceller; diske yazmaz (çağıran taraf yazar).
    private func fetchUpdatedProduct(for product: Product) async -> Product? {
        var updated = product
        do {
            let result = try await WebScraperService.shared.fetchPrice(from: product.url)
            updated.currentPrice = result.price
            updated.lastCheckedAt = Date()
            updated.lastPriceSource = result.source
            updated.currency = result.currency

            if updated.initialPrice == nil {
                updated.initialPrice = result.price
            }

            // Fiyat bir önceki kontrolle aynıysa geçmişe tekrar eklenmez —
            // aksi halde priceHistory sınırsız büyür ve her kayıtta tüm liste
            // yeniden yazılır.
            if updated.priceHistory.last?.price != result.price {
                updated.priceHistory.append(PriceHistoryEntry(price: result.price, source: result.source))
            }

            return updated
        } catch {
            // Sessizce geç - bir sonraki kontrolde tekrar denenecek
            return nil
        }
    }
}
