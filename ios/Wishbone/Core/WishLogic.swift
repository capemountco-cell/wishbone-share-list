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
        let cleaned = text
            .replacingOccurrences(of: "[\u{201C}\u{201D}\u{2018}\u{2019}<>]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }

        var searchRange = cleaned.startIndex..<cleaned.endIndex
        while let r = cleaned.range(of: #"https?://[^\s"'<>]+"#, options: [.regularExpression, .caseInsensitive], range: searchRange) {
            searchRange = r.upperBound..<cleaned.endIndex
            // Drop punctuation that ends a sentence: "…/p/1)." → "…/p/1"
            var candidate = String(cleaned[r])
            while let last = candidate.last, ".,;:!?)]}".contains(last) { candidate.removeLast() }
            guard let url = URL(string: candidate), let host = url.host, host.contains(".") else { continue }
            return upgradeToHTTPS(url.absoluteString)
        }
        if !cleaned.contains(" "), !cleaned.contains("@"), !cleaned.contains(":"), cleaned.contains("."),
           let url = URL(string: "https://" + cleaned), let host = url.host, host.contains("."),
           host.split(separator: ".").last.map({ $0.count >= 2 }) == true {
            return url.absoluteString
        }
        return nil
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

extension WishItem {
    var displayBrand: String {
        WishLogic.cleanBrand(brand) ?? WishLogic.cleanBrand(merchant) ?? WishLogic.merchant(from: url) ?? "Unknown"
    }

    var displayTitle: String {
        if let t = title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t }
        return URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "") ?? "Untitled Product"
    }

    /// Affiliate link when there is one (Amazon), else the product link.
    var openURL: URL? {
        URL(string: affiliateURL ?? url) ?? URL(string: url)
    }
}
