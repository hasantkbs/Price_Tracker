import StoreKit
import SwiftUI

/// Her zaman, herhangi bir koşula bağlı olmadan erişilebilen Premium satın alma ekranı.
/// Settings ve Products (Home) sekmelerinden açılır.
struct PremiumView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var premiumStore = PremiumStoreService.shared

    /// Alert, paylaşılan `PremiumStoreService.purchaseError`'a DOĞRUDAN bağlanmaz.
    ///
    /// Paylaşılan state bu sheet açılmadan önce de dolmuş olabilir (ör. Ayarlar'daki
    /// "Satın Almaları Geri Yükle" başarısız olduysa). O durumda `.alert` koşulu ilk body
    /// render'ında true olur ve UIKit, bu sheet'in kendi sunum geçişiyle aynı CA
    /// transaction'ı içinde bir UIAlertController sunmaya çalışır; bu da
    /// `+[UIAlertController _alertControllerContainedInViewController:]` assertion'ını
    /// tetikleyip uygulamayı SIGABRT ile sonlandırır — App Store review'daki
    /// (0.1 build 6, iPad Air M3 / iPadOS 26.6.1) çökme tam olarak buydu.
    ///
    /// Bunun yerine hata yalnızca ekran göründükten SONRA yerel state'e yansıtılır; ekran
    /// açılmadan önce oluşmuş bir hata ise hiç sunulmadan tüketilir. Yükleme hataları ise
    /// `premiumStore.loadError` üzerinden satır içi gösterilir, asla alert olmaz.
    @State private var hasAppeared = false
    @State private var activeError: String?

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
            .onAppear {
                // Bu ekran açılmadan önce oluşmuş hatayı sunmadan tüket.
                premiumStore.purchaseError = nil
                hasAppeared = true
            }
            .onChange(of: premiumStore.purchaseError) { newError in
                guard hasAppeared, let newError else { return }
                activeError = newError
                // Paylaşılan state'i hemen boşalt: aynı hata başka bir ekran tarafından
                // ikinci kez (ve yanlış zamanda) sunulmasın.
                premiumStore.purchaseError = nil
            }
            .alert("Premium".localized(), isPresented: Binding(
                get: { activeError != nil },
                set: { if !$0 { activeError = nil } }
            )) {
                Button("OK".localized()) { activeError = nil }
            } message: {
                Text(activeError ?? "")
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

    /// Ürün yüklenemediğinde gösterilen SATIR İÇİ durum. Bu hata bilinçli olarak alert
    /// değildir: yükleme bu ekranın `.task`'ı ile tetiklendiğinden, alert sheet'in sunum
    /// geçişiyle çakışıp UIKit assertion'ına yol açıyordu.
    private var errorState: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
            Text(premiumStore.loadError ?? "Premium Not Configured".localized())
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
