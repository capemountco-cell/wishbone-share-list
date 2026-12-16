import XCTest
@testable import Wishbone

/// Stands in for the wishbone-api server.
final class MockServer: URLProtocol {
    static var handler: ((String, [String: Any]) throws -> (Int, Any))?
    static var calls: [String] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body = Self.bodyData(request).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        let action = body["action"] as? String ?? ""
        Self.calls.append(action)
        do {
            guard let handler = Self.handler else { throw URLError(.badServerResponse) }
            let (status, json) = try handler(action, body)
            let data = try JSONSerialization.data(withJSONObject: json)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func bodyData(_ request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        return data
    }
}

@MainActor
final class StoreTests: XCTestCase {
    private var fileURL: URL!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("wb-\(UUID().uuidString).json")
        defaults = UserDefaults(suiteName: "wb-tests-\(UUID().uuidString)")
        MockServer.calls = []
        MockServer.handler = nil
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func makeStore() -> WishlistStore {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockServer.self]
        let api = APIClient(baseURL: URL(string: "https://example.test/wishbone-api")!, key: "test", session: URLSession(configuration: config))
        return WishlistStore(api: api, fileURL: fileURL, defaults: defaults)
    }

    nonisolated static func itemJSON(id: String = "srv-1", url: String = "https://shop.test/p/1", title: String? = "Scarf", price: Double? = 30, claimed: Bool = false) -> [String: Any] {
        [
            "id": id, "url": url,
            "title": title.map { $0 as Any } ?? NSNull(),
            "price": price.map { $0 as Any } ?? NSNull(),
            "image_url": "https://shop.test/i.jpg", "status": title == nil ? "partial" : "full",
            "claimed": claimed, "created_at": "2026-12-15T17:27:06.985895+00:00",
        ]
    }

    func testCreateListPersistsOnDevice() async {
        let store = makeStore()
        let list = store.createList(name: "  ")
        XCTAssertEqual(list.name, "My Wishlist")
        let reloaded = makeStore()
        XCTAssertEqual(reloaded.lists.map(\.id), [list.id])
        XCTAssertTrue(MockServer.calls.isEmpty, "Creating a list must not touch the server")
    }

    func testAddItemToLocalListUsesPreviewOnly() async throws {
        MockServer.handler = { action, body in
            XCTAssertEqual(action, "preview")
            XCTAssertEqual(body["url"] as? String, "https://shop.test/p/1")
            return (200, ["status": "full", "item": StoreTests.itemJSON()])
        }
        let store = makeStore()
        let list = store.createList(name: "Birthday")
        let status = try await store.addItem(to: list.id, text: "look https://shop.test/p/1 !")
        XCTAssertEqual(status, .full)
        let item = try XCTUnwrap(store.list(list.id)?.items.first)
        XCTAssertEqual(item.title, "Scarf")
        XCTAssertNotEqual(item.id, "srv-1", "Local items get their own id")
        XCTAssertEqual(makeStore().list(list.id)?.items.count, 1, "Saved to disk")
    }

    func testAddItemOfflineKeepsTheLink() async throws {
        MockServer.handler = { _, _ in throw URLError(.notConnectedToInternet) }
        let store = makeStore()
        let list = store.createList(name: "Offline")
        let status = try await store.addItem(to: list.id, text: "https://www.rei.com/product/123")
        XCTAssertEqual(status, .partial)
        let item = try XCTUnwrap(store.list(list.id)?.items.first)
        XCTAssertEqual(item.url, "https://www.rei.com/product/123")
        XCTAssertEqual(item.merchant, "Rei")
        XCTAssertEqual(item.status, .partial)
    }

    func testAddItemRejectsNonLinks() async {
        let store = makeStore()
        let list = store.createList(name: "X")
        do {
            try await store.addItem(to: list.id, text: "socks")
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(error as? APIError, .invalidURL)
        }
        XCTAssertTrue(MockServer.calls.isEmpty)
    }

    func testServerErrorMessageIsShown() async {
        MockServer.handler = { _, _ in (400, ["error": "That doesn't look like a product link.", "code": "E_URL_INVALID"]) }
        let store = makeStore()
        let list = store.createList(name: "X")
        do {
            try await store.addItem(to: list.id, text: "https://a.test/x")
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual((error as? APIError)?.code, "E_URL_INVALID")
        }
    }

    func testLocalEditsClaimsAndDelete() async throws {
        let store = makeStore()
        var list = store.createList(name: "Mine")
        MockServer.handler = { _, _ in (200, ["status": "partial", "item": StoreTests.itemJSON(title: nil, price: nil)]) }
        try await store.addItem(to: list.id, text: "https://shop.test/p/1")
        list = try XCTUnwrap(store.list(list.id))
        var item = try XCTUnwrap(list.items.first)
        XCTAssertEqual(item.status, .partial)

        item.title = "Wool Scarf"
        item.price = 42
        try await store.saveEdits(item, in: list.id)
        XCTAssertEqual(store.list(list.id)?.items.first?.title, "Wool Scarf")
        XCTAssertEqual(store.list(list.id)?.items.first?.status, .full)

        store.claimName = "Ana"
        try await store.setClaimed(true, itemID: item.id, in: list.id)
        XCTAssertEqual(store.list(list.id)?.items.first?.claimedBy, "Ana")
        XCTAssertEqual(WishLogic.totals(store.list(list.id)!.items).remaining, 0)

        let callsBefore = MockServer.calls.count
        try await store.deleteItem(item.id, from: list.id)
        XCTAssertEqual(store.list(list.id)?.items.count, 0)
        XCTAssertEqual(MockServer.calls.count, callsBefore, "Local edits never call the server")
    }

    func testPickedPhotoSurvivesRefresh() async throws {
        let store = makeStore()
        let list = store.createList(name: "Mine")
        MockServer.handler = { _, _ in (200, ["status": "full", "item": StoreTests.itemJSON()]) }
        try await store.addItem(to: list.id, text: "https://shop.test/p/1")
        let item = try XCTUnwrap(store.list(list.id)?.items.first)
        XCTAssertFalse(item.imagePicked)

        let calls = MockServer.calls.count
        try await store.setPhoto("https://shop.test/right-colour.jpg", itemID: item.id, in: list.id)
        XCTAssertEqual(MockServer.calls.count, calls, "a device list changes its photo without the server")
        XCTAssertEqual(makeStore().list(list.id)?.items.first?.imageURL, "https://shop.test/right-colour.jpg", "saved to disk")

        try await store.refreshItem(item.id, in: list.id)
        let after = try XCTUnwrap(store.list(list.id)?.items.first)
        XCTAssertEqual(after.imageURL, "https://shop.test/right-colour.jpg", "Refresh keeps the photo the person picked")
        XCTAssertTrue(after.imagePicked)
    }

    func testOldFallbackPhotosAreRecheckedOnce() async throws {
        let thumb = "https://encrypted-tbn2.gstatic.com/shopping?q=tbn:old"
        var serverImage: Any = "https://static.zara.test/right.jpg"
        var adding = true
        MockServer.handler = { action, body in
            if !adding, action == "preview", body["url"] as? String == "https://www.zara.test/p/1" {
                var item = StoreTests.itemJSON(url: "https://www.zara.test/p/1")
                item["image_url"] = serverImage
                return (200, ["status": "full", "item": item])
            }
            var item = StoreTests.itemJSON(url: body["url"] as? String ?? "")
            item["image_url"] = thumb
            return (200, ["status": "full", "item": item])
        }
        let store = makeStore()
        let list = store.createList(name: "Clothes")
        try await store.addItem(to: list.id, text: "https://www.zara.test/p/1")
        try await store.addItem(to: list.id, text: "https://www.zara.test/p/2")
        let picked = try XCTUnwrap(store.list(list.id)?.items.first { $0.url.hasSuffix("/p/2") })
        try await store.setPhoto(thumb, itemID: picked.id, in: list.id)
        adding = false

        let calls = MockServer.calls.count
        let changed = await store.recheckFallbackPhotos()
        XCTAssertEqual(changed, 1)
        XCTAssertEqual(MockServer.calls.count, calls + 1, "only the photo nobody picked is looked up")
        let items = try XCTUnwrap(store.list(list.id)?.items)
        XCTAssertEqual(items.first { $0.url.hasSuffix("/p/1") }?.imageURL, "https://static.zara.test/right.jpg")
        XCTAssertEqual(items.first { $0.url.hasSuffix("/p/2") }?.imageURL, thumb, "a picked photo is kept")

        // Done once: a later launch doesn't search again.
        serverImage = NSNull()
        let again = await makeStore().recheckFallbackPhotos()
        XCTAssertEqual(again, 0)
        XCTAssertEqual(MockServer.calls.count, calls + 1)
    }

    func testRecheckWithNoSameStorePhotoShowsNoneAndRetriesWhenOffline() async throws {
        let thumb = "https://encrypted-tbn0.gstatic.com/shopping?q=tbn:other-seller"
        var offline = true
        MockServer.handler = { action, _ in
            var item = StoreTests.itemJSON()
            if action == "add_item" || MockServer.calls.count <= 1 {
                item["image_url"] = thumb
                return (200, ["status": "full", "item": item])
            }
            if offline { throw URLError(.notConnectedToInternet) }
            item["image_url"] = NSNull()
            return (200, ["status": "full", "item": item])
        }
        let store = makeStore()
        let list = store.createList(name: "Clothes")
        try await store.addItem(to: list.id, text: "https://shop.test/p/1")
        XCTAssertEqual(store.list(list.id)?.items.first?.imageURL, thumb)

        let whileOffline = await store.recheckFallbackPhotos()
        XCTAssertEqual(whileOffline, 0)
        XCTAssertEqual(store.list(list.id)?.items.first?.imageURL, thumb, "unchanged while offline")

        offline = false
        let online = await store.recheckFallbackPhotos()
        XCTAssertEqual(online, 1, "tried again on the next launch")
        XCTAssertNil(store.list(list.id)?.items.first?.imageURL, "the gift icon instead of another seller's photo")
    }

    func testShoppingThumbDetection() async {
        XCTAssertTrue(WishLogic.isShoppingThumb("https://encrypted-tbn2.gstatic.com/shopping?q=tbn:x"))
        XCTAssertFalse(WishLogic.isShoppingThumb("https://static.zara.net/photos/1.jpg"))
        XCTAssertFalse(WishLogic.isShoppingThumb(nil))
    }

    func testPickPhotoOnSharedListAndLoadChoices() async throws {
        MockServer.handler = { action, body in
            switch action {
            case "open_list":
                return (200, ["list": ["id": "r9", "pin": "123456", "name": "Mom's List"], "items": [StoreTests.itemJSON()]])
            case "update_item":
                XCTAssertEqual(body["imageUrl"] as? String, "https://shop.test/b.jpg")
                var item = StoreTests.itemJSON()
                item["image_url"] = "https://shop.test/b.jpg"
                item["image_picked"] = true
                return (200, ["item": item])
            case "photos":
                XCTAssertEqual(body["url"] as? String, "https://shop.test/p/1")
                XCTAssertEqual(body["title"] as? String, "Scarf")
                return (200, ["photos": [["url": "https://shop.test/a.jpg", "source": "Shop"], ["url": "https://shop.test/b.jpg", "source": "Shop"]]])
            default:
                XCTFail("Unexpected \(action)")
                return (500, [:])
            }
        }
        let store = makeStore()
        let id = try await store.openShared(pin: "123456")
        let choices = try await store.api.photos(url: "https://shop.test/p/1", title: "Scarf").photos
        XCTAssertEqual(choices.map(\.url), ["https://shop.test/a.jpg", "https://shop.test/b.jpg"])

        try await store.setPhoto(choices[1].url, itemID: "srv-1", in: id)
        let item = try XCTUnwrap(store.list(id)?.items.first)
        XCTAssertEqual(item.imageURL, "https://shop.test/b.jpg")
        XCTAssertTrue(item.imagePicked)
    }

    func testStartSharingThenStopSharing() async throws {
        MockServer.handler = { action, body in
            switch action {
            case "publish_list":
                XCTAssertEqual(body["name"] as? String, "Wedding")
                XCTAssertEqual((body["items"] as? [Any])?.count, 0)
                return (200, ["list": ["id": "remote-1", "pin": "554121", "name": "Wedding"], "items": [], "ownerToken": "secret"])
            case "unshare_list":
                XCTAssertEqual(body["ownerToken"] as? String, "secret")
                return (200, ["ok": true])
            default:
                XCTFail("Unexpected \(action)")
                return (500, [:])
            }
        }
        let store = makeStore()
        let list = store.createList(name: "Wedding")
        try await store.startSharing(list.id)
        let share = try XCTUnwrap(store.list(list.id)?.share)
        XCTAssertEqual(share.pin, "554121")
        XCTAssertTrue(share.isOwner)

        try await store.stopSharing(list.id)
        XCTAssertNil(store.list(list.id)?.share)
        XCTAssertNotNil(store.list(list.id), "The list stays on the phone")
    }

    func testNotesStayOnDeviceThenShareAndSyncToFriends() async throws {
        var remoteNotes = ""
        MockServer.handler = { action, body in
            switch action {
            case "publish_list":
                remoteNotes = body["notes"] as? String ?? ""
                return (200, ["list": ["id": "r1", "pin": "777111", "name": "Bre", "notes": remoteNotes], "items": [], "ownerToken": "tok"])
            case "set_list_notes":
                XCTAssertEqual(body["ownerToken"] as? String, "tok")
                remoteNotes = body["notes"] as? String ?? ""
                return (200, ["list": ["id": "r1", "pin": "777111", "name": "Bre", "notes": remoteNotes]])
            case "open_list":
                return (200, ["list": ["id": "r1", "pin": "777111", "name": "Bre", "notes": remoteNotes], "items": []])
            default:
                XCTFail("Unexpected \(action)")
                return (500, [:])
            }
        }
        let store = makeStore()
        let list = store.createList(name: "Bre")
        let before = MockServer.calls.count
        try await store.setNotes("  Shoe size 7.5\n", for: list.id)
        XCTAssertEqual(store.list(list.id)?.notes, "Shoe size 7.5", "trimmed")
        XCTAssertEqual(MockServer.calls.count, before, "a private list's note never leaves the phone")
        XCTAssertEqual(makeStore().list(list.id)?.notes, "Shoe size 7.5", "saved to disk")

        try await store.startSharing(list.id)
        XCTAssertEqual(remoteNotes, "Shoe size 7.5", "sharing sends the note")
        try await store.setNotes("Shoe size 7.5 · ring 6", for: list.id)
        XCTAssertEqual(remoteNotes, "Shoe size 7.5 · ring 6")

        let friendFile = FileManager.default.temporaryDirectory.appendingPathComponent("friend-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: friendFile) }
        let friend = WishlistStore(api: store.api, fileURL: friendFile, defaults: UserDefaults(suiteName: "friend-\(UUID())")!)
        let friendID = try await friend.openShared(pin: "777111")
        XCTAssertEqual(friend.list(friendID)?.notes, "Shoe size 7.5 · ring 6", "friends see the note")
        remoteNotes = ""
        await friend.sync(friendID)
        XCTAssertEqual(friend.list(friendID)?.notes, "", "a cleared note clears for friends")
    }

    func testOpenSharedListAndSync() async throws {
        var serverItems: [[String: Any]] = [StoreTests.itemJSON()]
        MockServer.handler = { action, body in
            XCTAssertEqual(action, "open_list")
            XCTAssertEqual(body["pin"] as? String, "123456")
            return (200, ["list": ["id": "r9", "pin": "123456", "name": "Mom's List"], "items": serverItems])
        }
        let store = makeStore()
        let id = try await store.openShared(pin: "123 456")
        let list = try XCTUnwrap(store.list(id))
        XCTAssertEqual(list.name, "Mom's List")
        XCTAssertFalse(list.share?.isOwner ?? true)
        XCTAssertEqual(list.items.count, 1)

        // Opening the same PIN again reuses the list.
        serverItems.append(StoreTests.itemJSON(id: "srv-2", url: "https://shop.test/p/2", title: "Hat", price: 15, claimed: true))
        let again = try await store.openShared(pin: "123456")
        XCTAssertEqual(again, id)
        XCTAssertEqual(store.lists.count, 1)
        XCTAssertEqual(store.list(id)?.items.count, 2)
    }

    func testRenameSharedListNeedsOwnership() async throws {
        MockServer.handler = { _, _ in (200, ["list": ["id": "r9", "pin": "123456", "name": "Theirs"], "items": []]) }
        let store = makeStore()
        let id = try await store.openShared(pin: "123456")
        do {
            try await store.renameList(id, to: "Mine now")
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(error as? APIError, .notOwner)
        }
        XCTAssertEqual(store.list(id)?.name, "Theirs")
    }

    func testSyncDetectsUnsharedList() async throws {
        var exists = true
        MockServer.handler = { _, _ in
            exists
                ? (200, ["list": ["id": "r9", "pin": "123456", "name": "Gone soon"], "items": []])
                : (404, ["error": "No wishlist has that PIN.", "code": "E_NOT_FOUND"])
        }
        let store = makeStore()
        let id = try await store.openShared(pin: "123456")
        exists = false
        await store.sync(id)
        XCTAssertNil(store.list(id)?.share, "Becomes a device-only copy")
        XCTAssertNotNil(store.toast)
    }

    func testInvalidPinNeverCallsServer() async {
        let store = makeStore()
        do {
            _ = try await store.openShared(pin: "12")
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(error as? APIError, .invalidPin)
        }
        XCTAssertTrue(MockServer.calls.isEmpty)
    }

    func testSettingsPersist() async {
        let store = makeStore()
        store.claimName = "Jo"
        store.shareToFeed = true
        let again = makeStore()
        XCTAssertEqual(again.claimName, "Jo")
        XCTAssertTrue(again.shareToFeed)
    }
}

extension StoreTests {
    func testImportLinksAddsEachAsItsOwnItem() async throws {
        let counter = InFlightCounter()
        MockServer.handler = { action, body in
            XCTAssertEqual(action, "preview")
            let url = body["url"] as? String ?? ""
            counter.enter()
            Thread.sleep(forTimeInterval: 0.05)
            counter.leave()
            if url.contains("bad") { return (400, ["error": "That doesn't look like a product link.", "code": "E_URL_INVALID"]) }
            let partial = url.contains("blocked")
            return (200, ["item": StoreTests.itemJSON(id: "x", url: url, title: partial ? nil : "Thing", price: partial ? nil : 10)])
        }
        let store = makeStore()
        let list = store.createList(name: "Batch")
        let urls = ["https://a.test/1", "https://b.test/2", "https://blocked.test/3", "https://bad.test/4", "https://c.test/5"]
        var started: [String] = []
        var results: [String: String] = [:]
        await store.importLinks(urls, into: list.id, maxConcurrent: 2, onStart: { started.append($0) }) { url, result in
            switch result {
            case .success(let status): results[url] = status.rawValue
            case .failure: results[url] = "failed"
            }
        }
        XCTAssertEqual(Set(started), Set(urls))
        XCTAssertEqual(results.count, 5)
        XCTAssertEqual(results["https://blocked.test/3"], "partial")
        XCTAssertEqual(results["https://a.test/1"], "full")
        let items = try XCTUnwrap(store.list(list.id)).items
        XCTAssertEqual(items.count, 4, "Every working link becomes its own item")
        XCTAssertEqual(Set(items.map(\.id)).count, 4, "Each item gets its own id")
        XCTAssertLessThanOrEqual(counter.max, 2)
        XCTAssertFalse(store.isAdding(to: list.id))
        XCTAssertEqual(store.existingLinks(in: list.id, among: ["https://www.a.test/1/", "https://z.test/9"]), ["https://www.a.test/1/"])
    }
}

final class InFlightCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var current = 0
    private(set) var max = 0
    func enter() { lock.lock(); current += 1; max = Swift.max(max, current); lock.unlock() }
    func leave() { lock.lock(); current -= 1; lock.unlock() }
}

extension StoreTests {
    func testStorePublishesListsForShareSheet() async throws {
        let store = makeStore()
        let inbox = ShareInbox(directory: FileManager.default.temporaryDirectory.appendingPathComponent("inbox-\(UUID().uuidString)"))
        store.inbox = inbox
        let list = store.createList(name: "Holidays")
        XCTAssertEqual(inbox.readLists().map(\.name), ["Holidays"])
        XCTAssertEqual(inbox.readLists().first?.id, list.id)
    }

    func testImportTargetChoosesSensibly() async {
        let store = makeStore()
        // No lists yet: one is made.
        let first = store.importTarget(for: PendingImport(urls: ["https://a.com/1"]))
        XCTAssertNotNil(first)
        XCTAssertEqual(store.lists.count, 1)
        // One list: it's used.
        XCTAssertEqual(store.importTarget(for: PendingImport(urls: ["https://a.com/1"])), first)
        // Several lists: ask, unless the share sheet named one that still exists.
        let second = store.createList(name: "Two")
        XCTAssertNil(store.importTarget(for: PendingImport(urls: ["https://a.com/1"])))
        XCTAssertEqual(store.importTarget(for: PendingImport(urls: ["https://a.com/1"], listID: second.id)), second.id)
        XCTAssertNil(store.importTarget(for: PendingImport(urls: ["https://a.com/1"], listID: UUID())))
    }

    func testReceiveSkipsLinksAlreadyOnList() async throws {
        MockServer.handler = { _, body in
            (200, ["item": StoreTests.itemJSON(id: "x", url: body["url"] as? String ?? "")])
        }
        let store = makeStore()
        let list = store.createList(name: "Gifts")
        var result = await store.receive(["https://shop.test/p/1"], into: list.id)
        XCTAssertEqual(result.added, 1)
        result = await store.receive(["https://www.shop.test/p/1?utm_source=share", "https://shop.test/p/2"], into: list.id)
        XCTAssertEqual(result.added, 1)
        XCTAssertEqual(result.skipped, 1)
        XCTAssertEqual(store.list(list.id)?.items.count, 2)
    }
}

@MainActor
final class ListOrderTests: XCTestCase {
    private var defaults: UserDefaults!
    private var fileURL: URL!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "order-\(UUID().uuidString)")
        fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("order-\(UUID().uuidString).json")
    }

    private func makeStore() -> WishlistStore {
        WishlistStore(api: APIClient(baseURL: URL(string: "https://example.test/api")!, key: "test"), fileURL: fileURL, defaults: defaults)
    }

    func testNewListsComeFirstAndDraggedOrderSticks() async {
        let store = makeStore()
        let a = store.createList(name: "A")
        let b = store.createList(name: "B")
        let c = store.createList(name: "C")
        XCTAssertEqual(store.sortedLists.map(\.name), ["C", "B", "A"])

        store.reorder([a.id, c.id, b.id])
        XCTAssertEqual(store.sortedLists.map(\.name), ["A", "C", "B"])

        // Saved across launches.
        XCTAssertEqual(makeStore().sortedLists.map(\.name), ["A", "C", "B"])

        // A new list goes on top; the rest keep their order.
        _ = store.createList(name: "D")
        XCTAssertEqual(store.sortedLists.map(\.name), ["D", "A", "C", "B"])
    }

    func testReorderingASubsetKeepsOtherListsInPlace() async {
        let store = makeStore()
        let a = store.createList(name: "A")
        let b = store.createList(name: "B")
        let c = store.createList(name: "C")
        store.reorder([c.id, b.id, a.id])            // C B A
        store.reorder([a.id, c.id])                    // only A and C swap places
        XCTAssertEqual(store.sortedLists.map(\.name), ["A", "B", "C"])
    }

    func testRemoveCanBeUndone() async {
        let store = makeStore()
        let a = store.createList(name: "A")
        let b = store.createList(name: "B")
        store.reorder([a.id, b.id])

        store.removeList(a.id)
        XCTAssertEqual(store.sortedLists.map(\.name), ["B"])
        XCTAssertEqual(store.recentlyRemoved?.id, a.id)
        XCTAssertEqual(makeStore().lists.count, 1, "removal is saved right away")

        store.undoRemove()
        XCTAssertNil(store.recentlyRemoved)
        XCTAssertEqual(store.sortedLists.map(\.name), ["A", "B"], "comes back in its old place")
        XCTAssertEqual(makeStore().lists.count, 2)
    }

    func testUndoWindowCloses() async throws {
        let store = makeStore()
        let a = store.createList(name: "A")
        var gone: [UUID] = []
        store.onListGone = { gone.append($0.id) }
        store.removeList(a.id, undoWindow: .milliseconds(50))
        XCTAssertTrue(gone.isEmpty, "nothing is final while undo is offered")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertNil(store.recentlyRemoved)
        XCTAssertEqual(gone, [a.id], "the app hears once the list is gone for good")
        store.undoRemove()
        XCTAssertTrue(store.lists.isEmpty)
    }
}
