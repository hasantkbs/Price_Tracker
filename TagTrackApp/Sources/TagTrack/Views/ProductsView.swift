import SwiftUI
import UIKit

struct ProductsView: View {
    @StateObject private var viewModel = ProductsViewModel()
    @ObservedObject private var premiumStore = PremiumStoreService.shared
    @ObservedObject private var langManager = LanguageManager.shared
    @State private var showAddProduct = false
    @State private var showProductLimitAlert = false
    @State private var showPremium = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // ── Ürün listesi ────────────────────────────────────────────
                Group {
                    if viewModel.products.isEmpty {
                        EmptyProductsView(onAdd: handleAddTapped)
                    } else {
                        productList
                    }
                }

                if !premiumStore.isPremium {
                    BannerAdView()
                        .frame(height: 50)
                        .background(Color(.systemBackground))
                }
            }
            .navigationTitle("TagTrack")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: handleAddTapped) {
                        Image(systemName: "plus")
                            .font(.title3)
                    }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    if viewModel.isLoading {
                        ProgressView().scaleEffect(0.8)
                    } else if !premiumStore.isPremium {
                        Button {
                            showPremium = true
                        } label: {
                            Image(systemName: "crown.fill")
                                .foregroundColor(.orange)
                        }
                        .accessibilityLabel("Upgrade to Premium".localized())
                        // Geri yükleme/satın alma sürerken sheet açılmasın: işlemin sonucu
                        // sheet'in sunum geçişi sırasında gelip alert ile çakışabilir.
                        .disabled(premiumStore.isPurchasing)
                    }
                }
            }
            .sheet(isPresented: $showAddProduct) {
                AddProductView { viewModel.loadProducts() }
            }
            .sheet(isPresented: $showPremium) {
                PremiumView()
            }
            .alert("Error".localized(), isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.clearError() } }
            )) {
                Button("OK".localized()) { viewModel.clearError() }
            } message: {
                Text(viewModel.errorMessage?.localized() ?? "")
            }
            .onAppear { viewModel.loadProducts() }
            .refreshable { await viewModel.checkAllPrices() }
            .alert("Product Limit".localized(), isPresented: $showProductLimitAlert) {
                Button("OK".localized(), role: .cancel) {}
            } message: {
                Text("Free Plan Limit Message %lld".localized(with: [PremiumStoreService.freeProductLimit]))
            }
        }
    }

    private func handleAddTapped() {
        guard premiumStore.canAddMoreProducts else {
            showProductLimitAlert = true
            return
        }

        if premiumStore.isPremium {
            showAddProduct = true
            return
        }

        guard let vc = UIApplication.shared.rootViewController else {
            showAddProduct = true
            return
        }
        AdService.shared.showRewarded(
            from: vc,
            onRewarded: { showAddProduct = true },
            onSkipped: { showAddProduct = true }
        )
    }

    // MARK: - Liste

    private var productList: some View {
        List {
            ForEach(viewModel.products) { product in
                NavigationLink(destination: EditProductView(product: product, viewModel: viewModel)) {
                    ProductRowView(product: product)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        viewModel.deleteProduct(id: product.id)
                    } label: {
                        Label("Delete".localized(), systemImage: "trash")
                    }
                }
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button {
                        Task { await viewModel.checkPrice(for: product) }
                    } label: {
                        Label("Check Now".localized(), systemImage: "arrow.clockwise")
                    }
                    .tint(.blue)
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

// MARK: - Boş durum

struct EmptyProductsView: View {
    let onAdd: () -> Void

    var body: some View {
        Button(action: onAdd) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 64))
                .foregroundColor(.blue)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
