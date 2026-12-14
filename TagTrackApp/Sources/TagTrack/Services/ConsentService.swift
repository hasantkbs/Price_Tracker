import Combine
import Foundation
import UIKit
import UserMessagingPlatform
import os

/// Google UMP (User Messaging Platform) — GDPR/CCPA consent durumunu yönetir.
///
/// Bu servis henüz hiçbir yerden çağrılmıyor: `TrackingAuthorizationService`, `AdService` ve
/// `SettingsView` bilerek değiştirilmedi. Reklam akışına bağlanma (örn. `startAds()`'ten önce
/// `requestConsentInfoUpdate`'in beklenmesi) ayrı, kasıtlı bir sonraki adımdır.
///
/// API imzaları, projeye zaten çözümlenmiş UMP 2.7.0 paketinin Objective-C başlıklarından
/// (`UMPConsentInformation.h`, `UMPConsentForm.h`, `UMPRequestParameters.h`) doğrudan okunarak
/// doğrulandı; burada tahmini veya eski bir API kullanılmadı. Not: Bu ortamda `xcodebuild`
/// engellendiği için Swift imzaları gerçek bir derleme ile teyit edilemedi — aşağıdaki Swift
/// adları, Objective-C → Swift köprüleme için Clang Importer'ın standart, deterministik
/// kurallarına (ve Google'ın resmi UMP-for-Swift entegrasyon örnekleriyle örtüşen adlandırmaya)
/// göre türetildi.
@MainActor
final class ConsentService: ObservableObject {
    static let shared = ConsentService()

    /// `UMPPrivacyOptionsRequirementStatus`'ın UMP'ye bağımlı olmayan karşılığı — tıpkı
    /// `TrackingAuthorizationService.Choice`'ın `ATTrackingManager.AuthorizationStatus`'u
    /// sarmalaması gibi. İleride `SettingsView` bu servise bağlandığında UMP tipine doğrudan
    /// bağımlı olmasın diye.
    enum PrivacyOptionsRequirement: Equatable {
        case unknown
        case required
        case notRequired
    }

    /// `UMPConsentInformation.sharedInstance.canRequestAds`'in canlı yansısı. `requestConsentInfoUpdate`
    /// hiç çağrılmadan önce (ve her çağrı tamamlanana kadar) varsayılan `false` kalır — consent
    /// akışı bitmeden reklam isteğine "güvenli biçimde" izin verilmez.
    @Published private(set) var canRequestAds = false

    /// `UMPConsentInformation.sharedInstance.privacyOptionsRequirementStatus`'ın yansısı.
    @Published private(set) var privacyOptionsRequirement: PrivacyOptionsRequirement = .unknown

    /// `requestConsentInfoUpdate` şu an sürüyor mu — ileride bir yükleniyor göstergesi için.
    @Published private(set) var isUpdatingConsentInfo = false

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.tagtrack.app",
        category: "ConsentService"
    )

    /// Devam eden `requestConsentInfoUpdate` çağrısı. Aynı anda ikinci bir çağrı gelirse yeni bir
    /// istek BAŞLATILMAZ — çağıran, zaten süren bu Task'ın bitmesini bekler (join), böylece hem
    /// UMP'ye aynı anda iki istek atılması engellenir hem de ikinci çağıran yarım/eski bir
    /// sonuçla değil, güncellemenin GERÇEK sonucuyla döner.
    private var updateTask: Task<Void, Never>?

    /// Devam eden form yükleme/sunma çağrısı — aynı join mantığı.
    private var formPresentationTask: Task<Void, Never>?

    private init() {}

    // MARK: - 1) Consent bilgisi güncelleme

    /// Her uygulama oturumunda, consent durumuna bakmadan veya reklam istemeden ÖNCE çağrılması
    /// gereken tek giriş noktası (Google'ın kendi entegrasyon kuralı budur).
    ///
    /// - Parameter underAgeOfConsent: `UMPRequestParameters.tagForUnderAgeOfConsent`'e iletilir.
    /// - Returns: Çağrı tamamlandığında `canRequestAds`'in güncel değeri.
    @discardableResult
    func requestConsentInfoUpdate(underAgeOfConsent: Bool = false) async -> Bool {
        if let existing = updateTask {
            await existing.value
            return canRequestAds
        }

        let task = Task<Void, Never> { [weak self] in
            await self?.performConsentInfoUpdate(underAgeOfConsent: underAgeOfConsent)
        }
        updateTask = task
        await task.value
        updateTask = nil
        return canRequestAds
    }

    private func performConsentInfoUpdate(underAgeOfConsent: Bool) async {
        isUpdatingConsentInfo = true
        defer { isUpdatingConsentInfo = false }

        let parameters = UMPRequestParameters()
        parameters.tagForUnderAgeOfConsent = underAgeOfConsent

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            UMPConsentInformation.sharedInstance.requestConsentInfoUpdate(with: parameters) { [weak self] error in
                // Apple/Google dokümantasyonuna göre completion handler ana kuyrukta (main queue)
                // çağrılır; yine de MainActor'a açıkça geçiyoruz — `self` bu sınıfın
                // MainActor-izoleli depolanan durumuna güvenli biçimde erişsin diye.
                Task { @MainActor in
                    if let error {
                        // Gereksinim 11: hata burada LOGLANIR, kullanıcıya hiçbir alert/hata
                        // penceresi gösterilmez.
                        self?.logger.error(
                            "requestConsentInfoUpdate failed: \(error.localizedDescription, privacy: .public)"
                        )
                    }
                    // Gereksinim 13: hata olsun olmasın, `canRequestAds` SDK'nın GÜNCEL,
                    // gerçek durumundan okunur — hata durumunda asla elle `true`ya zorlanmaz.
                    self?.refreshPublishedState()
                    continuation.resume()
                }
            }
        }
    }

    // MARK: - 2) Consent formu (gerekiyorsa)

    /// `requestConsentInfoUpdate` sonrası çağrılır. Form gerekmiyorsa (`UMPFormStatusUnavailable`
    /// veya consent zaten alınmışsa) hiçbir şey göstermeden hemen döner; gerekiyorsa yükleyip
    /// `viewController`'dan sunar.
    ///
    /// - Parameter viewController: `nil` verilirse UMP, ana pencerenin en üstteki
    ///   view controller'ını kullanır (header'da belgelendiği gibi).
    /// - Returns: Form kapandıktan (veya hiç gösterilmediyse) sonraki `canRequestAds` değeri.
    @discardableResult
    func loadAndPresentFormIfRequired(from viewController: UIViewController? = nil) async -> Bool {
        if let existing = formPresentationTask {
            await existing.value
            return canRequestAds
        }

        let task = Task<Void, Never> { [weak self] in
            await self?.performLoadAndPresentIfRequired(from: viewController)
        }
        formPresentationTask = task
        await task.value
        formPresentationTask = nil
        return canRequestAds
    }

    private func performLoadAndPresentIfRequired(from viewController: UIViewController?) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            UMPConsentForm.loadAndPresentIfRequired(from: viewController) { [weak self] error in
                Task { @MainActor in
                    if let error {
                        self?.logger.error(
                            "loadAndPresentIfRequired failed: \(error.localizedDescription, privacy: .public)"
                        )
                    }
                    self?.refreshPublishedState()
                    continuation.resume()
                }
            }
        }
    }

    // MARK: - 3) Gizlilik seçenekleri formu (kullanıcı talebiyle, ayrı metot)

    /// Gereksinim 8: `SettingsView`'a (ör. "Gizlilik Seçenekleri" satırına) ileride bağlanabilmesi
    /// için HAZIRLANMIŞ ayrı bir metot. Bu adımda `SettingsView`'a bağlanmadı.
    ///
    /// Yalnızca `privacyOptionsRequirement == .required` iken anlamlıdır; UMP SDK'sı formu
    /// zaten önceden yüklemeye çalışır (header: "preloaded by the SDK automatically").
    @discardableResult
    func presentPrivacyOptionsForm(from viewController: UIViewController? = nil) async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            UMPConsentForm.presentPrivacyOptionsForm(from: viewController) { [weak self] error in
                Task { @MainActor in
                    if let error {
                        self?.logger.error(
                            "presentPrivacyOptionsForm failed: \(error.localizedDescription, privacy: .public)"
                        )
                    }
                    self?.refreshPublishedState()
                    continuation.resume()
                }
            }
        }
        return canRequestAds
    }

    // MARK: - Ortak durum okuma

    /// `@Published` alanları her zaman `UMPConsentInformation.sharedInstance`'ın o anki GERÇEK
    /// durumundan türetir — kendi başına hiçbir varsayım/iyimser değer üretmez.
    private func refreshPublishedState() {
        let info = UMPConsentInformation.sharedInstance
        canRequestAds = info.canRequestAds

        switch info.privacyOptionsRequirementStatus {
        case .required:
            privacyOptionsRequirement = .required
        case .notRequired:
            privacyOptionsRequirement = .notRequired
        case .unknown:
            privacyOptionsRequirement = .unknown
        @unknown default:
            privacyOptionsRequirement = .unknown
        }
    }
}
