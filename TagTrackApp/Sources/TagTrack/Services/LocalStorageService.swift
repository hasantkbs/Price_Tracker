import Foundation

class LocalStorageService {
    static let shared = LocalStorageService()
    private init() {}

    private let fileName = "products.json"
    // Oku-değiştir-yaz döngüsünü atomic tutar: eşzamanlı fiyat kontrolleri
    // (ör. checkAllPrices ile paralel çalışan görevler) birbirinin yazdığı
    // güncellemeyi eski bir okumayla üzerine yazıp kaybetmesin diye.
    private let lock = NSLock()

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName)
    }

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    func loadProducts() -> [Product] {
        lock.lock()
        defer { lock.unlock() }
        return loadProductsUnlocked()
    }

    func saveProducts(_ products: [Product]) {
        lock.lock()
        defer { lock.unlock() }
        saveProductsUnlocked(products)
    }

    func addProduct(_ product: Product) {
        lock.lock()
        defer { lock.unlock() }
        var products = loadProductsUnlocked()
        products.append(product)
        saveProductsUnlocked(products)
    }

    func updateProduct(_ product: Product) {
        updateProducts([product])
    }

    /// Birden fazla ürünü tek bir oku-değiştir-yaz döngüsünde kaydeder.
    /// checkAllPrices gibi paralel fiyat kontrollerinin sonuçlarını toplu
    /// uygulamak için kullanılır — her ürün için ayrı ayrı çağrılırsa oluşan
    /// kayıp güncelleme (lost update) sorununu ortadan kaldırır.
    func updateProducts(_ updatedProducts: [Product]) {
        guard !updatedProducts.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        var products = loadProductsUnlocked()
        for updated in updatedProducts {
            if let idx = products.firstIndex(where: { $0.id == updated.id }) {
                products[idx] = updated
            }
        }
        saveProductsUnlocked(products)
    }

    func deleteProduct(id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        var products = loadProductsUnlocked()
        products.removeAll { $0.id == id }
        saveProductsUnlocked(products)
    }

    func deleteAllProducts() {
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func loadProductsUnlocked() -> [Product] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? decoder.decode([Product].self, from: data)) ?? []
    }

    private func saveProductsUnlocked(_ products: [Product]) {
        guard let data = try? encoder.encode(products) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
