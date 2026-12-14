import Foundation

enum ScraperError: LocalizedError {
    case invalidURL
    case networkError(Error)
    case priceNotFound
    case httpError(Int)
    case timeout

    var errorDescription: String? {
        switch self {
        case .invalidURL:           return "Scraper Invalid URL".localized()
        case .networkError(let e): return "Scraper Network Error %@".localized(with: [e.localizedDescription])
        case .priceNotFound:        return "Scraper Price Not Found".localized()
        case .httpError(let code): return "Scraper HTTP Error %lld".localized(with: [code])
        case .timeout:               return "Scraper Timeout".localized()
        }
    }
}

struct ScrapeResult {
    let price: Double
    let source: String
    let currency: String
}

class WebScraperService {
    static let shared = WebScraperService()
    private init() {}

    // MARK: - Public API

    /// Uçtan uca sabit bir üst sınır koyar; ağ isteği içerideki 25sn timeout'u
    /// aşarsa (yavaş yönlendirmeler, askıda kalan bağlantılar vb.) ya da HTML
    /// ayrıştırma beklenenden uzun sürerse, arayüzde "fiyat çekiliyor" durumu
    /// sonsuza kadar takılı kalmasın diye burada kesin olarak sonlandırılır.
    func fetchPrice(from urlString: String) async throws -> ScrapeResult {
        try await withTimeout(seconds: 30) { [self] in
            try await performFetch(from: urlString)
        }
    }

    private func withTimeout<T: Sendable>(
        seconds: TimeInterval,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                throw ScraperError.timeout
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else { throw ScraperError.timeout }
            return result
        }
    }

    private func performFetch(from urlString: String) async throws -> ScrapeResult {
        guard let url = URL(string: urlString) else { throw ScraperError.invalidURL }

        var request = URLRequest(url: url, timeoutInterval: 25)
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("tr-TR,tr;q=0.9,en-US;q=0.8,en;q=0.7", forHTTPHeaderField: "Accept-Language")
        request.setValue("gzip, deflate, br", forHTTPHeaderField: "Accept-Encoding")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ScraperError.networkError(error)
        }

        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw ScraperError.httpError(http.statusCode)
        }

        guard let html = String(data: data, encoding: .utf8)
                      ?? String(data: data, encoding: .isoLatin1) else {
            throw ScraperError.priceNotFound
        }

        if let result = extractFromJSONLD(html)             { return result }
        if let result = extractFromMetaTags(html)           { return result }
        if let result = extractFromMicrodata(html)          { return result }
        if let result = extractFromKnownContainers(html)    { return result }
        if let result = extractFromGenericCurrencyCode(html) { return result }
        if let result = extractFromHTML(html)               { return result }

        throw ScraperError.priceNotFound
    }

    // MARK: - Extraction Methods

    /// Büyük sitelerin (örn. Amazon) sayfasında ürünle alakasız onlarca fiyat
    /// (indirim rozetleri, "bunu da alanlar", üstü çizili eski fiyat vb.) bulunabilir;
    /// genel regex bunlardan birine yanlışlıkla takılabilir. Bu yüzden önce, sitenin
    /// "ödenecek asıl fiyat" için kullandığı bilinen, güvenilir işaretleyicileri hedefleriz.
    private func extractFromKnownContainers(_ html: String) -> ScrapeResult? {
        let patterns = [
            // Amazon: gizli erişilebilirlik etiketi, gerçek buybox fiyatı ("$1,399.99" / "CAD 1,992.59" / "1 062,98 zł")
            #"id="apex-pricetopay-accessibility-label"[^>]*>\s*([^<]+?)\s*<"#,
        ]
        guard let text = firstMatch(of: patterns, in: html), let price = parsePrice(text) else { return nil }
        let currency = Currency.detect(in: text) ?? Currency.fallback
        return ScrapeResult(price: price, source: "known_container", currency: currency)
    }

    /// Sembolü olmayan (örn. AED, SAR) para birimlerini sayfa genelinde, sayının hemen
    /// yanındaki 3 harfli BÜYÜK harfli bir ISO kodundan tespit eder. Yanlış eşleşmeyi
    /// önlemek için sadece `Currency.knownISOCodes` listesindeki kodlar kabul edilir
    /// ve eşleşme büyük/küçük harfe duyarlıdır (rastgele bir kısaltmayla karışmasın diye).
    private func extractFromGenericCurrencyCode(_ html: String) -> ScrapeResult? {
        let separatorClass = "[.,\u{00A0} ]"
        // Kuruş kısmı opsiyonel: "1.299 TL" gibi kuruş göstermeyen (çok yaygın Türk
        // e-ticaret formatı) fiyatlar da eşleşsin diye — eskiden bu fiyatlar hiç
        // yakalanmıyordu çünkü [.,]\d{2} zorunlu tutuluyordu.
        let numberGroup = "(\\d{1,3}(?:" + separatorClass + "\\d{3})*(?:[.,]\\d{2})?)"
        let codeGroup = "([A-Z]{3})"
        let nsHtml = html as NSString

        let candidates = [
            (pattern: numberGroup + #"\s*"# + codeGroup, priceGroup: 1, codeGroupIndex: 2),
            (pattern: codeGroup + #"\s*"# + numberGroup, priceGroup: 2, codeGroupIndex: 1),
        ]

        for candidate in candidates {
            guard let regex = try? NSRegularExpression(pattern: candidate.pattern) else { continue }
            let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHtml.length))
            for match in matches where match.numberOfRanges > 2 {
                let code = nsHtml.substring(with: match.range(at: candidate.codeGroupIndex))
                guard Currency.knownISOCodes.contains(code) else { continue }
                let priceText = nsHtml.substring(with: match.range(at: candidate.priceGroup))
                if let price = parsePrice(priceText) {
                    return ScrapeResult(price: price, source: "html_pattern", currency: code)
                }
            }
        }
        return nil
    }

    private func extractFromJSONLD(_ html: String) -> ScrapeResult? {
        let blockPattern = #"<script[^>]*type=["\']application/ld\+json["\'][^>]*>([\s\S]*?)</script>"#
        guard let regex = try? NSRegularExpression(pattern: blockPattern, options: .caseInsensitive) else { return nil }

        let nsHtml = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHtml.length))

        for match in matches {
            guard match.numberOfRanges > 1 else { continue }
            let jsonStr = nsHtml.substring(with: match.range(at: 1))
            guard let jsonData = jsonStr.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any]
            else { continue }

            if let (price, currency) = extractPriceFromJSONLDObject(json) {
                return ScrapeResult(price: price, source: "json_ld", currency: currency ?? Currency.fallback)
            }
        }
        return nil
    }

    private func extractPriceFromJSONLDObject(_ json: [String: Any]) -> (Double, String?)? {
        if let price = json["price"], let p = toDouble(price) {
            return (p, currencyFromJSONLD(json))
        }

        if let offers = json["offers"] as? [String: Any] {
            if let price = offers["price"], let p = toDouble(price) { return (p, currencyFromJSONLD(offers)) }
            if let lowPrice = offers["lowPrice"], let p = toDouble(lowPrice) { return (p, currencyFromJSONLD(offers)) }
        }

        if let offersArr = json["offers"] as? [[String: Any]] {
            for offer in offersArr {
                if let price = offer["price"], let p = toDouble(price) { return (p, currencyFromJSONLD(offer)) }
            }
        }

        if let graph = json["@graph"] as? [[String: Any]] {
            for node in graph {
                if let result = extractPriceFromJSONLDObject(node) { return result }
            }
        }
        return nil
    }

    private func currencyFromJSONLD(_ node: [String: Any]) -> String? {
        if let raw = node["priceCurrency"] as? String { return Currency.normalize(isoCode: raw) }
        return nil
    }

    private func extractFromMetaTags(_ html: String) -> ScrapeResult? {
        let patterns = [
            #"<meta[^>]*property=["\']product:price:amount["\'][^>]*content=["\']([^"\']+)["\']"#,
            #"<meta[^>]*content=["\']([^"\']+)["\'][^>]*property=["\']product:price:amount["\']"#,
            #"<meta[^>]*itemprop=["\']price["\'][^>]*content=["\']([^"\']+)["\']"#,
            #"<meta[^>]*content=["\']([^"\']+)["\'][^>]*itemprop=["\']price["\']"#,
            #"<meta[^>]*name=["\']twitter:data1["\'][^>]*content=["\']([^"\']+)["\']"#,
        ]
        let currencyPatterns = [
            #"<meta[^>]*property=["\']product:price:currency["\'][^>]*content=["\']([^"\']+)["\']"#,
            #"<meta[^>]*property=["\']og:price:currency["\'][^>]*content=["\']([^"\']+)["\']"#,
        ]
        let nsHtml = html as NSString
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            if let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: nsHtml.length)),
               match.numberOfRanges > 1 {
                let text = nsHtml.substring(with: match.range(at: 1))
                if let price = parsePrice(text) {
                    let currency = firstMatch(of: currencyPatterns, in: html)
                        .flatMap { Currency.normalize(isoCode: $0) }
                        ?? Currency.detect(in: text)
                        ?? Currency.fallback
                    return ScrapeResult(price: price, source: "meta_tags", currency: currency)
                }
            }
        }
        return nil
    }

    private func extractFromMicrodata(_ html: String) -> ScrapeResult? {
        let patterns = [
            #"itemprop=["\']price["\'][^>]*content=["\']([^"\']+)["\']"#,
            #"content=["\']([^"\']+)["\'][^>]*itemprop=["\']price["\']"#,
        ]
        let currencyPatterns = [
            #"itemprop=["\']priceCurrency["\'][^>]*content=["\']([^"\']+)["\']"#,
            #"content=["\']([^"\']+)["\'][^>]*itemprop=["\']priceCurrency["\']"#,
        ]
        let nsHtml = html as NSString
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            if let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: nsHtml.length)),
               match.numberOfRanges > 1 {
                let text = nsHtml.substring(with: match.range(at: 1))
                if let price = parsePrice(text) {
                    let currency = firstMatch(of: currencyPatterns, in: html)
                        .flatMap { Currency.normalize(isoCode: $0) }
                        ?? Currency.detect(in: text)
                        ?? Currency.fallback
                    return ScrapeResult(price: price, source: "microdata", currency: currency)
                }
            }
        }
        return nil
    }

    private func extractFromHTML(_ html: String) -> ScrapeResult? {
        // Binlik ayraç olarak "." "," ve boşluk/nbsp da kabul edilir (örn. Amazon.pl: "1\u{00A0}062,98 zł")
        let separatorClass = "[.,\u{00A0} ]"
        // Kuruş kısmı opsiyonel: "1.299 TL" gibi kuruş göstermeyen (çok yaygın Türk
        // e-ticaret formatı) fiyatlar da eşleşsin diye — eskiden bu fiyatlar hiç
        // yakalanmıyordu çünkü [.,]\d{2} zorunlu tutuluyordu.
        let numberGroup = "(\\d{1,3}(?:" + separatorClass + "\\d{3})*(?:[.,]\\d{2})?)"

        // Common price-adjacent patterns for Turkish and international sites
        var patterns: [(pattern: String, currency: String?, caseInsensitive: Bool)] = [
            // Turkish lira with keyword context (highest precision)
            (#"(?:fiyat|price|prc|pris|amount|cost)[^<]{0,150}?"# + numberGroup + #"\s*(?:TL|₺)"#, "TRY", true),
        ]

        // Bilinen sembol/ibarelere göre (sayı-sembol ya da sembol-sayı) dinamik olarak üretilir —
        // yeni bir para birimi eklemek için sadece Currency.htmlDetectionHints güncellenir.
        for hint in Currency.htmlDetectionHints {
            let escaped = NSRegularExpression.escapedPattern(for: hint.needle)
            let caseInsensitive = hint.needle.count > 2 // kısa ibareler (Ft, TL vb.) yanlış eşleşmeyi önlemek için case-sensitive kalır
            patterns.append((numberGroup + #"\s*"# + escaped, hint.code, caseInsensitive))
            patterns.append((escaped + #"\s*"# + numberGroup, hint.code, caseInsensitive))
        }

        // Genel ondalık (bağlamdan para birimi tespit edilemezse TL varsayılır)
        patterns.append((#"(?:fiyat|price)[^<]{0,100}?"# + numberGroup, nil, true))

        let nsHtml = html as NSString
        for (pattern, currencyHint, caseInsensitive) in patterns {
            var options: NSRegularExpression.Options = [.dotMatchesLineSeparators]
            if caseInsensitive { options.insert(.caseInsensitive) }
            guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { continue }

            if let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: nsHtml.length)),
               match.numberOfRanges > 1 {
                let text = nsHtml.substring(with: match.range(at: 1))
                if let price = parsePrice(text) {
                    return ScrapeResult(price: price, source: "html_pattern", currency: currencyHint ?? Currency.fallback)
                }
            }
        }
        return nil
    }

    private func firstMatch(of patterns: [String], in html: String) -> String? {
        let nsHtml = html as NSString
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            if let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: nsHtml.length)),
               match.numberOfRanges > 1 {
                return nsHtml.substring(with: match.range(at: 1))
            }
        }
        return nil
    }

    // MARK: - Price Parsing (port from price_utils.py)

    func parsePrice(_ raw: String) -> Double? {
        var text = raw
        // Bilinen sembol karakterlerini temizle (harf olmayanlar, örn. ₺ $ € £ ¥ ₽ ₴ ₹)
        for symbol in ["₺", "$", "€", "£", "¥", "₽", "₴", "₹"] {
            text = text.replacingOccurrences(of: symbol, with: "")
        }
        // Herhangi bir para birimi kodunu/ibaresini (TL, USD, zł, Kč, PLN, lei ...) genel olarak temizle —
        // böylece yeni bir para birimi eklendiğinde burada liste güncellemeye gerek kalmaz.
        text = text.replacingOccurrences(of: #"\p{L}+"#, with: "", options: .regularExpression)
        // Boşluk/nbsp ile yapılan binlik ayraçlarını temizle (örn. "1 062,98" -> "1062,98")
        text = text.replacingOccurrences(of: #"\s+"#, with: "", options: .regularExpression)
        guard !text.isEmpty else { return nil }

        // Turkish: 1.299,00  or  1299,00
        let turkishPattern = #"^\d{1,3}(?:\.\d{3})*,\d{2}$"#
        if matches(text, pattern: turkishPattern) {
            let normalized = text.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            return Double(normalized)
        }

        // English: 1,299.00  or  1299.00
        let englishPattern = #"^\d{1,3}(?:,\d{3})*\.\d{2}$"#
        if matches(text, pattern: englishPattern) {
            return Double(text.replacingOccurrences(of: ",", with: ""))
        }

        // Comma-only decimal (e.g. 999,5)
        if text.contains(",") && !text.contains(".") {
            return Double(text.replacingOccurrences(of: ",", with: "."))
        }

        // Kuruş/cent olmadan, sadece binlik ayraçlı tam sayı (ör. "1.299" -> 1299,
        // çok yaygın bir Türk/AB fiyat formatı — kuruş sıfırsa gösterilmiyor).
        // Son ayraçtan sonra tam 3 basamak varsa bu bir ondalık değil, binlik
        // ayracıdır (ondalık ayraçlarda kuruş her zaman 1-2 basamaktır).
        // Not: BHD/KWD/OMR gibi 3 ondalık basamaklı nadir para birimlerinde
        // (ör. "12.345" = 12,345 BHD) bu sezgisel kural yanlış sonuç verebilir;
        // bu durum uygulamanın asıl hedef pazarında (TR/AB) karşılaşılmadığı için
        // bilinçli olarak kabul edildi.
        if let lastSeparator = text.lastIndex(where: { $0 == "." || $0 == "," }) {
            let fractionDigits = text.distance(from: text.index(after: lastSeparator), to: text.endIndex)
            if fractionDigits == 3 {
                let digitsOnly = text.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "")
                return Double(digitsOnly)
            }
        }

        // Plain number
        return Double(text)
    }

    private func matches(_ text: String, pattern: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(text.startIndex..., in: text)
        return regex.firstMatch(in: text, range: range) != nil
    }

    private func toDouble(_ value: Any) -> Double? {
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        if let s = value as? String { return parsePrice(s) }
        return nil
    }
}
