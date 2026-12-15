import SwiftUI

@MainActor
@main
struct WishboneApp: App {
    @State private var store: WishlistStore

    init() {
        // Product photos are cached so lists open fast and scroll smoothly.
        URLCache.shared = URLCache(memoryCapacity: 50_000_000, diskCapacity: 250_000_000)
        _store = State(initialValue: WishlistStore.live())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.light)
        }
    }
}

struct RootView: View {
    @Environment(WishlistStore.self) private var store
    @State private var path: [UUID] = []

    var body: some View {
        NavigationStack(path: $path) {
            HomeView(path: $path)
                .navigationDestination(for: UUID.self) { id in
                    ListView(listID: id, path: $path)
                }
        }
        .tint(Theme.primary)
        .overlay { ToastOverlay() }
        .onOpenURL { url in
            guard let pin = WishLogic.pin(fromDeepLink: url) else { return }
            Task {
                do {
                    let id = try await store.openShared(pin: pin)
                    path = [id]
                } catch {
                    store.show(error)
                }
            }
        }
    }
}
