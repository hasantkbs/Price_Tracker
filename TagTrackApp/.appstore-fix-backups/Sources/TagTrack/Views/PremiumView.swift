import StoreKit
import SwiftUI

/// Her zaman, herhangi bir koşula bağlı olmadan erişilebilen Premium satın alma ekranı.
/// Settings ve Products (Home) sekmelerinden açılır.
struct PremiumView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var premiumStore = PremiumStoreService.shared

    init() {
        // purchaseError paylaşılan (singleton) state olduğundan, sheet açılmadan ÖNCE
        // (ör. uygulama açılışındaki arka plan ürün yüklemesinden) zaten dolu olabilir.
        // Bu durumda ilk body render'ında .alert koşulu anında true olur ve UIKit, bu
        // sheet'in kendi sunum geçişiyle AYNI ANDA bir UIAlertController sunmaya çalışır —
        // App Store review'daki "Buy Subscription" çökmesinin kök nedeni buydu
        // (henüz pencere hiyerarşisine girmemiş bir controller üzerinde alert sunma).
        // Sheet içeriği oluşturulmadan önce hatayı temizleyerek ilk render'da alert
        // koşulunun her zaman false olmasını garanti ediyoruz.
        PremiumStoreService.shared.purchaseError = nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 56))
                    .foregroundColor(.orange)
                    .padding(.top, 32)

                Spacer(minLength: 0)

                stateContent

                Spacer(minLength: 0)

                Button("Restore Purchases".localized()) {
                    Task { await premiumStore.restorePurchases() }
                }
                .disabled(premiumStore.isPurchasing || premiumStore.isLoadingProducts)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 24)
            .navigationTitle("Premium".localized())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done".localized()) { dismiss() }
                }
            }
            .task { await premiumStore.loadProducts() }
            .alert("Premium".localized(), isPresented: Binding(
                get: { premiumStore.purchaseError != nil },
                set: { if !$0 { premiumStore.purchaseError = nil } }
            )) {
                Button("OK".localized()) { premiumStore.purchaseError = nil }
            } message: {
                Text(premiumStore.purchaseError ?? "")
            }
        }
    }

    @ViewBuilder
    private var stateContent: some View {
        if premiumStore.isPremium {
            premiumActiveState
        } else if premiumStore.isLoadingProducts {
            loadingState
        } else if let product = premiumStore.premiumProduct {
            purchaseState(product: product)
        } else {
            errorState
        }
    }

    private var premiumActiveState: some View {
        VStack(spacing: 12) {
            Label("Premium Active".localized(), systemImage: "checkmark.seal.fill")
                .font(.title2).bold()
                .foregroundColor(.orange)
            Text("Premium Active Footer".localized())
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var loadingState: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Loading".localized())
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
    }

    private func purchaseState(product: StoreKit.Product) -> some View {
        VStack(spacing: 16) {
            Text("Upgrade to Premium".localized())
                .font(.title2).bold()
            Text("Upgrade to Premium Footer".localized())
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            Button {
                Task { await premiumStore.purchase() }
            } label: {
                HStack {
                    if premiumStore.isPurchasing {
                        ProgressView()
                            .tint(.white)
                            .frame(maxWidth: .infinity)
                    } else {
                        Text("Upgrade to Premium".localized())
                        Spacer()
                        Text(product.displayPrice)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(Color.orange)
                .foregroundColor(.white)
                .cornerRadius(12)
            }
            .disabled(premiumStore.isPurchasing)
        }
    }

    private var errorState: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
            Text(premiumStore.purchaseError ?? "Premium Not Configured".localized())
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Button("Retry".localized()) {
                Task { await premiumStore.loadProducts() }
            }
            .disabled(premiumStore.isLoadingProducts)
        }
    }
}
