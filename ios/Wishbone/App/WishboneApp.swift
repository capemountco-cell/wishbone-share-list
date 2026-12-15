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
    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [UUID] = []
    /// Shared links waiting for the person to pick a list.
    @State private var choosing: PendingImport?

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
            if let pending = WishLogic.pendingImport(fromDeepLink: url) {
                receive(pending.urls.isEmpty ? [] : [pending])
                return
            }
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
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { receive([]) }
        }
        .task { receive([]) }
        .sheet(item: $choosing) { pending in
            ChooseListSheet(count: pending.urls.count) { id in
                choosing = nil
                run(pending.urls, into: id)
            }
        }
    }

    /// Picks up links from the share sheet (plus any handed over in a link) and imports them.
    private func receive(_ extra: [PendingImport]) {
        let all = (store.inbox?.drain() ?? []) + extra
        guard !all.isEmpty else { return }

        // Group by destination so each list gets one import with one toast.
        var byList: [UUID: [String]] = [:]
        var order: [UUID] = []
        var unsorted: [String] = []
        for pending in all {
            if let id = store.importTarget(for: pending) {
                if byList[id] == nil { order.append(id) }
                byList[id, default: []] += pending.urls
            } else {
                unsorted += pending.urls
            }
        }
        for id in order { run(byList[id] ?? [], into: id) }
        if !unsorted.isEmpty {
            let urls = WishLogic.extractURLs(from: unsorted.joined(separator: "\n"))
            if let current = choosing {
                choosing = PendingImport(urls: WishLogic.extractURLs(from: (current.urls + urls).joined(separator: "\n")))
            } else {
                choosing = PendingImport(urls: urls)
            }
        }
    }

    private func run(_ urls: [String], into id: UUID) {
        guard !urls.isEmpty else { return }
        if path.last != id { path = [id] }
        Task {
            let result = await store.receive(urls, into: id)
            if result.added > 0 {
                Haptics.success()
                store.show(result.added == 1 ? "Added 1 item from the share sheet" : "Added \(result.added) items from the share sheet", .success)
            } else if result.skipped > 0 {
                store.show(result.skipped == 1 ? "That item is already on this list" : "Those items are already on this list", .info)
            } else {
                store.show("Couldn't add that link. Check your connection and try again.", .error)
            }
        }
    }
}

/// "Add to which list?" for links shared from another app.
struct ChooseListSheet: View {
    let count: Int
    let onPick: (UUID) -> Void

    @Environment(WishlistStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var creating = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.sortedLists) { list in
                        Button {
                            onPick(list.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(list.name)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(Theme.text)
                                    Text(list.items.count == 1 ? "1 item" : "\(list.items.count) items")
                                        .font(.system(size: 13))
                                        .foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                if list.isShared {
                                    Image(systemName: "person.2.fill")
                                        .foregroundStyle(Theme.muted)
                                        .accessibilityLabel("Shared")
                                }
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                    }
                }
                Section {
                    Button {
                        creating = true
                    } label: {
                        Label("New Wishlist", systemImage: "plus")
                            .font(.system(size: 16, weight: .medium))
                            .frame(minHeight: 44)
                    }
                    .tint(Theme.primary)
                }
            }
            .navigationTitle(count == 1 ? "Add 1 Link To…" : "Add \(count) Links To…")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }.tint(Theme.text)
                }
            }
            .alert("New Wishlist", isPresented: $creating) {
                TextField("My Wishlist", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Create") { onPick(store.createList(name: newName).id) }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(Theme.dialogRadius)
    }
}
