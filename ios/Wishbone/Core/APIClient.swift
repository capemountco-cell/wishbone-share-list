import Foundation

enum AppConfig {
    /// The Wishbone server endpoint (Supabase edge function "wishbone-api").
    static let apiURL = URL(string: "https://qxicmbqqyedtggaowvrr.supabase.co/functions/v1/wishbone-api")!
    /// Supabase *publishable* key: meant to ship in apps. It grants nothing on its own; all data goes through wishbone-api,
    /// which holds the real (secret) keys on the server.
    static let publishableKey = "sb_publishable_2DraoIRP7pOVEWa6syJeFQ_iA6qyw5M"
}

struct APIError: Error, Equatable, LocalizedError {
    let code: String
    let message: String

    var errorDescription: String? { message }

    /// No connection or the request timed out: the app keeps working on the device.
    var isNetwork: Bool { code == APIError.offline.code || code == APIError.timeout.code }

    static let offline = APIError(code: "E_OFFLINE", message: "You're offline. Check your connection and try again.")
    static let timeout = APIError(code: "E_TIMEOUT", message: "That took too long. Try again.")
    static let invalidURL = APIError(code: "E_URL_INVALID", message: "That doesn't look like a product link.")
    static let invalidPin = APIError(code: "E_PIN_INVALID", message: "A PIN has 6 digits.")
    static let notFound = APIError(code: "E_NOT_FOUND", message: "No wishlist has that PIN.")
    static let notOwner = APIError(code: "E_NOT_OWNER", message: "Only the person who shared this list can do that.")
    static let unknown = APIError(code: "E_UNKNOWN", message: "Couldn't do that right now. Try again.")
}

/// Fields to change on an item. Only the keys present are sent; nil values clear the field.
struct ItemPatch {
    private(set) var fields: [String: Any] = [:]

    static func edits(title: String?, brand: String?, price: Double?, note: String?) -> ItemPatch {
        var p = ItemPatch()
        p.fields["title"] = title ?? NSNull()
        p.fields["brand"] = brand ?? NSNull()
        p.fields["price"] = price ?? NSNull()
        p.fields["note"] = note ?? NSNull()
        return p
    }

    /// A photo the person picked (nil removes the photo).
    static func photo(_ url: String?) -> ItemPatch {
        var p = ItemPatch()
        p.fields["imageUrl"] = url ?? NSNull()
        return p
    }

    static func claim(_ claimed: Bool, by name: String?) -> ItemPatch {
        var p = ItemPatch()
        p.fields["claimed"] = claimed
        p.fields["claimedBy"] = name ?? NSNull()
        return p
    }
}

/// Talks to wishbone-api. Every call is one POST with an "action".
final class APIClient: @unchecked Sendable {
    let baseURL: URL
    let key: String
    let session: URLSession

    init(baseURL: URL = AppConfig.apiURL, key: String = AppConfig.publishableKey, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.key = key
        self.session = session
    }

    func call<T: Decodable>(_ action: String, _ params: [String: Any] = [:], timeout: TimeInterval = 30) async throws -> T {
        var body = params
        body["action"] = action
        var request = URLRequest(url: baseURL, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "apikey")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw Self.map(error)
        } catch {
            throw APIError.unknown
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            if let server = try? JSONDecoder().decode(ServerError.self, from: data) {
                throw APIError(code: server.code ?? "E_UNKNOWN", message: server.error)
            }
            throw APIError.unknown
        }
        do {
            return try WBJSON.decoder.decode(T.self, from: data)
        } catch {
            throw APIError.unknown
        }
    }

    static func map(_ error: URLError) -> APIError {
        switch error.code {
        case .timedOut:
            return .timeout
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost,
             .dataNotAllowed, .internationalRoamingOff, .dnsLookupFailed:
            return .offline
        default:
            return .unknown
        }
    }

    // MARK: Actions

    /// Reads a product link without saving anything on the server (device-only lists).
    func preview(url: String, shareToFeed: Bool) async throws -> ItemEnvelope {
        try await call("preview", ["url": url, "shareToFeed": shareToFeed], timeout: 40)
    }

    func publish(name: String, notes: String = "", items: [WishItem]) async throws -> ListEnvelope {
        let encoded = try JSONSerialization.jsonObject(with: WBJSON.encoder.encode(items))
        return try await call("publish_list", ["name": name, "notes": notes, "items": encoded], timeout: 40)
    }

    func setNotes(pin: String, ownerToken: String, notes: String) async throws -> ListEnvelope {
        try await call("set_list_notes", ["pin": pin, "ownerToken": ownerToken, "notes": notes])
    }

    func open(pin: String) async throws -> ListEnvelope {
        try await call("open_list", ["pin": pin])
    }

    func rename(pin: String, ownerToken: String, name: String) async throws -> ListEnvelope {
        try await call("rename_list", ["pin": pin, "ownerToken": ownerToken, "name": name])
    }

    func unshare(pin: String, ownerToken: String) async throws {
        let _: OKEnvelope = try await call("unshare_list", ["pin": pin, "ownerToken": ownerToken])
    }

    func addItem(pin: String, url: String, shareToFeed: Bool) async throws -> ItemEnvelope {
        try await call("add_item", ["pin": pin, "url": url, "shareToFeed": shareToFeed], timeout: 40)
    }

    func refreshItem(pin: String, itemID: String, recheckPhoto: Bool = false) async throws -> ItemEnvelope {
        var params: [String: Any] = ["pin": pin, "itemId": itemID]
        if recheckPhoto { params["recheckPhoto"] = true }
        return try await call("refresh_item", params, timeout: 40)
    }

    func updateItem(pin: String, itemID: String, patch: ItemPatch) async throws -> ItemEnvelope {
        var params = patch.fields
        params["pin"] = pin
        params["itemId"] = itemID
        return try await call("update_item", params)
    }

    func deleteItem(pin: String, itemID: String) async throws {
        let _: OKEnvelope = try await call("delete_item", ["pin": pin, "itemId": itemID])
    }

    /// Photo choices for a product: the store's own first. Nothing is saved.
    func photos(url: String, title: String?) async throws -> PhotosEnvelope {
        var params: [String: Any] = ["url": url]
        if let title, !title.isEmpty { params["title"] = title }
        return try await call("photos", params, timeout: 40)
    }

    func latestGifts() async throws -> GiftsEnvelope {
        try await call("latest_gifts")
    }
}
