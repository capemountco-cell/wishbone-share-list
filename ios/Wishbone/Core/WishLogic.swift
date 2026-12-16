import Foundation

enum SortOrder: String, CaseIterable, Identifiable {
    case priceHighToLow
    case priceLowToHigh
    case newest

    var id: String { rawValue }

    var label: String {
        switch self {
        case .priceHighToLow: return "Price: High to Low"
        case .priceLowToHigh: return "Price: Low to High"
        case .newest: return "Newest First"
        }
    }

    var chipLabel: String {
        switch self {
        case .priceHighToLow: return "Priciest"
        case .priceLowToHigh: return "Cheapest"
        case .newest: return "Newest"
        }
    }

    var shortLabel: String {
        switch self {
        case .priceHighToLow: return "High to Low"
        case .priceLowToHigh: return "Low to High"
        case .newest: return "Newest"
        }
    }
}

struct Totals: Equatable {
    var total: Double
    var remaining: Double
    var claimedCount: Int
}

/// Pure helpers, kept free of UI so they can be unit-tested.
enum WishLogic {
    static let pinLength = 6
    static let deepLinkScheme = "wishbone"

    /// Finds the first web link in pasted text ("Look at this! https://…"), or treats a bare domain as a link.
    static func extractURL(from text: String) -> String? {
        extractURLs(from: text).first
    }

    /// Every distinct web link in pasted text, in order. Handles Safari's "Copy Links" (one link per line),
    /// links inside messages, and bare domains on their own line ("amazon.com/dp/…").
    static func extractURLs(from text: String) -> [String] {
        let cleaned = text
            .replacingOccurrences(of: "[\u{201C}\u{201D}\u{2018}\u{2019}<>]", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }

        var found: [String] = []
        var keys = Set<String>()
        func keep(_ s: String) {
            let key = linkKey(s)
            if keys.insert(key).inserted { found.append(s) }
        }

        var searchRange = cleaned.startIndex..<cleaned.endIndex
        while let r = cleaned.range(of: #"https?://[^\s"'<>]+"#, options: [.regularExpression, .caseInsensitive], range: searchRange) {
            searchRange = r.upperBound..<cleaned.endIndex
            // Drop punctuation that ends a sentence: "…/p/1)." → "…/p/1"
            var candidate = String(cleaned[r])
            while let last = candidate.last, ".,;:!?)]}".contains(last) { candidate.removeLast() }
            guard let url = URL(string: candidate), let host = url.host, host.contains(".") else { continue }
            keep(upgradeToHTTPS(url.absoluteString))
        }

        // Bare domains, one per line or as the whole text.
        for line in cleaned.components(separatedBy: .newlines) {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty, !t.lowercased().hasPrefix("http"), !t.contains(" "), !t.contains("@"), !t.contains(":"),
                  t.contains("."), let url = URL(string: "https://" + t), let host = url.host, host.contains("."),
                  host.split(separator: ".").last.map({ $0.count >= 2 && $0.allSatisfy(\.isLetter) }) == true else { continue }
            keep(url.absoluteString)
        }
        return found
    }

    /// A readable product name from a link, for stores that hide theirs:
    /// ".../wool-blend-relaxed-fit-coat-p08281615.html" → "Wool blend relaxed fit coat".
    static func titleFromURL(_ urlString: String) -> String? {
        guard let comps = URLComponents(string: urlString) else { return nil }
        let segments = comps.path.split(separator: "/").map(String.init)
        guard let best = segments.max(by: { wordiness($0) < wordiness($1) }), wordiness(best) >= 2 else { return nil }
        let decoded = (best.removingPercentEncoding ?? best)
            .replacingOccurrences(of: #"\.(html?|php|aspx?)$"#, with: "", options: .regularExpression)
        let words = decoded.split(whereSeparator: { "-_+ ".contains($0) }).map(String.init).filter { word in
            let digits = word.filter(\.isNumber).count
            // Drop product codes like "p08281615" or "A-87314565".
            return !(digits >= 4 && digits * 2 >= word.count)
        }
        guard words.count >= 2 else { return nil }
        let sentence = words.joined(separator: " ").lowercased()
        return sentence.prefix(1).uppercased() + sentence.dropFirst()
    }

    /// How much a URL path segment looks like words ("stanley-quencher-40oz" > "A-87314565").
    static func wordiness(_ segment: String) -> Int {
        segment.split(whereSeparator: { "-_+ ".contains($0) })
            .filter { $0.count >= 3 && $0.contains(where: \.isLetter) && $0.filter(\.isNumber).count * 2 < $0.count }
            .count
    }

    /// Compares links loosely so the same product isn't imported twice
    /// (ignores www/m., tracking parameters, trailing slashes; Amazon by product id).
    static func linkKey(_ urlString: String) -> String {
        guard let comps = URLComponents(string: urlString), let rawHost = comps.host?.lowercased() else {
            return urlString.lowercased()
        }
        let host = rawHost.replacingOccurrences(of: #"^(www|m|mobile)\."#, with: "", options: .regularExpression)
        let path = comps.path
        if host.contains("amazon."),
           let r = path.range(of: #"/(dp|gp/product|gp/aw/d)/([A-Za-z0-9]{10})"#, options: .regularExpression) {
            let asin = path[r].split(separator: "/").last.map(String.init) ?? ""
            return "amazon/\(asin.uppercased())"
        }
        let tracking = ["utm_", "fbclid", "gclid", "ref", "tag", "psc", "th", "mc_", "igshid", "srsltid"]
        let query = (comps.queryItems ?? [])
            .filter { item in !tracking.contains { item.name.lowercased().hasPrefix($0) } }
            .map { "\($0.name)=\($0.value ?? "")" }
            .sorted()
            .joined(separator: "&")
        var trimmedPath = path
        while trimmedPath.hasSuffix("/") { trimmedPath.removeLast() }
        return host + trimmedPath.lowercased() + (query.isEmpty ? "" : "?" + query)
    }

    static func upgradeToHTTPS(_ s: String) -> String {
        s.lowercased().hasPrefix("http://") ? "https://" + s.dropFirst("http://".count) : s
    }

    /// "from eBay" → "Ebay", "NIKE" → "Nike" (matches the web app's brand cleanup).
    static func cleanBrand(_ raw: String?) -> String? {
        guard var s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        if let r = s.range(of: #"^from\s+"#, options: [.regularExpression, .caseInsensitive]) {
            s.removeSubrange(r)
        }
        let words = s.split(separator: " ").map { w -> String in
            w.prefix(1).uppercased() + w.dropFirst().lowercased()
        }
        let out = words.joined(separator: " ")
        return out.isEmpty ? nil : out
    }

    /// Store name from a link: "https://m.ebay.com/itm/1" → "Ebay".
    static func merchant(from urlString: String) -> String? {
        guard let host = URL(string: urlString)?.host?.lowercased() else { return nil }
        let stripped = host.replacingOccurrences(of: #"^(www|m|mobile|shop)\."#, with: "", options: .regularExpression)
        guard let first = stripped.split(separator: ".").first, !first.isEmpty else { return nil }
        return first.prefix(1).uppercased() + first.dropFirst()
    }

    private static let currency: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        f.locale = Locale(identifier: "en_US")
        return f
    }()

    static func formatPrice(_ value: Double?) -> String? {
        guard let value, value > 0 else { return nil }
        return currency.string(from: NSNumber(value: value))
    }

    static func formatTotal(_ value: Double) -> String {
        currency.string(from: NSNumber(value: value)) ?? "$0.00"
    }

    /// A short total for small spaces: "$845", "$2k", "$12k", "$1.2M".
    static func formatShortTotal(_ value: Double) -> String {
        let v = max(0, value)
        if v < 999.5 { return "$\(Int(v.rounded()))" }
        if v < 999_500 { return "$\(Int((v / 1000).rounded()))k" }
        let millions = (v / 100_000).rounded() / 10
        let text = millions == millions.rounded() ? String(Int(millions)) : String(format: "%.1f", millions)
        return "$\(text)M"
    }

    /// Parses what someone typed in a price field ("$1,299.99" → 1299.99). Empty means no price.
    static func parsePrice(_ text: String) -> Double? {
        let digits = text.replacingOccurrences(of: #"[^0-9.]"#, with: "", options: .regularExpression)
        guard let v = Double(digits), v > 0 else { return nil }
        return (v * 100).rounded() / 100
    }

    static func totals(_ items: [WishItem]) -> Totals {
        let total = items.reduce(0) { $0 + ($1.price ?? 0) }
        let remaining = items.filter { !$0.claimed }.reduce(0) { $0 + ($1.price ?? 0) }
        return Totals(total: total, remaining: remaining, claimedCount: items.filter(\.claimed).count)
    }

    static func sorted(_ items: [WishItem], by order: SortOrder) -> [WishItem] {
        switch order {
        case .newest:
            return items.sorted { $0.createdAt > $1.createdAt }
        case .priceHighToLow:
            return items.sorted { a, b in
                let pa = a.price ?? 0, pb = b.price ?? 0
                return pa == pb ? a.createdAt > b.createdAt : pa > pb
            }
        case .priceLowToHigh:
            return items.sorted { a, b in
                // Items without a price go last.
                let pa = a.price ?? .greatestFiniteMagnitude, pb = b.price ?? .greatestFiniteMagnitude
                return pa == pb ? a.createdAt > b.createdAt : pa < pb
            }
        }
    }

    static func isValidPin(_ s: String) -> Bool {
        s.count == pinLength && s.allSatisfy { $0.isASCII && $0.isNumber }
    }

    static func shareURL(pin: String) -> URL {
        URL(string: "\(deepLinkScheme)://list/\(pin)")!
    }

    /// wishbone://list/123456 → "123456"
    static func pin(fromDeepLink url: URL) -> String? {
        guard url.scheme?.lowercased() == deepLinkScheme else { return nil }
        let parts = ([url.host ?? ""] + url.pathComponents).filter { $0 != "/" && !$0.isEmpty }
        guard parts.first?.lowercased() == "list", let pin = parts.dropFirst().first, isValidPin(pin) else { return nil }
        return pin
    }

    static func shareMessage(listName: String, pin: String) -> String {
        """
        🎁 Here's my wishlist "\(listName)" on Wishbone.
        Open it in the Wishbone app: \(shareURL(pin: pin).absoluteString)
        Or go to Settings → Open a shared list and enter PIN \(pin).
        """
    }
}

extension WishLogic {
    /// A Google Shopping thumbnail: what the server's fallback used to save, sometimes from another seller.
    static func isShoppingThumb(_ url: String?) -> Bool {
        guard let url, let host = URL(string: url)?.host else { return false }
        return host.hasPrefix("encrypted-tbn") && host.hasSuffix(".gstatic.com") && url.contains("/shopping")
    }
}

extension WishItem {
    var displayBrand: String {
        WishLogic.cleanBrand(brand) ?? WishLogic.cleanBrand(merchant) ?? WishLogic.merchant(from: url) ?? "Unknown"
    }

    var displayTitle: String {
        if let t = title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty,
           t.lowercased() != URL(string: url)?.host?.lowercased().replacingOccurrences(of: "www.", with: "") {
            return t
        }
        return WishLogic.titleFromURL(url)
            ?? URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "")
            ?? "Untitled product"
    }

    /// Affiliate link when there is one (Amazon), else the product link.
    var openURL: URL? {
        URL(string: affiliateURL ?? url) ?? URL(string: url)
    }
}
