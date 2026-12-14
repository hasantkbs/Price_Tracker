import SwiftUI

struct SettingsView: View {
    @StateObject private var settingsVM = SettingsViewModel()
    @ObservedObject private var premiumStore = PremiumStoreService.shared
    @ObservedObject private var langManager = LanguageManager.shared
    @ObservedObject private var consentService = ConsentService.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var showPremium = false

    /// Ayarlar'daki "Satın Almaları Geri Yükle" sonucunu göstermek için YEREL state.
    /// Paylaşılan `premiumStore.purchaseError`'a doğrudan bağlanmaz — bkz. `restoreAlert`.
    @State private var restoreMessage: String?

    /// Sistem Ayarlar'ından dönüldüğünde tazelenebilmesi için yerel kopya.
    @State private var trackingChoice: TrackingAuthorizationService.Choice = .notDetermined

    private let intervalOptions = [1, 3, 6, 12, 24]

    // Gövde bilerek parçalara ayrıldı: tek bir uzun modifier zinciri Swift'in tür
    // çıkarımını aşırı yavaşlatıyor ("unable to type-check this expression in reasonable
    // time"). Her parça ayrı bir opaque dönüş tipi olarak bağımsız çözümleniyor.
    var body: some View {
        NavigationStack {
            form
                .navigationTitle("Settings".localized())
                .sheet(isPresented: $showPremium) { PremiumView() }
                .onAppear { trackingChoice = TrackingAuthorizationService.choice }
                .onChange(of: scenePhase) { phase in
                    // Kullanıcı sistem Ayarlar'ından izleme tercihini değiştirip
                    // döndüğünde gösterilen durum güncel kalsın.
                    if phase == .active {
                        trackingChoice = TrackingAuthorizationService.choice
                    }
                }
        }
    }

    private var form: some View {
        Form {
            languageSection
            premiumSection
            trackingSection
            notificationSection
            checkIntervalSection
            dataSection
            aboutSection
        }
        .modifier(DeleteDataAlert(settingsVM: settingsVM))
        .modifier(
            RestorePurchasesAlert(
                message: $restoreMessage,
                incoming: premiumStore.purchaseError,
                isSuppressed: showPremium || settingsVM.showDeleteDataConfirm,
                clearIncoming: { premiumStore.purchaseError = nil }
            )
        )
    }

    private var languageSection: some View {
        Section(header: Text("App Language".localized())) {
            Picker("Select Language".localized(), selection: $langManager.selectedLanguage) {
                ForEach(Language.allCases, id: \.self) { lang in
                    Text(lang.name).tag(lang)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var premiumSection: some View {
        Section(
            header: Text("Premium".localized()),
            footer: Text(premiumFooterText.localized())
        ) {
            if premiumStore.isPremium {
                Label("Premium Active".localized(), systemImage: "crown.fill")
                    .foregroundColor(.orange)
            } else {
                Button {
                    showPremium = true
                } label: {
                    Label("Upgrade to Premium".localized(), systemImage: "crown.fill")
                        .foregroundColor(.orange)
                }
                // Geri yükleme sürerken sheet açılmasın: aksi hâlde geri yükleme sonucu
                // sheet'in sunum geçişi sırasında gelip alert ile çakışabilir.
                .disabled(premiumStore.isPurchasing)
            }

            Button("Restore Purchases".localized()) {
                Task { await premiumStore.restorePurchases() }
            }
            .disabled(premiumStore.isPurchasing)
        }
    }

    private var premiumFooterText: String {
        if premiumStore.isPremium {
            return "Premium Active Footer"
        }
        return "Upgrade to Premium Footer"
    }

    /// ATT izin seçimi her zaman erişilebilir olsun diye eklenen bölüm. İzin verilmemesi
    /// uygulamanın hiçbir işlevini kısıtlamaz; yalnızca reklamlar kişiselleştirilmez.
    private var trackingSection: some View {
        Section(
            header: Text("Personalized Ads".localized()),
            footer: Text("Personalized Ads Footer".localized())
        ) {
            HStack {
                Text("Tracking Status".localized())
                Spacer()
                Text(trackingStatusKey.localized())
                    .foregroundColor(.secondary)
            }
            Button(trackingActionKey.localized()) {
                TrackingAuthorizationService.presentTrackingChoice {
                    trackingChoice = TrackingAuthorizationService.choice
                }
            }

            // UMP: Google'ın Gizlilik Seçenekleri formu yalnızca gerçekten sunulabilecek bir
            // durum varken (ör. EEA/UK bölgesinde, consent zaten alınmışken) gösterilir —
            // `privacyOptionsRequirement != .required` iken bu satırı göstermek UMP'nin kendi
            // kuralına aykırı olurdu (formun gösterecek bir şeyi olmaz).
            if consentService.privacyOptionsRequirement == .required {
                Button("Privacy Options".localized()) {
                    Task { await consentService.presentPrivacyOptionsForm() }
                }
            }
        }
    }

    private var trackingStatusKey: String {
        switch trackingChoice {
        case .authorized:    return "Tracking Authorized"
        case .denied:        return "Tracking Denied"
        case .restricted:    return "Tracking Restricted"
        case .notDetermined: return "Tracking Not Determined"
        }
    }

    private var trackingActionKey: String {
        trackingChoice == .notDetermined ? "Allow Tracking" : "Change In Settings"
    }

    private var notificationSection: some View {
        Section(header: Text("Notifications".localized())) {
            Toggle("Price Alarm Notifications".localized(), isOn: $settingsVM.notificationsEnabled)
                .onChange(of: settingsVM.notificationsEnabled) { enabled in
                    if enabled {
                        NotificationService.shared.requestPermission()
                    }
                }

            if !settingsVM.notificationsEnabled {
                Text("Notifications Off".localized())
                    .font(.caption)
                    .foregroundColor(.orange)
            }
        }
    }

    private var checkIntervalSection: some View {
        Section(
            header: Text("Check Interval".localized()),
            footer: Text("Check Interval Footer".localized())
        ) {
            Picker("Check Interval".localized(), selection: $settingsVM.checkIntervalHours) {
                ForEach(intervalOptions, id: \.self) { hour in
                    Text("hours %lld".localized(with: [hour])).tag(hour)
                }
            }
        }
    }

    private var dataSection: some View {
        Section(header: Text("Data".localized())) {
            Button(role: .destructive) {
                settingsVM.showDeleteDataConfirm = true
            } label: {
                Label("Delete All Data".localized(), systemImage: "trash")
            }
        }
    }

    private var aboutSection: some View {
        Section(header: Text("About".localized())) {
            HStack {
                Text("App Version".localized())
                Spacer()
                Text(Bundle.main.infoDictionary.flatMap { $0["CFBundleShortVersionString"] as? String } ?? "1.0.0")
                    .foregroundColor(.secondary)
            }
            HStack {
                Text("Developer".localized())
                Spacer()
                Text("TagTrack").foregroundColor(.secondary)
            }
            NavigationLink(destination: PrivacyPolicyView()) {
                Label("Privacy Policy".localized(), systemImage: "hand.raised.fill")
            }
            NavigationLink(destination: TermsOfServiceView()) {
                Label("Terms of Service".localized(), systemImage: "doc.text.fill")
            }
        }
    }
}

// MARK: - Alert'ler

private struct DeleteDataAlert: ViewModifier {
    @ObservedObject var settingsVM: SettingsViewModel

    func body(content: Content) -> some View {
        content.alert(
            "Delete All Data".localized(),
            isPresented: $settingsVM.showDeleteDataConfirm
        ) {
            Button("Delete".localized(), role: .destructive) { settingsVM.deleteAllUserData() }
            Button("Cancel".localized(), role: .cancel) {}
        } message: {
            Text("Delete All Data Message".localized())
        }
    }
}

/// Geri yükleme sonucu, paylaşılan `PremiumStoreService.purchaseError`'a DOĞRUDAN
/// bağlanmaz; yalnızca bu ekran ön plandayken yerel state'e yansıtılır.
///
/// Premium sheet açıkken hatayı o ekran gösterir; aynı anda buradan ikinci bir alert
/// sunmak çakışan modal sunuma ve UIKit'in
/// `+[UIAlertController _alertControllerContainedInViewController:]` assertion'ına yol
/// açar — App Store review'daki çökmenin mekanizması buydu. `isSuppressed` bu yüzden var.
private struct RestorePurchasesAlert: ViewModifier {
    @Binding var message: String?
    let incoming: String?
    let isSuppressed: Bool
    let clearIncoming: () -> Void

    func body(content: Content) -> some View {
        content
            .onChange(of: incoming) { newError in
                guard !isSuppressed, let newError else { return }
                message = newError
                clearIncoming()
            }
            .alert("Premium".localized(), isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )) {
                Button("OK".localized()) { message = nil }
            } message: {
                Text(message ?? "")
            }
    }
}
