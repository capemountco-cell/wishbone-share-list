import Foundation
import Observation

struct ToastMessage: Identifiable, Equatable {
    enum Kind { case success, info, error }
    let id = UUID()
    let text: String
    let kind: Kind
}

/// All wishlists live on this device (a JSON file). Lists the person chose to share also live on the server,
/// which is the source of truth for them; the device keeps a copy so they open instantly and offline.
@Observable
@MainActor
final class WishlistStore {
    private(set) var lists: [Wishlist] = []
    private(set) var gifts: [Gift] = []
    private(set) var giftsEnabled = true
    /// How many links are being read for each list right now.
    private(set) var addingTo: [UUID: Int] = [:]
    var toast: ToastMessage?

    var claimName: String {
        didSet { defaults.set(claimName, forKey: Keys.claimName) }
    }

    var shareToFeed: Bool {
        didSet { defaults.set(shareToFeed, forKey: Keys.shareToFeed) }
    }

    @ObservationIgnored let api: APIClient
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let defaults: UserDefaults
    /// Shared with the share extension: the store publishes list names there and picks up shared links.
    @ObservationIgnored var inbox: ShareInbox? {
        didSet { publishSummaries() }
    }

    enum Keys {
        static let claimName = "wb.claimName"
        static let shareToFeed = "wb.shareToFeed"
        static let listOrder = "wb.listOrder"
    }

    init(api: APIClient, fileURL: URL, defaults: UserDefaults = .standard) {
        self.api = api
        self.fileURL = fileURL
        self.defaults = defaults
        self.claimName = defaults.string(forKey: Keys.claimName) ?? ""
        self.shareToFeed = defaults.bool(forKey: Keys.shareToFeed)
        self.lists = Self.load(from: fileURL)
        self.listOrder = (defaults.stringArray(forKey: Keys.listOrder) ?? []).compactMap(UUID.init(uuidString:))
    }

    static func live() -> WishlistStore {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Wishbone", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = WishlistStore(api: APIClient(), fileURL: dir.appendingPathComponent("lists.json"))
        store.inbox = ShareInbox.shared()
        return store
    }

    // MARK: Reading

    /// The order the person dragged their lists into. Lists not in it yet (new ones) come first, newest first.
    private(set) var listOrder: [UUID] = [] {
        didSet { defaults.set(listOrder.map(\.uuidString), forKey: Keys.listOrder) }
    }

    /// A list just removed that can still be brought back.
    private(set) var recentlyRemoved: Wishlist?
    @ObservationIgnored private var pendingRemovals: [UUID: Task<Void, Never>] = [:]

    var sortedLists: [Wishlist] {
        let rank = Dictionary(listOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let unranked = lists.enumerated()
            .filter { rank[$0.element.id] == nil }
            .sorted { ($0.element.createdAt, $1.offset) > ($1.element.createdAt, $0.offset) }
            .map(\.element)
        let ranked = lists.filter { rank[$0.id] != nil }.sorted { rank[$0.id]! < rank[$1.id]! }
        return unranked + ranked
    }

    /// Saves a new order for some of the lists (say, the ones on one tab). The others keep their places.
    func reorder(_ visible: [UUID]) {
        var full = sortedLists.map(\.id)
        let moving = Set(visible)
        var next = visible.makeIterator()
        for i in full.indices where moving.contains(full[i]) {
            if let id = next.next() { full[i] = id }
        }
        listOrder = full
    }

    /// Takes a list off this iPhone at once, but waits before deleting the online copy so it can be undone.
    func removeList(_ id: UUID, undoWindow: Duration = .seconds(6)) {
        guard let list = list(id) else { return }
        if let earlier = recentlyRemoved, earlier.id != id { finishRemoval(of: earlier) }
        lists.removeAll { $0.id == id }
        save()
        recentlyRemoved = list
        pendingRemovals[id]?.cancel()
        pendingRemovals[id] = Task { [weak self] in
            try? await Task.sleep(for: undoWindow)
            guard !Task.isCancelled else { return }
            self?.finishRemoval(of: list)
        }
    }

    /// Brings back the list removed last.
    func undoRemove() {
        guard let list = recentlyRemoved else { return }
        pendingRemovals[list.id]?.cancel()
        pendingRemovals[list.id] = nil
        recentlyRemoved = nil
        if self.list(list.id) == nil {
            lists.append(list)
            save()
        }
    }

    /// Called once a removed list can no longer be brought back (the app cancels its reminders).
    @ObservationIgnored var onListGone: ((Wishlist) -> Void)?

    private func finishRemoval(of list: Wishlist) {
        pendingRemovals[list.id]?.cancel()
        pendingRemovals[list.id] = nil
        if recentlyRemoved?.id == list.id { recentlyRemoved = nil }
        onListGone?(list)
        // Deleting a list you shared also removes the online copy.
        if let share = list.share, let token = share.ownerToken {
            Task { try? await api.unshare(pin: share.pin, ownerToken: token) }
        }
    }

    func list(_ id: UUID) -> Wishlist? {
        lists.first { $0.id == id }
    }

    func addingCount(to id: UUID) -> Int {
        addingTo[id] ?? 0
    }

    func isAdding(to id: UUID) -> Bool {
        (addingTo[id] ?? 0) > 0
    }

    // MARK: Lists

    @discardableResult
    func createList(name: String, occasion: Occasion = .general) -> Wishlist {
        let list = Wishlist(name: Self.cleanName(name), occasion: occasion)
        lists.insert(list, at: 0)
        save()
        return list
    }

    func deleteList(_ id: UUID) async {
        guard let list = list(id) else { return }
        lists.removeAll { $0.id == id }
        save()
        // Deleting a list you shared also removes the online copy.
        if let share = list.share, let token = share.ownerToken {
            try? await api.unshare(pin: share.pin, ownerToken: token)
        }
    }

    func renameList(_ id: UUID, to name: String) async throws {
        guard let list = list(id) else { return }
        let clean = Self.cleanName(name)
        if let share = list.share {
            guard let token = share.ownerToken else { throw APIError.notOwner }
            _ = try await api.rename(pin: share.pin, ownerToken: token, name: clean)
        }
        update(id) { $0.name = clean }
    }

    /// Saves the list's note (trimmed, up to 1,000 characters). On a list you shared, friends see it too.
    func setNotes(_ text: String, for id: UUID) async throws {
        guard let list = list(id) else { return }
        let clean = Self.cleanNotes(text)
        guard clean != list.notes else { return }
        if let share = list.share {
            guard let token = share.ownerToken else { throw APIError.notOwner }
            _ = try await api.setNotes(pin: share.pin, ownerToken: token, notes: clean)
        }
        update(id) { $0.notes = clean }
    }

    static func cleanNotes(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
    }

    func setSurpriseMode(_ on: Bool, for id: UUID) {
        update(id, touch: false) { $0.surpriseMode = on }
    }

    // MARK: Items

    /// Adds a product from pasted text. Never loses the link: if the product can't be read (or the phone is
    /// offline) the item is saved with just its link and can be refreshed later.
    @discardableResult
    func addItem(to id: UUID, text: String) async throws -> ItemStatus {
        guard let url = WishLogic.extractURL(from: text) else { throw APIError.invalidURL }
        guard let list = list(id) else { throw APIError.notFound }
        addingTo[id, default: 0] += 1
        defer { addingTo[id, default: 1] -= 1 }

        if let share = list.share {
            let env = try await api.addItem(pin: share.pin, url: url, shareToFeed: shareToFeed)
            update(id) { l in
                l.items.removeAll { $0.id == env.item.id }
                l.items.insert(env.item, at: 0)
            }
            return env.item.status
        }

        do {
            let env = try await api.preview(url: url, shareToFeed: shareToFeed)
            var item = env.item
            item.id = UUID().uuidString
            item.createdAt = Date()
            update(id) { $0.items.insert(item, at: 0) }
            return item.status
        } catch let error as APIError where error.isNetwork {
            let item = WishItem(url: url, merchant: WishLogic.merchant(from: url), status: .partial)
            update(id) { $0.items.insert(item, at: 0) }
            return .partial
        }
    }

    /// Links from `urls` that are already on the list (compared loosely, see `WishLogic.linkKey`).
    func existingLinks(in id: UUID, among urls: [String]) -> Set<String> {
        guard let list = list(id) else { return [] }
        let keys = Set(list.items.map { WishLogic.linkKey($0.url) })
        return Set(urls.filter { keys.contains(WishLogic.linkKey($0)) })
    }

    /// Imports many links, each as its own item, a few at a time. `onUpdate` reports each link's outcome
    /// as it finishes (nil error = added).
    func importLinks(
        _ urls: [String],
        into id: UUID,
        maxConcurrent: Int = 3,
        onStart: @escaping @MainActor (String) -> Void = { _ in },
        onUpdate: @escaping @MainActor (String, Result<ItemStatus, Error>) -> Void
    ) async {
        var pending = urls[...]
        await withTaskGroup(of: Void.self) { group in
            func startNext() {
                guard let url = pending.popFirst() else { return }
                group.addTask { @MainActor in
                    onStart(url)
                    do {
                        let status = try await self.addItem(to: id, text: url)
                        onUpdate(url, .success(status))
                    } catch {
                        onUpdate(url, .failure(error))
                    }
                }
            }
            for _ in 0..<max(1, maxConcurrent) { startNext() }
            while await group.next() != nil { startNext() }
        }
    }

    func deleteItem(_ itemID: String, from id: UUID) async throws {
        guard let list = list(id) else { return }
        let backup = list.items
        update(id) { $0.items.removeAll { $0.id == itemID } }
        guard let share = list.share else { return }
        do {
            try await api.deleteItem(pin: share.pin, itemID: itemID)
        } catch let error as APIError where error.code == APIError.notFound.code {
            // Already gone on the server.
        } catch {
            update(id, touch: false) { $0.items = backup }
            throw error
        }
    }

    func saveEdits(_ edited: WishItem, in id: UUID) async throws {
        guard let list = list(id) else { return }
        if let share = list.share {
            let patch = ItemPatch.edits(title: edited.title, brand: edited.brand, price: edited.price, note: edited.note)
            let env = try await api.updateItem(pin: share.pin, itemID: edited.id, patch: patch)
            replace(env.item, in: id)
        } else {
            var item = edited
            if let t = item.title, !t.isEmpty { item.status = .full }
            replace(item, in: id)
        }
    }

    static let photoRecheckKey = "wb.photoRecheck.v1"

    /// Gifts saved before 1.7 may show another seller's photo (often the wrong colour). Looks each one up again,
    /// once, keeping only a photo from the same store, or none. Photos the person picked are left alone.
    /// Returns how many photos changed.
    @discardableResult
    func recheckFallbackPhotos() async -> Int {
        guard !defaults.bool(forKey: Self.photoRecheckKey) else { return 0 }
        let todo = lists.flatMap { list in
            list.items.filter { !$0.imagePicked && WishLogic.isShoppingThumb($0.imageURL) }.map { (list.id, $0) }
        }
        var changed = 0
        var failed = false
        for (listID, item) in todo {
            guard let list = list(listID), list.items.contains(where: { $0.id == item.id }) else { continue }
            do {
                if let share = list.share {
                    let env = try await api.refreshItem(pin: share.pin, itemID: item.id, recheckPhoto: true)
                    if env.item.imageURL != item.imageURL { changed += 1 }
                    replace(env.item, in: listID)
                } else {
                    let found = try await api.preview(url: item.url, shareToFeed: false).item
                    guard let current = self.list(listID)?.items.first(where: { $0.id == item.id }), !current.imagePicked else { continue }
                    if found.imageURL != current.imageURL { changed += 1 }
                    update(listID, touch: false) { l in
                        guard let i = l.items.firstIndex(where: { $0.id == item.id }) else { return }
                        l.items[i].imageURL = found.imageURL
                        if (l.items[i].title ?? "").isEmpty, let t = found.title, !t.isEmpty { l.items[i].title = t }
                    }
                }
            } catch {
                failed = true // offline or the server is busy: try again next launch
            }
        }
        if !failed { defaults.set(true, forKey: Self.photoRecheckKey) }
        return changed
    }

    /// Uses a photo the person picked (nil for no photo). Refresh won't replace it.
    func setPhoto(_ url: String?, itemID: String, in id: UUID) async throws {
        guard let list = list(id) else { return }
        if let share = list.share {
            let env = try await api.updateItem(pin: share.pin, itemID: itemID, patch: .photo(url))
            replace(env.item, in: id)
        } else {
            update(id) { l in
                guard let i = l.items.firstIndex(where: { $0.id == itemID }) else { return }
                l.items[i].imageURL = url
                l.items[i].imagePicked = true
            }
        }
    }

    func setClaimed(_ claimed: Bool, itemID: String, in id: UUID) async throws {
        guard let list = list(id) else { return }
        let name = claimName.trimmingCharacters(in: .whitespacesAndNewlines)
        let by: String? = claimed && !name.isEmpty ? String(name.prefix(40)) : nil
        if let share = list.share {
            let env = try await api.updateItem(pin: share.pin, itemID: itemID, patch: .claim(claimed, by: by))
            replace(env.item, in: id)
        } else {
            update(id) { l in
                guard let i = l.items.firstIndex(where: { $0.id == itemID }) else { return }
                l.items[i].claimed = claimed
                l.items[i].claimedBy = by
            }
        }
    }

    /// Reads the product page again. Returns whether anything new was found.
    @discardableResult
    func refreshItem(_ itemID: String, in id: UUID) async throws -> Bool {
        guard let list = list(id), let item = list.items.first(where: { $0.id == itemID }) else { return false }
        if let share = list.share {
            let env = try await api.refreshItem(pin: share.pin, itemID: itemID)
            replace(env.item, in: id)
            return env.updated ?? true
        }
        let found = try await api.preview(url: item.url, shareToFeed: false).item
        var merged = item
        if let v = found.title { merged.title = v }
        if let v = found.brand { merged.brand = v }
        if let v = found.price { merged.price = v }
        if let v = found.imageURL, !item.imagePicked { merged.imageURL = v }
        if let v = found.affiliateURL { merged.affiliateURL = v }
        if let v = found.merchant { merged.merchant = v }
        if merged.title != nil || merged.imageURL != nil { merged.status = .full }
        replace(merged, in: id)
        return found.title != nil || found.imageURL != nil || found.price != nil
    }

    // MARK: Sharing (optional)

    func startSharing(_ id: UUID) async throws {
        guard let list = list(id), list.share == nil else { return }
        let env = try await api.publish(name: list.name, notes: list.notes, items: list.items)
        guard let token = env.ownerToken else { throw APIError.unknown }
        update(id) { l in
            l.share = ShareInfo(pin: env.list.pin, remoteID: env.list.id, ownerToken: token)
            if let items = env.items { l.items = items }
            l.lastSynced = Date()
        }
    }

    /// Owner: deletes the online copy. The list stays on this phone.
    func stopSharing(_ id: UUID) async throws {
        guard let share = list(id)?.share else { return }
        guard let token = share.ownerToken else { throw APIError.notOwner }
        do {
            try await api.unshare(pin: share.pin, ownerToken: token)
        } catch let error as APIError where error.code == APIError.notFound.code {
            // Already removed.
        }
        update(id) { $0.share = nil }
    }

    /// Opens a list someone shared. Returns the local id (reuses it if this phone already has that list).
    func openShared(pin raw: String) async throws -> UUID {
        let pin = raw.filter { $0.isASCII && $0.isNumber }
        guard WishLogic.isValidPin(pin) else { throw APIError.invalidPin }
        if let existing = lists.first(where: { $0.share?.pin == pin }) {
            await sync(existing.id)
            return existing.id
        }
        let env = try await api.open(pin: pin)
        let list = Wishlist(
            name: env.list.name?.isEmpty == false ? env.list.name! : "Shared Wishlist",
            items: env.items ?? [],
            share: ShareInfo(pin: pin, remoteID: env.list.id, ownerToken: nil),
            lastSynced: Date(),
            notes: env.list.notes ?? ""
        )
        lists.insert(list, at: 0)
        save()
        return list.id
    }

    /// Pulls the latest copy of a shared list. Quiet unless asked: used for live sync while a list is open.
    func sync(_ id: UUID, quiet: Bool = true) async {
        guard let share = list(id)?.share else { return }
        do {
            let env = try await api.open(pin: share.pin)
            guard let current = list(id) else { return }
            let name = env.list.name?.isEmpty == false ? env.list.name! : current.name
            let items = env.items ?? current.items
            // This phone writes the owner's note; everyone else takes the online one.
            let notes = share.isOwner ? current.notes : (env.list.notes ?? "")
            if items != current.items || name != current.name || notes != current.notes {
                update(id, touch: false) { l in
                    l.name = name
                    l.items = items
                    l.notes = notes
                }
            }
            update(id, touch: false) { $0.lastSynced = Date() }
        } catch let error as APIError where error.code == APIError.notFound.code {
            update(id, touch: false) { $0.share = nil }
            show("This list is no longer shared. Your copy stays on this iPhone.", .info)
        } catch {
            if !quiet { show(error) }
        }
    }

    // MARK: Feed

    func loadGifts() async {
        do {
            let env = try await api.latestGifts()
            giftsEnabled = env.enabled
            gifts = env.gifts
        } catch {
            // The feed is optional; keep what we have.
        }
    }

    // MARK: Toasts

    func show(_ text: String, _ kind: ToastMessage.Kind = .info) {
        toast = ToastMessage(text: text, kind: kind)
    }

    func show(_ error: Error) {
        show((error as? APIError)?.message ?? APIError.unknown.message, .error)
    }

    // MARK: Storage

    private func replace(_ item: WishItem, in id: UUID) {
        update(id) { l in
            if let i = l.items.firstIndex(where: { $0.id == item.id }) {
                l.items[i] = item
            } else {
                l.items.insert(item, at: 0)
            }
        }
    }

    private func update(_ id: UUID, touch: Bool = true, _ change: (inout Wishlist) -> Void) {
        guard let i = lists.firstIndex(where: { $0.id == id }) else { return }
        change(&lists[i])
        if touch { lists[i].updatedAt = Date() }
        save()
    }

    func save() {
        do {
            let data = try WBJSON.encoder.encode(lists)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            publishSummaries()
        } catch {
            #if DEBUG
            print("Wishbone: could not save lists: \(error)")
            #endif
        }
    }

    /// Lets the share sheet offer the lists by name.
    private func publishSummaries() {
        inbox?.writeLists(sortedLists.map(\.summary))
    }

    // MARK: Links from the share sheet

    /// The list shared links should go into, or nil when the person needs to choose.
    /// With no lists yet, one is created; with exactly one, it is used.
    func importTarget(for pending: PendingImport) -> UUID? {
        if let id = pending.listID, list(id) != nil { return id }
        if lists.isEmpty { return createList(name: "").id }
        if lists.count == 1 { return lists[0].id }
        return nil
    }

    /// Imports links from the share sheet, skipping ones the list already has.
    /// Returns how many were added and how many were already there.
    @discardableResult
    func receive(_ urls: [String], into id: UUID) async -> (added: Int, skipped: Int) {
        let already = existingLinks(in: id, among: urls)
        let fresh = urls.filter { !already.contains($0) }
        var added = 0
        await importLinks(fresh, into: id) { _, result in
            if case .success = result { added += 1 }
        }
        inbox?.lastListID = id
        return (added, urls.count - fresh.count)
    }

    static func load(from url: URL) -> [Wishlist] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? WBJSON.decoder.decode([Wishlist].self, from: data)) ?? []
    }

    static func cleanName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "My Wishlist" : String(trimmed.prefix(60))
    }
}
