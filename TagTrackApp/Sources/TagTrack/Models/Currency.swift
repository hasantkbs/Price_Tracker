import Foundation

/// Çok para birimli destek: fiyatlar dönüştürülmez — ürün hangi para biriminde
/// bulunduysa o birimde saklanır ve gösterilir. Görüntüleme sembolü bilinmeyen
/// her geçerli ISO 4217 kodu da (örn. PLN, CZK) kabul edilir; sadece bilinen
/// sabit bir listeyle sınırlı kalınmaz.
enum Currency {
    /// Görüntüleme için bilinen sembol/ibareler. Burada olmayan geçerli ISO kodları
    /// (örn. "AED") kodun kendisiyle gösterilir (örn. "99.00 AED").
    static let symbols: [String: String] = [
        "TRY": "₺", "USD": "$", "EUR": "€", "GBP": "£",
        "JPY": "¥", "CNY": "¥", "PLN": "zł", "CZK": "Kč",
        "HUF": "Ft", "RON": "lei", "SEK": "kr", "NOK": "kr",
        "DKK": "kr", "RUB": "₽", "UAH": "₴", "INR": "₹",
        "AUD": "A$", "CAD": "C$", "BGN": "лв", "CHF": "CHF",
    ]

    static let fallback = "TRY"

    /// Sayfa genelinde (dar bir bağlam olmadan) 3 harfli bir kodu para birimi olarak
    /// kabul etmeden önce eşleştiği bilinen, yaygın ISO 4217 kodları — rastgele
    /// büyük harfli kısaltmaların (örn. bir ürün model kodu) yanlışlıkla para birimi
    /// sanılmasını önlemek için sınırlı/kürate edilmiş bir liste.
    static let knownISOCodes: Set<String> = [
        "USD", "EUR", "GBP", "TRY", "PLN", "CZK", "HUF", "RON", "SEK", "NOK", "DKK",
        "RUB", "UAH", "INR", "AUD", "CAD", "CHF", "JPY", "CNY", "BGN",
        "AED", "SAR", "QAR", "KWD", "BHD", "OMR", "ILS", "ZAR", "BRL", "MXN",
        "SGD", "HKD", "NZD", "THB", "MYR", "IDR", "PHP", "VND", "KRW", "EGP", "MAD", "NGN",
    ]

    /// HTML içinde para birimini tanımak için kullanılan, göreceli olarak
    /// az belirsiz (yanlış eşleşme riski düşük) sembol/ibareler.
    /// Sıra önemli: daha spesifik olanlar önce denenir.
    static let htmlDetectionHints: [(needle: String, code: String)] = [
        ("₺", "TRY"), ("TL", "TRY"),
        ("zł", "PLN"),
        ("Kč", "CZK"),
        ("Ft", "HUF"),
        ("lei", "RON"),
        ("₽", "RUB"),
        ("₴", "UAH"),
        ("₹", "INR"),
        ("£", "GBP"),
        ("€", "EUR"),
        ("¥", "JPY"),
        ("$", "USD"),
    ]

    /// ISO koda karşılık gelen sembolü döner (bilinmeyen kodlar için kodun kendisini döner).
    static func symbol(for code: String) -> String {
        symbols[code.uppercased()] ?? code.uppercased()
    }

    /// Serbest metinde geçen para birimi sembolünü/ibaresini ya da 3 harfli ISO kodunu tespit eder.
    static func detect(in text: String) -> String? {
        for hint in htmlDetectionHints {
            if text.range(of: hint.needle, options: hint.needle.count <= 2 ? [] : .caseInsensitive) != nil {
                return hint.code
            }
        }
        if let range = text.range(of: #"\b[A-Za-z]{3}\b"#, options: .regularExpression),
           let code = normalize(isoCode: String(text[range])) {
            return code
        }
        return nil
    }

    /// Geçerli görünümlü herhangi bir 3 harfli ISO 4217 kodunu kabul eder
    /// (sadece `symbols` listesindekilerle sınırlı değil — örn. "PLN" da geçerlidir).
    static func normalize(isoCode raw: String) -> String? {
        let code = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard code.count == 3, code.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        return code
    }

    static func format(_ price: Double, currency code: String) -> String {
        String(format: "%.2f %@", price, symbol(for: code))
    }
}
