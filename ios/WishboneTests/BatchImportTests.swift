import XCTest
@testable import Wishbone

final class BatchImportTests: XCTestCase {
    func testExtractsEveryLinkFromSafariSelection() {
        let text = """
        Gift ideas 🎁
        Stanley tumbler https://www.target.com/p/stanley-40oz-quencher/-/A-87314565 (love the pink)
        AirPods: https://www.amazon.com/dp/B0D1XD1ZV3?tag=x&th=1.
        https://www.amazon.com/Apple-AirPods/dp/B0D1XD1ZV3/ref=sr_1_1
        etsy.com/listing/123/personalized-leather-wallet
        email me@example.com or call 555-1234
        """
        let urls = WishLogic.extractURLs(from: text)
        XCTAssertEqual(urls, [
            "https://www.target.com/p/stanley-40oz-quencher/-/A-87314565",
            "https://www.amazon.com/dp/B0D1XD1ZV3?tag=x&th=1",
            "https://etsy.com/listing/123/personalized-leather-wallet",
        ], "Same Amazon product twice counts once; emails and phone numbers are ignored")
    }

    func testExtractURLStillReturnsFirst() {
        XCTAssertEqual(WishLogic.extractURL(from: "see https://a.com/x and https://b.com/y"), "https://a.com/x")
        XCTAssertEqual(WishLogic.extractURLs(from: "nothing here"), [])
        XCTAssertEqual(WishLogic.extractURLs(from: "   "), [])
    }

    func testLinkKeyIgnoresNoise() {
        XCTAssertEqual(WishLogic.linkKey("https://www.shop.com/p/1/?utm_source=x&color=red"),
                       WishLogic.linkKey("https://shop.com/p/1?color=red&fbclid=abc"))
        XCTAssertNotEqual(WishLogic.linkKey("https://shop.com/p/1?color=red"),
                          WishLogic.linkKey("https://shop.com/p/1?color=blue"))
        XCTAssertEqual(WishLogic.linkKey("https://www.amazon.com/Some-Name/dp/b0d1xd1zv3/ref=x"), "amazon/B0D1XD1ZV3")
        XCTAssertEqual(WishLogic.linkKey("https://m.amazon.com/gp/product/B0D1XD1ZV3"), "amazon/B0D1XD1ZV3")
    }

    func testRowsUntickDuplicates() {
        let existing = [WishItem(url: "https://www.target.com/p/stanley/-/A-1", status: .full)]
        let rows = BatchImport.rows(from: "https://target.com/p/stanley/-/A-1?utm_medium=share https://rei.com/product/2/tent", existing: existing)
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows[0].duplicate)
        XCTAssertFalse(rows[0].selected)
        XCTAssertFalse(rows[1].duplicate)
        XCTAssertTrue(rows[1].selected)
        XCTAssertEqual(rows[1].host, "rei.com")
        XCTAssertEqual(rows[1].detail, "tent")
    }

    func testRowDetailPicksReadableSegment() {
        let row = ImportRow(url: "https://www.target.com/p/stanley-40oz-quencher/-/A-87314565", selected: true, duplicate: false)
        XCTAssertEqual(row.detail, "stanley 40oz quencher")
        XCTAssertEqual(row.host, "target.com")
    }

    func testSummaryCountsOnlySelected() {
        var rows = [
            ImportRow(url: "https://a.com/1", selected: true, duplicate: false, state: .added),
            ImportRow(url: "https://a.com/2", selected: true, duplicate: false, state: .linkOnly),
            ImportRow(url: "https://a.com/3", selected: true, duplicate: false, state: .failed("Offline")),
            ImportRow(url: "https://a.com/4", selected: true, duplicate: false, state: .adding),
            ImportRow(url: "https://a.com/5", selected: false, duplicate: true),
        ]
        var s = BatchImport.summary(rows)
        XCTAssertEqual(s, BatchImport.Summary(added: 1, linkOnly: 1, failed: 1, pending: 1))
        XCTAssertEqual(s.total, 4)
        XCTAssertEqual(s.finished, 3)
        rows[3].state = .added
        s = BatchImport.summary(rows)
        XCTAssertEqual(s.pending, 0)
    }
}

final class TitleFallbackTests: XCTestCase {
    func testReadableTitleFromLink() {
        XCTAssertEqual(WishLogic.titleFromURL("https://www.zara.com/us/en/wool-blend-relaxed-fit-coat-p08281615.html?v1=1"),
                       "Wool blend relaxed fit coat")
        XCTAssertEqual(WishLogic.titleFromURL("https://www.target.com/p/stanley-40oz-quencher/-/A-87314565"), "Stanley 40oz quencher")
        XCTAssertNil(WishLogic.titleFromURL("https://www.amazon.com/dp/B0D1XD1ZV3"))
    }

    func testDisplayTitlePrefersRealTitleButNotTheDomain() {
        var item = WishItem(url: "https://www.zara.com/us/en/leather-loafers-p12631820.html", status: .full)
        XCTAssertEqual(item.displayTitle, "Leather loafers")
        item.title = "zara.com"
        XCTAssertEqual(item.displayTitle, "Leather loafers")
        item.title = "Leather Loafers"
        XCTAssertEqual(item.displayTitle, "Leather Loafers")
        let bare = WishItem(url: "https://www.amazon.com/dp/B0D1XD1ZV3", status: .partial)
        XCTAssertEqual(bare.displayTitle, "amazon.com")
    }
}

final class OccasionTests: XCTestCase {
    func testOccasionRoundTripsAndOlderListsDefaultToGeneral() throws {
        let list = Wishlist(name: "Mia's birthday", occasion: .birthday)
        let data = try JSONEncoder().encode(list)
        XCTAssertEqual(try JSONDecoder().decode(Wishlist.self, from: data).occasion, .birthday)

        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "occasion")
        let old = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(Wishlist.self, from: old)
        XCTAssertEqual(decoded.occasion, .general)
        XCTAssertEqual(decoded.name, "Mia's birthday")
    }

    func testChoicesHaveFriendlyNames() {
        XCTAssertEqual(Occasion.choices.count, 6)
        XCTAssertFalse(Occasion.choices.contains(.general))
        for o in Occasion.allCases { XCTAssertFalse(o.label.isEmpty) }
    }
}

final class PetsOccasionTests: XCTestCase {
    func testPetsReplacesNewBabyAndOldListsMoveOver() throws {
        XCTAssertTrue(Occasion.choices.contains(.pets))
        XCTAssertEqual(Occasion.pets.label, "Pets")
        XCTAssertEqual(Occasion.home.label, "Home")
        XCTAssertEqual(Occasion.wedding.label, "Finds")
        XCTAssertEqual(Occasion.wedding.suggestedName, "My finds")
        let old = Data(#"["baby", "wedding", "something-new"]"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode([Occasion].self, from: old), [.pets, .wedding, .general])
    }
}
