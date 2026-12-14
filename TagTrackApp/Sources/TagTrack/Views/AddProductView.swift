import SwiftUI
import UIKit

struct AddProductView: View {
    @Environment(\.dismiss) private var dismiss
    let onAdded: () -> Void

    @State private var urlText = ""
    @State private var name = ""
    @State private var targetPrice = ""
    @State private var enableAlert = false
    @State private var alertPrice = ""
    @State private var manualPriceText = ""

    @State private var isFetchingPrice = false
    @State private var fetchedPrice: Double?
    @State private var fetchCurrency: String?
    @State private var fetchSource: String?
    @State private var fetchError: String?
    @State private var isSaving = false
    @State private var showPasteSuggestion = false
    @State private var showPriceMismatchAlert = false
    @State private var fetchTask: Task<Void, Never>?

    private let priceMismatchThreshold = 0.15

    var body: some View {
        NavigationStack {
            Form {
                if showPasteSuggestion && urlText.isEmpty {
                    Section {
                        Button(action: usePasteboardLink) {
                            HStack {
                                Image(systemName: "doc.on.clipboard")
                                Text("Use Clipboard Link".localized())
                            }
                        }
                    }
                }

                // URL Section
                Section(
                    header: Text("Product Link".localized()),
                    footer: Text("URL Footer".localized())
                ) {
                    TextField("https://...", text: $urlText)
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .submitLabel(.done)
                        .onSubmit { fetchPriceFromURL() }

                    TextField("Product Name (Optional)".localized(), text: $name)
                }
                .task(id: urlText) {
                    await autoFetchIfNeeded(for: urlText)
                }

                // Price Fetch Section
                Section(header: Text("Current Price".localized())) {
                    if isFetchingPrice {
                        HStack {
                            ProgressView()
                                .scaleEffect(0.85)
                            Text("Fetching Price".localized())
                                .foregroundColor(.secondary)
                                .font(.subheadline)
                        }
                    } else if let price = fetchedPrice {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Currency.format(price, currency: fetchCurrency ?? Currency.fallback))
                                    .font(.headline)
                                    .foregroundColor(.green)
                            }
                            Spacer()
                            Button("Refresh".localized()) { fetchPriceFromURL() }
                                .font(.caption)
                                .foregroundColor(.blue)
                        }
                    } else {
                        Button(action: fetchPriceFromURL) {
                            HStack {
                                Image(systemName: "arrow.down.circle")
                                Text("Fetch Price".localized())
                            }
                        }
                        .disabled(urlText.trimmingCharacters(in: .whitespaces).isEmpty)

                        if let err = fetchError {
                            Text(err)
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                    }
                }

                // Confirm/Manual Price
                Section(
                    header: Text("Confirm Price".localized()),
                    footer: Text("Confirm Price Footer".localized())
                ) {
                    HStack {
                        Text("Confirm Price".localized())
                        Spacer()
                        TextField("0.00", text: $manualPriceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                }

                // Target Price
                Section(footer: Text("Target Price Footer".localized())) {
                    HStack {
                        Text("Target Price".localized())
                        Spacer()
                        TextField("0.00", text: $targetPrice)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                }

                // Alert
                Section(header: Text("Price Alarm".localized())) {
                    Toggle("Enable Alarm".localized(), isOn: $enableAlert.animation())
                    if enableAlert {
                        HStack {
                            Text("Alarm Price".localized())
                            Spacer()
                            TextField("0.00", text: $alertPrice)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 110)
                        }
                    }
                }
            }
            .navigationTitle("Add Product".localized())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel".localized()) { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Add".localized()) { save() }
                            .fontWeight(.semibold)
                            .disabled(!canSave)
                    }
                }
            }
            .onAppear {
                if urlText.isEmpty && UIPasteboard.general.hasURLs {
                    showPasteSuggestion = true
                }
            }
            .alert("Price Mismatch Title".localized(), isPresented: $showPriceMismatchAlert) {
                Button("Use Auto Price %@".localized(with: [
                    Currency.format(fetchedPrice ?? 0, currency: fetchCurrency ?? Currency.fallback)
                ])) {
                    finalizeSave(useManual: false)
                }
                Button("Use My Price %@".localized(with: [
                    Currency.format(manualPrice ?? 0, currency: fetchCurrency ?? Currency.fallback)
                ])) {
                    finalizeSave(useManual: true)
                }
                Button("Cancel".localized(), role: .cancel) {}
            } message: {
                Text("Price Mismatch Message".localized())
            }
        }
    }

    // MARK: - Logic

    private var manualPrice: Double? {
        let normalized = manualPriceText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value > 0 else { return nil }
        return value
    }

    private var canSave: Bool {
        !urlText.trimmingCharacters(in: .whitespaces).isEmpty
            && (fetchedPrice != nil || manualPrice != nil)
            && !targetPrice.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func usePasteboardLink() {
        let pasted = UIPasteboard.general.url?.absoluteString
            ?? UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let pasted, !pasted.isEmpty {
            urlText = pasted
        }
        showPasteSuggestion = false
    }

    private func fetchPriceFromURL() {
        let trimmed = urlText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }

        // Önceki (hâlâ süren) fetch'i iptal et — yazarken art arda tetiklenen
        // istekler üst üste yığılıp eski bir yanıt yenisinin üzerine yazmasın.
        fetchTask?.cancel()
        isFetchingPrice = true
        fetchError = nil
        fetchedPrice = nil

        fetchTask = Task {
            do {
                let result = try await WebScraperService.shared.fetchPrice(from: trimmed)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    fetchedPrice = result.price
                    fetchCurrency = result.currency
                    fetchSource = result.source
                    isFetchingPrice = false
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    fetchError = error.localizedDescription
                    isFetchingPrice = false
                }
            }
        }
    }

    /// URL alanı değiştikçe eski sonucu geçersiz kılar ve kullanıcı yazmayı bıraktıktan
    /// kısa bir süre sonra (geçerli bir http(s) linki ise) fiyatı otomatik çeker.
    private func autoFetchIfNeeded(for newValue: String) async {
        if fetchedPrice != nil || fetchCurrency != nil || fetchSource != nil || fetchError != nil {
            fetchedPrice = nil
            fetchCurrency = nil
            fetchSource = nil
            fetchError = nil
        }

        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isLikelyProductURL(trimmed) else { return }

        try? await Task.sleep(nanoseconds: 700_000_000)
        guard !Task.isCancelled, trimmed == urlText.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        fetchPriceFromURL()
    }

    private func isLikelyProductURL(_ text: String) -> Bool {
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, host.contains(".")
        else { return false }
        return true
    }

    private func save() {
        guard PremiumStoreService.shared.canAddMoreProducts else {
            fetchError = "Free Plan Limit Message %lld".localized(with: [PremiumStoreService.freeProductLimit])
            return
        }
        guard fetchedPrice != nil || manualPrice != nil else { return }

        // Otomatik çekilen ve kullanıcının kendi girdiği fiyat çok farklıysa
        // (örn. sayfa yanlış eşleşme yaptıysa) hangisinin kullanılacağını sor.
        if let auto = fetchedPrice, let manual = manualPrice {
            let diff = abs(auto - manual) / max(auto, manual)
            if diff > priceMismatchThreshold {
                showPriceMismatchAlert = true
                return
            }
        }
        finalizeSave(useManual: fetchedPrice == nil)
    }

    private func finalizeSave(useManual: Bool) {
        let currentPrice: Double
        let source: String
        if useManual, let manual = manualPrice {
            currentPrice = manual
            source = "manual"
        } else if let auto = fetchedPrice {
            currentPrice = auto
            source = fetchSource ?? "manual"
        } else {
            return
        }

        let targetVal = Double(targetPrice.replacingOccurrences(of: ",", with: ".")) ?? 0
        let alertVal = enableAlert
            ? Double(alertPrice.replacingOccurrences(of: ",", with: "."))
            : nil

        isSaving = true
        var product = Product(
            url: urlText.trimmingCharacters(in: .whitespaces),
            name: name.isEmpty ? nil : name,
            targetPrice: targetVal,
            currentPrice: currentPrice,
            alertPrice: alertVal,
            currency: fetchCurrency ?? Currency.fallback
        )
        let entry = PriceHistoryEntry(price: currentPrice, source: source)
        product.priceHistory.append(entry)
        product.lastCheckedAt = Date()
        product.lastPriceSource = source

        LocalStorageService.shared.addProduct(product)
        onAdded()
        dismiss()
    }
}
