import XCTest
@testable import Wishbone

final class WishLogicTests: XCTestCase {
    func testExtractURLFindsLinkInSharedText() {
        let text = "Check this out! https://www.target.com/p/stanley-tumbler/-/A-88843591 so cute"
        XCTAssertEqual(WishLogic.extractURL(from: text), "https://www.target.com/p/stanley-tumbler/-/A-88843591")
    }

    func testExtractURLHandlesBareDomainAndSmartQuotes() {
        XCTAssertEqual(WishLogic.extractURL(from: " \u{201C}amazon.com/dp/B0D1XD1ZV3\u{201D} "), "https://amazon.com/dp/B0D1XD1ZV3")
    }

    func testExtractURLUpgradesHTTP() {
        XCTAssertEqual(WishLogic.extractURL(from: "http://shop.example.com/products/mug"), "https://shop.example.com/products/mug")
    }

    func testExtractURLRejectsPlainText() {
        XCTAssertNil(WishLogic.extractURL(from: "birthday ideas"))
        XCTAssertNil(WishLogic.extractURL(from: "   "))
        XCTAssertNil(WishLogic.extractURL(from: "mailto:me@example.com"))
    }

    func testCleanBrandRemovesFromAndTitleCases() {
        XCTAssertEqual(WishLogic.cleanBrand("from eBay"), "Ebay")
        XCTAssertEqual(WishLogic.cleanBrand("NIKE"), "Nike")
        XCTAssertEqual(WishLogic.cleanBrand("the north face"), "The North Face")
        XCTAssertNil(WishLogic.cleanBrand("  "))
        XCTAssertNil(WishLogic.cleanBrand(nil))
    }

    func testMerchantFromURL() {
        XCTAssertEqual(WishLogic.merchant(from: "https://m.ebay.com/itm/1"), "Ebay")
        XCTAssertEqual(WishLogic.merchant(from: "https://www.revolve.com/dress"), "Revolve")
        XCTAssertNil(WishLogic.merchant(from: "not a url"))
    }

    func testPriceFormattingAndParsing() {
        XCTAssertEqual(WishLogic.formatPrice(1299.5), "$1,299.50")
        XCTAssertNil(WishLogic.formatPrice(nil))
        XCTAssertNil(WishLogic.formatPrice(0))
        XCTAssertEqual(WishLogic.formatTotal(0), "$0.00")
        XCTAssertEqual(WishLogic.formatShortTotal(0), "$0")
        XCTAssertEqual(WishLogic.formatShortTotal(845.5), "$846")
        XCTAssertEqual(WishLogic.formatShortTotal(999.6), "$1k")
        XCTAssertEqual(WishLogic.formatShortTotal(2056.48), "$2k")
        XCTAssertEqual(WishLogic.formatShortTotal(12_600), "$13k")
        XCTAssertEqual(WishLogic.formatShortTotal(999_400), "$999k")
        XCTAssertEqual(WishLogic.formatShortTotal(1_000_000), "$1M")
        XCTAssertEqual(WishLogic.formatShortTotal(1_240_000), "$1.2M")
        XCTAssertEqual(WishLogic.parsePrice("$1,299.999"), 1300.0)
        XCTAssertEqual(WishLogic.parsePrice("49.9"), 49.9)
        XCTAssertNil(WishLogic.parsePrice(""))
    }

    func testTotalsCountClaims() {
        let items = [
            WishItem(url: "https://a.com/1", price: 10),
            WishItem(url: "https://a.com/2", price: 25.5, claimed: true),
            WishItem(url: "https://a.com/3"),
        ]
        let t = WishLogic.totals(items)
        XCTAssertEqual(t.total, 35.5, accuracy: 0.001)
        XCTAssertEqual(t.remaining, 10, accuracy: 0.001)
        XCTAssertEqual(t.claimedCount, 1)
    }

    func testSorting() {
        let now = Date()
        let a = WishItem(id: "a", url: "https://a.com", price: 20, createdAt: now.addingTimeInterval(-30))
        let b = WishItem(id: "b", url: "https://b.com", price: nil, createdAt: now)
        let c = WishItem(id: "c", url: "https://c.com", price: 99, createdAt: now.addingTimeInterval(-60))
        XCTAssertEqual(WishLogic.sorted([a, b, c], by: .priceHighToLow).map(\.id), ["c", "a", "b"])
        XCTAssertEqual(WishLogic.sorted([a, b, c], by: .priceLowToHigh).map(\.id), ["a", "c", "b"])
        XCTAssertEqual(WishLogic.sorted([a, b, c], by: .newest).map(\.id), ["b", "a", "c"])
    }

    func testPinValidation() {
        XCTAssertTrue(WishLogic.isValidPin("123456"))
        XCTAssertFalse(WishLogic.isValidPin("12345"))
        XCTAssertFalse(WishLogic.isValidPin("12345a"))
        XCTAssertFalse(WishLogic.isValidPin("١٢٣٤٥٦")) // non-ASCII digits
    }

    func testDeepLinks() {
        let url = WishLogic.shareURL(pin: "554121")
        XCTAssertEqual(url.absoluteString, "wishbone://list/554121")
        XCTAssertEqual(WishLogic.pin(fromDeepLink: url), "554121")
        XCTAssertNil(WishLogic.pin(fromDeepLink: URL(string: "wishbone://list/12")!))
        XCTAssertNil(WishLogic.pin(fromDeepLink: URL(string: "https://example.com/list/123456")!))
    }

    func testShareMessageContainsPinAndLink() {
        let message = WishLogic.shareMessage(listName: "Birthday", pin: "123456")
        XCTAssertTrue(message.contains("123456"))
        XCTAssertTrue(message.contains("wishbone://list/123456"))
        XCTAssertTrue(message.contains("Birthday"))
    }

    func testItemDisplayFallbacks() {
        let item = WishItem(url: "https://www.allbirds.com/products/runner", affiliateURL: nil, merchant: "allbirds")
        XCTAssertEqual(item.displayBrand, "Allbirds")
        XCTAssertEqual(item.displayTitle, "allbirds.com")
        XCTAssertEqual(item.openURL?.absoluteString, "https://www.allbirds.com/products/runner")

        let amazon = WishItem(url: "https://www.amazon.com/dp/B0D1XD1ZV3", affiliateURL: "https://www.amazon.com/dp/B0D1XD1ZV3?tag=wishbone05-20", title: "AirPods")
        XCTAssertEqual(amazon.openURL?.absoluteString, "https://www.amazon.com/dp/B0D1XD1ZV3?tag=wishbone05-20")
    }
}

final class ModelCodingTests: XCTestCase {
    func testDecodesServerItemWithMicroseconds() throws {
        let json = """
        {"id":"ed68bf01","list_id":"529d","url":"https://a.com/p","affiliate_url":null,"merchant":"A","title":"Mug",
         "brand":null,"price":"12.50","image_url":"https://a.com/i.jpg","status":"full","claimed":true,"claimed_by":"Sam",
         "note":null,"created_at":"2026-12-15T17:27:06.985895+00:00","updated_at":"2026-12-15T17:27:06.985895+00:00"}
        """
        let item = try WBJSON.decoder.decode(WishItem.self, from: Data(json.utf8))
        XCTAssertEqual(item.id, "ed68bf01")
        XCTAssertEqual(item.price, 12.5)
        XCTAssertEqual(item.claimedBy, "Sam")
        XCTAssertTrue(item.claimed)
        let comps = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: item.createdAt)
        XCTAssertEqual(comps.year, 2026)
        XCTAssertEqual(comps.hour, 17)
        XCTAssertEqual(comps.second, 6)
    }

    func testDecodesPreviewItemWithoutIDOrDate() throws {
        let json = #"{"url":"https://a.com/p","title":null,"price":null,"status":"partial"}"#
        let item = try WBJSON.decoder.decode(WishItem.self, from: Data(json.utf8))
        XCTAssertFalse(item.id.isEmpty)
        XCTAssertEqual(item.status, .partial)
        XCTAssertNil(item.price)
        XCTAssertFalse(item.claimed)
    }

    func testWishlistRoundTrip() throws {
        let list = Wishlist(
            name: "Holidays",
            items: [WishItem(url: "https://a.com/1", title: "Scarf", price: 30)],
            share: ShareInfo(pin: "123456", remoteID: "r1", ownerToken: "tok"),
            surpriseMode: true
        )
        let data = try WBJSON.encoder.encode([list])
        let decoded = try WBJSON.decoder.decode([Wishlist].self, from: data)
        XCTAssertEqual(decoded.first?.name, "Holidays")
        XCTAssertEqual(decoded.first?.items.first?.title, "Scarf")
        XCTAssertEqual(decoded.first?.share?.pin, "123456")
        XCTAssertEqual(decoded.first?.share?.isOwner, true)
        XCTAssertEqual(decoded.first?.surpriseMode, true)
        XCTAssertEqual(decoded.first?.showsClaims, false)
    }

    func testOlderSavedListMissingNewFieldsStillLoads() throws {
        let json = #"[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Old"}]"#
        let lists = try WBJSON.decoder.decode([Wishlist].self, from: Data(json.utf8))
        XCTAssertEqual(lists.first?.name, "Old")
        XCTAssertEqual(lists.first?.items.count, 0)
        XCTAssertNil(lists.first?.share)
    }
}
