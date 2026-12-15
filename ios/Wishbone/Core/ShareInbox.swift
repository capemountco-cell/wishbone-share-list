import Foundation

/// Links sent from the share sheet that the app has not imported yet.
struct PendingImport: Codable, Identifiable, Equatable {
    var id = UUID()
    var urls: [String]
    /// The list picked in the share sheet; nil means "ask when Wishbone opens".
    var listID: UUID?
    var createdAt = Date()
}

/// What the share sheet needs to know about each list to offer it as a destination.
struct ListSummary: Codable, Identifiable, Equatable {
    let id: UUID
    let name: String
    let itemCount: Int
    let isShared: Bool
}

/// A small mailbox in the App Group container, shared by the app and its share extension.
/// The extension drops links in; the app picks them up when it next becomes active.
/// When the App Group isn't available (some sideloading setups), the extension
/// falls back to opening the app with a `wishbone://import` link instead.
final class ShareInbox: @unchecked Sendable {
    static let appGroupID = "group.com.capemount.wishbone"

    let directory: URL
    private let lock = NSLock()

    private var inboxURL: URL { directory.appendingPathComponent("inbox.json") }
    private var listsURL: URL { directory.appendingPathComponent("lists-summary.json") }
    private var lastListURL: URL { directory.appendingPathComponent("last-list.txt") }

    init(directory: URL) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// The shared container, or nil when this build wasn't given the App Group.
    static func shared() -> ShareInbox? {
        #if os(iOS)
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else { return nil }
        return ShareInbox(directory: url.appendingPathComponent("Inbox", isDirectory: true))
        #else
        return nil
        #endif
    }

    // MARK: Pending links

    func append(_ item: PendingImport) {
        lock.lock(); defer { lock.unlock() }
        var all = readPending()
        all.append(item)
        write(all, to: inboxURL)
    }

    /// Returns everything waiting and empties the inbox.
    func drain() -> [PendingImport] {
        lock.lock(); defer { lock.unlock() }
        let all = readPending()
        if !all.isEmpty { try? FileManager.default.removeItem(at: inboxURL) }
        return all
    }

    var hasPending: Bool {
        lock.lock(); defer { lock.unlock() }
        return !readPending().isEmpty
    }

    private func readPending() -> [PendingImport] {
        guard let data = try? Data(contentsOf: inboxURL) else { return [] }
        return (try? WBJSON.decoder.decode([PendingImport].self, from: data)) ?? []
    }

    // MARK: List directory for the share sheet

    func writeLists(_ lists: [ListSummary]) {
        lock.lock(); defer { lock.unlock() }
        write(lists, to: listsURL)
    }

    func readLists() -> [ListSummary] {
        lock.lock(); defer { lock.unlock() }
        guard let data = try? Data(contentsOf: listsURL) else { return [] }
        return (try? WBJSON.decoder.decode([ListSummary].self, from: data)) ?? []
    }

    var lastListID: UUID? {
        get { (try? String(contentsOf: lastListURL, encoding: .utf8)).flatMap { UUID(uuidString: $0) } }
        set { try? (newValue?.uuidString ?? "").write(to: lastListURL, atomically: true, encoding: .utf8) }
    }

    private func write<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? WBJSON.encoder.encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

extension WishLogic {
    /// `wishbone://import?list=<id>&url=<link>&url=<link>`: links handed over by the share sheet.
    static func importLink(urls: [String], listID: UUID?) -> URL? {
        var comps = URLComponents()
        comps.scheme = deepLinkScheme
        comps.host = "import"
        var items: [URLQueryItem] = []
        if let listID { items.append(URLQueryItem(name: "list", value: listID.uuidString)) }
        items += urls.map { URLQueryItem(name: "url", value: $0) }
        comps.queryItems = items.isEmpty ? nil : items
        return comps.url
    }

    /// Reads a `wishbone://import` link. Returns nil for any other link.
    static func pendingImport(fromDeepLink url: URL) -> PendingImport? {
        guard url.scheme?.lowercased() == deepLinkScheme, url.host?.lowercased() == "import",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let query = comps.queryItems ?? []
        let urls = query.filter { $0.name == "url" }.compactMap(\.value).flatMap { extractURLs(from: $0) }
        let listID = query.first { $0.name == "list" }?.value.flatMap(UUID.init(uuidString:))
        return PendingImport(urls: urls, listID: listID)
    }
}

extension Wishlist {
    var summary: ListSummary {
        ListSummary(id: id, name: name, itemCount: items.count, isShared: isShared)
    }
}
