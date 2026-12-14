import SwiftUI

struct SettingsView: View {
    @StateObject private var settingsVM = SettingsViewModel()
    @ObservedObject private var premiumStore = PremiumStoreService.shared
    @ObservedObject private var langManager = LanguageManager.shared
    @State private var showPremium = false

    private let intervalOptions = [1, 3, 6, 12, 24]

    var body: some View {
        NavigationStack {
            Form {
                languageSection
                premiumSection
                notificationSection
                checkIntervalSection
                dataSection
                aboutSection
            }
            .navigationTitle("Settings".localized())
            .alert("Delete All Data".localized(), isPresented: $settingsVM.showDeleteDataConfirm) {
                Button("Delete".localized(), role: .destructive) { settingsVM.deleteAllUserData() }
                Button("Cancel".localized(), role: .cancel) {}
            } message: {
                Text("Delete All Data Message".localized())
            }
            // purchaseError alert'i kasıtlı olarak burada yok: PremiumStoreService.purchaseError
            // paylaşılan (singleton) state, ve PremiumView zaten aynı değeri kendi .alert'inde
            // gösteriyor. Bu sheet'in altındaki controller (burası) aynı anda ikinci bir
            // UIAlertController sunmaya kalkarsa iki controller aynı hatayı aynı anda sunmaya
            // çalışır — App Store review'daki "buy subscription" çökmesinin kök nedeni buydu.
            .sheet(isPresented: $showPremium) {
                PremiumView()
            }
        }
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
