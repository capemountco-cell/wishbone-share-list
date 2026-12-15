import XCTest
@testable import Wishbone

final class ShareInboxTests: XCTestCase {
    private func makeInbox() -> ShareInbox {
        ShareInbox(directory: FileManager.default.temporaryDirectory.appendingPathComponent("inbox-\(UUID().uuidString)"))
    }

    func testAppendThenDrainEmptiesInbox() {
        let inbox = makeInbox()
        let list = UUID()
        inbox.append(PendingImport(urls: ["https://a.com/1"], listID: list))
        inbox.append(PendingImport(urls: ["https://b.com/2", "https://c.com/3"], listID: nil))
        XCTAssertTrue(inbox.hasPending)
        let drained = inbox.drain()
        XCTAssertEqual(drained.map(\.urls), [["https://a.com/1"], ["https://b.com/2", "https://c.com/3"]])
        XCTAssertEqual(drained.first?.listID, list)
        XCTAssertFalse(inbox.hasPending)
        XCTAssertEqual(inbox.drain(), [])
    }

    func testListSummariesAndLastList() {
        let inbox = makeInbox()
        let summary = ListSummary(id: UUID(), name: "Birthday", itemCount: 3, isShared: true)
        inbox.writeLists([summary])
        XCTAssertEqual(inbox.readLists(), [summary])
        XCTAssertNil(inbox.lastListID)
        inbox.lastListID = summary.id
        XCTAssertEqual(inbox.lastListID, summary.id)
    }

    func testImportLinkRoundTrip() throws {
        let id = UUID()
        let urls = ["https://www.target.com/p/x/-/A-1?color=red&size=M", "https://etsy.com/listing/2/wallet"]
        let link = try XCTUnwrap(WishLogic.importLink(urls: urls, listID: id))
        XCTAssertEqual(link.scheme, "wishbone")
        let back = try XCTUnwrap(WishLogic.pendingImport(fromDeepLink: link))
        XCTAssertEqual(back.urls, urls)
        XCTAssertEqual(back.listID, id)

        let bare = try XCTUnwrap(WishLogic.importLink(urls: [], listID: nil))
        XCTAssertEqual(WishLogic.pendingImport(fromDeepLink: bare)?.urls, [])
        XCTAssertNil(WishLogic.pendingImport(fromDeepLink: URL(string: "wishbone://list/123456")!))
        XCTAssertNil(WishLogic.pin(fromDeepLink: bare))
    }
}
