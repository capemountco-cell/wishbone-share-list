import Foundation

enum ItemStatus: String, Codable, Hashable {
    case full
    case partial
}

/// A product on a wishlist. The same shape is used on the device and by the wishbone-api server (snake_case keys).
struct WishItem: Codable, Identifiable, Hashable {
    var id: String
    var url: String
    var affiliateURL: String?
    var merchant: String?
    var title: String?
    var brand: String?
    var price: Double?
    var imageURL: String?
    /// The person chose this photo with Change photo, so Refresh keeps it.
    var imagePicked: Bool
    var status: ItemStatus
    var claimed: Bool
    var claimedBy: String?
    var note: String?
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, url, merchant, title, brand, price, status, claimed, note
        case affiliateURL = "affiliate_url"
        case imageURL = "image_url"
        case imagePicked = "image_picked"
        case claimedBy = "claimed_by"
        case createdAt = "created_at"
    }

    init(
        id: String = UUID().uuidString,
        url: String,
        affiliateURL: String? = nil,
        merchant: String? = nil,
        title: String? = nil,
        brand: String? = nil,
        price: Double? = nil,
        imageURL: String? = nil,
        imagePicked: Bool = false,
        status: ItemStatus = .full,
        claimed: Bool = false,
        claimedBy: String? = nil,
        note: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.url = url
        self.affiliateURL = affiliateURL
        self.merchant = merchant
        self.title = title
        self.brand = brand
        self.price = price
        self.imageURL = imageURL
        self.imagePicked = imagePicked
        self.status = status
        self.claimed = claimed
        self.claimedBy = claimedBy
        self.note = note
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        url = try c.decode(String.self, forKey: .url)
        affiliateURL = try c.decodeIfPresent(String.self, forKey: .affiliateURL)
        merchant = try c.decodeIfPresent(String.self, forKey: .merchant)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        brand = try c.decodeIfPresent(String.self, forKey: .brand)
        price = c.flexibleDouble(.price)
        imageURL = try c.decodeIfPresent(String.self, forKey: .imageURL)
        imagePicked = (try? c.decodeIfPresent(Bool.self, forKey: .imagePicked)) ?? false
        status = (try? c.decodeIfPresent(ItemStatus.self, forKey: .status)) ?? .full
        claimed = (try? c.decodeIfPresent(Bool.self, forKey: .claimed)) ?? false
        claimedBy = try c.decodeIfPresent(String.self, forKey: .claimedBy)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
    }
}

/// Present only when the person turned on sharing for a list (or opened someone else's shared list).
struct ShareInfo: Codable, Hashable {
    var pin: String
    var remoteID: String
    /// Held only by the phone that shared the list. Needed to rename it or stop sharing.
    var ownerToken: String?

    var isOwner: Bool { ownerToken != nil }
}

/// What a wishlist is for. Sets its colour and icon, and suggests a name.
enum Occasion: String, Codable, CaseIterable, Identifiable, Hashable {
    case birthday, holidays, wedding, pets, home, me, general

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        // "baby" was the fourth choice before Pets took its place.
        self = raw == "baby" ? .pets : (Occasion(rawValue: raw) ?? .general)
    }

    /// The choices offered when making a list ("general" is for older lists).
    static let choices: [Occasion] = [.birthday, .holidays, .wedding, .pets, .home, .me]

    var label: String {
        switch self {
        case .birthday: return "Birthday"
        case .holidays: return "Holidays"
        case .wedding: return "Finds"
        case .pets: return "Pets"
        case .home: return "Home"
        case .me: return "Just me"
        case .general: return "Wishlist"
        }
    }

    var suggestedName: String {
        switch self {
        case .birthday: return "My birthday"
        case .holidays: return "Holiday wishlist"
        case .wedding: return "My finds"
        case .pets: return "Pet wishlist"
        case .home: return "Home wishlist"
        case .me: return "Things I want"
        case .general: return "My wishlist"
        }
    }
}

/// A wishlist saved on this device.
struct Wishlist: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var items: [WishItem]
    var createdAt: Date
    var updatedAt: Date
    var share: ShareInfo?
    /// Hide who claimed what (for the person whose wishlist it is).
    var surpriseMode: Bool
    var lastSynced: Date?
    var occasion: Occasion
    /// A free-text note on the list: sizes, colours, anything worth knowing. Shared with friends.
    var notes: String

    init(
        id: UUID = UUID(),
        name: String,
        items: [WishItem] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        share: ShareInfo? = nil,
        surpriseMode: Bool = false,
        lastSynced: Date? = nil,
        occasion: Occasion = .general,
        notes: String = ""
    ) {
        self.id = id
        self.name = name
        self.items = items
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.share = share
        self.surpriseMode = surpriseMode
        self.lastSynced = lastSynced
        self.occasion = occasion
        self.notes = notes
    }

    enum CodingKeys: String, CodingKey {
        case id, name, items, createdAt, updatedAt, share, surpriseMode, lastSynced, occasion, notes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "My Wishlist"
        items = (try? c.decodeIfPresent([WishItem].self, forKey: .items)) ?? []
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
        updatedAt = (try? c.decodeIfPresent(Date.self, forKey: .updatedAt)) ?? createdAt
        share = try? c.decodeIfPresent(ShareInfo.self, forKey: .share)
        surpriseMode = (try? c.decodeIfPresent(Bool.self, forKey: .surpriseMode)) ?? false
        lastSynced = try? c.decodeIfPresent(Date.self, forKey: .lastSynced)
        occasion = (try? c.decodeIfPresent(Occasion.self, forKey: .occasion)) ?? .general
        notes = (try? c.decodeIfPresent(String.self, forKey: .notes)) ?? ""
    }

    var isShared: Bool { share != nil }
    var isOwnedHere: Bool { share == nil || share?.isOwner == true }
    /// Claims are visible unless the owner turned on surprise mode.
    var showsClaims: Bool { !(surpriseMode && isOwnedHere) }
}

/// A card in the public "Latest gift ideas" feed.
struct Gift: Codable, Identifiable, Hashable {
    let id: String
    let title: String?
    let price: Double?
    let imageURL: String?
    let merchant: String?
    let productURL: String
    let affiliateURL: String?

    enum CodingKeys: String, CodingKey {
        case id, title, price, merchant
        case imageURL = "image_url"
        case productURL = "product_url"
        case affiliateURL = "affiliate_url"
    }

    init(id: String, title: String?, price: Double?, imageURL: String?, merchant: String?, productURL: String, affiliateURL: String?) {
        self.id = id
        self.title = title
        self.price = price
        self.imageURL = imageURL
        self.merchant = merchant
        self.productURL = productURL
        self.affiliateURL = affiliateURL
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        price = c.flexibleDouble(.price)
        imageURL = try c.decodeIfPresent(String.self, forKey: .imageURL)
        merchant = try c.decodeIfPresent(String.self, forKey: .merchant)
        productURL = try c.decode(String.self, forKey: .productURL)
        affiliateURL = try c.decodeIfPresent(String.self, forKey: .affiliateURL)
    }
}

// MARK: - Server envelopes

struct RemoteList: Decodable, Hashable {
    let id: String
    let pin: String
    let name: String?
    var notes: String? = nil
}

struct ListEnvelope: Decodable {
    let list: RemoteList
    let items: [WishItem]?
    let ownerToken: String?
}

struct ItemEnvelope: Decodable {
    let item: WishItem
    let status: String?
    let updated: Bool?
}

/// One photo offered by Change photo.
struct PhotoChoice: Decodable, Hashable, Identifiable {
    let url: String
    let source: String?
    var id: String { url }
}

struct PhotosEnvelope: Decodable {
    let photos: [PhotoChoice]
}

struct GiftsEnvelope: Decodable {
    let enabled: Bool
    let gifts: [Gift]
}

struct OKEnvelope: Decodable {
    let ok: Bool?
}

struct ServerError: Decodable {
    let error: String
    let code: String?
}

extension KeyedDecodingContainer {
    /// Postgres numerics can arrive as numbers or strings.
    func flexibleDouble(_ key: Key) -> Double? {
        if let d = try? decodeIfPresent(Double.self, forKey: key) { return d }
        if let s = try? decodeIfPresent(String.self, forKey: key) { return Double(s) }
        return nil
    }
}

enum WBJSON {
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let c = try dec.singleValueContainer()
            if let seconds = try? c.decode(Double.self) { return Date(timeIntervalSinceReferenceDate: seconds) }
            let s = try c.decode(String.self)
            if let date = parseDate(s) { return date }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unreadable date \(s)")
        }
        return d
    }()

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, enc in
            var c = enc.singleValueContainer()
            try c.encode(formatDate(date))
        }
        return e
    }()

    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parseDate(_ s: String) -> Date? {
        if let d = fractional.date(from: s) ?? plain.date(from: s) { return d }
        // Postgres sends microseconds ("…06.985895+00:00"); keep milliseconds.
        if let r = s.range(of: #"\.\d+"#, options: .regularExpression) {
            let trimmed = s.replacingCharacters(in: r, with: String(s[r].prefix(4)))
            return fractional.date(from: trimmed)
        }
        return nil
    }

    static func formatDate(_ date: Date) -> String {
        fractional.string(from: date)
    }
}
