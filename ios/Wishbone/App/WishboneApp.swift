import SwiftUI

@MainActor
@main
struct WishboneApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store: WishlistStore

    init() {
        // Product photos are cached so lists open fast and scroll smoothly.
        URLCache.shared = URLCache(memoryCapacity: 50_000_000, diskCapacity: 250_000_000)
        let store = WishlistStore.live()
        store.onListGone = { list in
            for item in list.items { ItemReminders.cancel(itemID: item.id) }
        }
        _store = State(initialValue: store)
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
        .task {
            let fixed = await store.recheckFallbackPhotos()
            if fixed > 0 {
                store.show(fixed == 1 ? "Updated 1 photo to match its store" : "Updated \(fixed) photos to match their stores", .success)
            }
        }
        .onChange(of: ReminderRouter.shared.target, initial: true) { _, target in
            // A tapped reminder opens its list; ListView then opens the gift.
            guard let target else { return }
            guard store.lists.contains(where: { $0.id == target.listID }) else {
                ReminderRouter.shared.target = nil
                store.show("That gift isn't on your lists anymore", .info)
                return
            }
            choosing = nil
            if path != [target.listID] { path = [target.listID] }
        }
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
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add it to…")
                            .font(.wb(.title2, .black))
                            .foregroundStyle(Theme.text)
                        Text(count == 1 ? "1 link ready to save" : "\(count) links ready to save")
                            .font(.wb(.subheadline, .semibold))
                            .foregroundStyle(Theme.muted)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    Spacer()
                    CloseButton { dismiss() }
                }
                .padding(.bottom, 4)

                ForEach(store.sortedLists) { list in
                    Button {
                        onPick(list.id)
                    } label: {
                        HStack(spacing: 12) {
                            IconBadge(systemImage: list.occasion.symbol, tint: list.occasion.tint, ink: list.occasion.ink, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(list.name)
                                    .font(.wb(.headline, .heavy))
                                    .foregroundStyle(Theme.text)
                                    .lineLimit(1)
                                Text(list.items.count == 1 ? "1 gift" : "\(list.items.count) gifts")
                                    .font(.wb(.footnote, .semibold))
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(12)
                        .frame(minHeight: 64)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(CardPressStyle())
                    .wbCard(radius: 18)
                }

                Button {
                    creating = true
                } label: {
                    Label("New wishlist", systemImage: "plus")
                }
                .buttonStyle(.chunky)
                .padding(.top, 6)
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .alert("New wishlist", isPresented: $creating) {
            TextField("My wishlist", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { onPick(store.createList(name: newName).id) }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Theme.dialogRadius)
        .scrollBounceBehavior(.basedOnSize)
    }
}
