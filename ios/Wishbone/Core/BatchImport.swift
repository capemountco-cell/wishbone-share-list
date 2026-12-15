import Foundation

/// One link in a batch import, with its checkbox and progress.
struct ImportRow: Identifiable, Equatable {
    enum State: Equatable {
        case waiting
        case adding
        case added
        case linkOnly
        case failed(String)

        var isFinished: Bool {
            switch self {
            case .added, .linkOnly, .failed: return true
            case .waiting, .adding: return false
            }
        }
    }

    let url: String
    var selected: Bool
    /// The list already has this product.
    let duplicate: Bool
    var state: State = .waiting

    var id: String { url }

    /// "www.target.com" → "target.com"
    var host: String {
        let h = URL(string: url)?.host ?? url
        return h.replacingOccurrences(of: #"^(www|m)\."#, with: "", options: .regularExpression)
    }

    /// A readable hint of which product it is: the last meaningful part of the path.
    var detail: String {
        guard let comps = URLComponents(string: url) else { return url }
        let parts = comps.path.split(separator: "/").map(String.init).filter { part in
            !part.isEmpty && !["dp", "p", "products", "product", "item", "ip", "listing", "gp", "a", "-"].contains(part.lowercased())
        }
        let best = parts.max { lhs, rhs in
            WishLogic.wordiness(lhs) < WishLogic.wordiness(rhs)
        } ?? ""
        let readable = (best.removingPercentEncoding ?? best)
            .replacingOccurrences(of: #"\.(html?|php|aspx?)$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "[-_+]", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return readable.isEmpty ? comps.path : readable
    }
}

enum BatchImport {
    /// Rows for every link in `text`. Links the list already has start unticked.
    static func rows(from text: String, existing: [WishItem]) -> [ImportRow] {
        let keys = Set(existing.map { WishLogic.linkKey($0.url) })
        return WishLogic.extractURLs(from: text).map { url in
            let dup = keys.contains(WishLogic.linkKey(url))
            return ImportRow(url: url, selected: !dup, duplicate: dup)
        }
    }

    struct Summary: Equatable {
        var added = 0
        var linkOnly = 0
        var failed = 0
        var pending = 0
        var total: Int { added + linkOnly + failed + pending }
        var finished: Int { added + linkOnly + failed }
    }

    /// Progress over the rows that were picked for import.
    static func summary(_ rows: [ImportRow]) -> Summary {
        var s = Summary()
        for row in rows where row.selected {
            switch row.state {
            case .added: s.added += 1
            case .linkOnly: s.linkOnly += 1
            case .failed: s.failed += 1
            case .waiting, .adding: s.pending += 1
            }
        }
        return s
    }
}
