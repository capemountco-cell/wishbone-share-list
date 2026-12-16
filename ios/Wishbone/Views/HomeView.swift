import SwiftUI
import UIKit

enum HomeTab: Hashable {
    case lists, friends
}

struct HomeView: View {
    @Environment(WishlistStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var path: [UUID]
    @State private var tab: HomeTab = .lists
    @State private var showCreate = false
    @State private var showSettings = false
    @State private var showPin = false
    @State private var browser: IdentifiableURL?
    @State private var listToDelete: Wishlist?
    @State private var pasted: PendingImport?
    /// Arrange mode: lists as short rows to drag into order. The id is the list held to get here.
    @State private var arranging: Arranging?

    private struct Arranging: Equatable {
        var focus: UUID?
    }

    private var myLists: [Wishlist] { store.sortedLists.filter(\.isOwnedHere) }
    private var friendLists: [Wishlist] { store.sortedLists.filter { !$0.isOwnedHere } }

    var body: some View {
        Group {
            if let arranging {
                ArrangeLists(
                    title: tab == .lists ? "Arrange lists" : "Arrange friends' lists",
                    lists: tab == .lists ? myLists : friendLists,
                    focus: arranging.focus,
                    onMove: { store.reorder($0) },
                    onDelete: { store.removeList($0.id) },
                    onDone: { setArranging(nil) }
                )
                .transition(.opacity)
            } else {
                switch tab {
                case .lists: listsTab
                case .friends: friendsTab
                }
            }
        }
        .onChange(of: tab) { _, _ in arranging = nil }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if let removed = store.recentlyRemoved {
                    UndoBar(name: removed.name) {
                        Haptics.success()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { store.undoRemove() }
                    }
                    .id(removed.id)
                }
                BottomBar(tab: $tab) { showCreate = true }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.recentlyRemoved?.id)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showCreate) {
            CreateListSheet { name, occasion in
                let list = store.createList(name: name, occasion: occasion)
                showCreate = false
                tab = .lists
                Haptics.success()
                path.append(list.id)
            }
        }
        .sheet(item: $pasted) { pending in
            ChooseListSheet(count: pending.urls.count) { id in
                addPasted(pending.urls, to: id)
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView { id in
                showSettings = false
                path = [id]
            }
        }
        .sheet(isPresented: $showPin) {
            PinEntrySheet { id in
                showPin = false
                tab = .friends
                path = [id]
            }
        }
        .confirmationDialog(
            "Delete \"\(listToDelete?.name ?? "")\"?",
            isPresented: Binding(get: { listToDelete != nil }, set: { if !$0 { listToDelete = nil } }),
            titleVisibility: .visible,
            presenting: listToDelete
        ) { list in
            Button(list.share?.isOwner == true ? "Delete and stop sharing" : (list.isOwnedHere ? "Delete" : "Remove"), role: .destructive) {
                withAnimation { store.removeList(list.id) }
            }
        } message: { list in
            Text(list.share?.isOwner == true
                 ? "This removes the list from this iPhone and from everyone you shared it with."
                 : "This removes the list from this iPhone.")
        }
        .productBrowser($browser)
        .task { await store.loadGifts() }
    }

    // MARK: Tabs

    private var listsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(title: "My Wishlists") {
                    HeaderButton(systemImage: "doc.on.clipboard", label: "Add a copied link", tint: Theme.pinkTint, ink: Theme.primaryInk, edge: Color(hex: 0xE88AA3)) {
                        pasteCopiedLinks()
                    }
                }
                if !myLists.isEmpty { stats }
                if myLists.isEmpty {
                    emptyState
                } else {
                    cards(myLists)
                }
                if store.giftsEnabled && !store.gifts.isEmpty {
                    giftIdeas
                }
            }
            .modifier(TabContent(reduceMotion: reduceMotion, ids: myLists.map(\.id)))
        }
    }

    private var friendsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(title: "Friends") {
                    HeaderButton(systemImage: "number", label: "Open a friend's list with a PIN", tint: Theme.skyTint, ink: Theme.skyInk, edge: Color(hex: 0x9CC3EC)) {
                        showPin = true
                    }
                }
                cards(friendLists)
                pinCard
            }
            .modifier(TabContent(reduceMotion: reduceMotion, ids: friendLists.map(\.id)))
        }
    }

    private func cards(_ lists: [Wishlist]) -> some View {
        ListCards(
            lists: lists,
            onOpen: { path.append($0) },
            onArrange: { setArranging(Arranging(focus: $0)) },
            onAskDelete: { listToDelete = $0 }
        )
    }

    private func setArranging(_ value: Arranging?) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85)) { arranging = value }
    }

    // MARK: Header

    /// Settings on the left, the title in the middle, one handy action on the right.
    private func header(title: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 8) {
            IconTileButton(systemImage: "gearshape", label: "Settings", size: 48) {
                showSettings = true
            }
            Text(title)
                .font(.wb(.title, .black))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            trailing()
        }
        .padding(.top, 8)
    }

    private var stats: some View {
        let items = myLists.flatMap(\.items)
        let total = WishLogic.totals(items).total
        return HStack(spacing: 8) {
            statTile("\(myLists.count)", myLists.count == 1 ? "List" : "Lists", Theme.text)
            statTile("\(items.count)", items.count == 1 ? "Gift" : "Gifts", Theme.text)
            statTile(WishLogic.formatShortTotal(total), "Total", Theme.primaryInk)
                .accessibilityLabel("Total \(WishLogic.formatTotal(total))")
        }
    }

    private func statTile(_ value: String, _ label: String, _ ink: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.wb(.title3, .black))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(label)
                .font(.wb(.footnote, .heavy))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.border, lineWidth: 2))
        .accessibilityElement(children: .combine)
    }

    /// Adds whatever links are on the clipboard to a list the person picks.
    private func pasteCopiedLinks() {
        let pasteboard = UIPasteboard.general
        let text = ([pasteboard.string] + (pasteboard.urls ?? []).map(\.absoluteString)).compactMap { $0 }.joined(separator: "\n")
        let urls = WishLogic.extractURLs(from: text)
        guard !urls.isEmpty else {
            Haptics.warning()
            store.show("Copy a product link first, then tap here.", .info)
            return
        }
        pasted = PendingImport(urls: urls)
    }

    private func addPasted(_ urls: [String], to id: UUID) {
        pasted = nil
        tab = .lists
        path = [id]
        Task {
            let result = await store.receive(urls, into: id)
            if result.added > 0 {
                Haptics.success()
                store.show(result.added == 1 ? "Added 1 gift" : "Added \(result.added) gifts", .success)
            } else if result.skipped > 0 {
                store.show(result.skipped == 1 ? "That gift is already on this list" : "Those gifts are already on this list", .info)
            } else {
                store.show("Couldn't add that link. Check your connection and try again.", .error)
            }
        }
    }

    private var pinCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(friendLists.isEmpty ? "Got a PIN from a friend?" : "Got another PIN?")
                .font(.wb(.title3, .black))
                .foregroundStyle(Theme.blueEdge)
            Text("Type it in to see their list and claim a gift, so nobody buys it twice.")
                .font(.wb(.body, .bold))
                .foregroundStyle(Color(hex: 0x1F4E7A))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showPin = true
            } label: {
                Label("Open a friend's list", systemImage: "number")
            }
            .buttonStyle(ChunkyButtonStyle(fill: Theme.blue, edge: Theme.blueEdge))
        }
        .padding(20)
        .background(Theme.skyTint, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.top, friendLists.isEmpty ? 0 : 8)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            IconBadge(systemImage: "gift", tint: Theme.pinkTint, ink: Theme.pinkInk, size: 88)
            Text("Make your first wishlist")
                .font(.wb(.title2, .black))
                .foregroundStyle(Theme.text)
            Text("Tap New list below, then paste links from any shop. Everything stays on this iPhone, no account needed.")
                .font(.wb(.body, .semibold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .wbCard(radius: 24)
    }

    // MARK: Gift ideas

    private var giftIdeas: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Gift ideas")
                    .font(.wb(.title3, .black))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("Recently added by others")
                    .font(.wb(.footnote, .bold))
                    .foregroundStyle(Theme.muted)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(store.gifts) { gift in
                        GiftCard(gift: gift, lists: store.sortedLists) {
                            browser = browsable(URL(string: gift.affiliateURL ?? gift.productURL))
                        } onAdd: { listID in
                            Task {
                                do {
                                    try await store.addItem(to: listID, text: gift.productURL)
                                    Haptics.success()
                                    store.show("Added to \(store.list(listID)?.name ?? "your list")", .success)
                                } catch {
                                    store.show(error)
                                }
                            }
                        }
                        .frame(width: 160)
                    }
                }
                .padding(.vertical, 2)
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
        }
        .padding(.top, 8)
    }
}

/// Shared padding and width for both tabs.
private struct TabContent: ViewModifier {
    let reduceMotion: Bool
    let ids: [UUID]

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
            .frame(maxWidth: Theme.maxContentWidth)
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8), value: ids)
    }
}

/// The bar stuck to the bottom of Home: Lists, a raised New list button, Friends.
struct BottomBar: View {
    @Binding var tab: HomeTab
    let onNew: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            tabButton(.lists, "Lists", "gift", tint: Theme.pinkTint, ink: Theme.primaryInk)
            newButton
            tabButton(.friends, "Friends", "person.2", tint: Theme.skyTint, ink: Theme.skyInk)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 2)
        .frame(maxWidth: Theme.maxContentWidth)
        .frame(maxWidth: .infinity)
        .background(
            Color.white
                .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 2) }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func tabButton(_ value: HomeTab, _ title: String, _ symbol: String, tint: Color, ink: Color) -> some View {
        let on = tab == value
        return Button {
            guard !on else { return }
            Haptics.tap()
            tab = value
        } label: {
            VStack(spacing: 4) {
                Image(systemName: on ? symbol + ".fill" : symbol)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .frame(width: 60, height: 34)
                    .background(on ? tint : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(title)
                    .font(.wb(.caption, .black))
            }
            .foregroundStyle(on ? ink : Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
    }

    private var newButton: some View {
        VStack(spacing: 4) {
            Button(action: onNew) {
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .black))
                    .frame(width: 26, height: 30)
            }
            .buttonStyle(ChunkyButtonStyle(height: 60, radius: 22, depth: 6, fullWidth: false))
            .frame(width: 64)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color.white)
                    .padding(-5)
            )
            .accessibilityLabel("New wishlist")
            Text("New list")
                .font(.wb(.caption, .black))
                .foregroundStyle(Theme.primaryInk)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .offset(y: -26)
        .padding(.bottom, -26)
    }
}

/// A wishlist on the home screen: a three-picture collage, its name and totals.
struct ListCard: View {
    let list: Wishlist

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            collage
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(list.name)
                        .font(.wb(.title3, .black))
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(summary)
                        .font(.wb(.subheadline, .bold))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                // Room for the ≡ Arrange handle drawn over the card.
                Color.clear.frame(width: 36, height: 1)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
        }
        .padding(12)
        .wbCard(radius: 24)
        .accessibilityElement(children: .combine)
        .accessibilityValue(list.share == nil ? "Private" : (list.share?.isOwner == true ? "Shared" : "Friend's list"))
    }

    private var summary: String { Self.summary(list) }

    static func summary(_ list: Wishlist) -> String {
        let count = list.items.count
        let gifts = count == 1 ? "1 gift" : "\(count) gifts"
        guard count > 0 else { return "No gifts yet" }
        return "\(gifts) · \(WishLogic.formatTotal(WishLogic.totals(list.items).total))"
    }

    private var collage: some View {
        let images = Array(list.items.compactMap(\.imageURL).prefix(3))
        let tints: [Color] = [list.occasion.tint, Theme.sunTint, Theme.mintTint]
        return HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { i in
                Group {
                    if i < images.count {
                        ProductImage(urlString: images[i], tint: tints[i])
                    } else {
                        Rectangle().fill(tints[i])
                            .overlay {
                                if i == 0 {
                                    Image(systemName: list.occasion.symbol)
                                        .font(.system(size: 34, weight: .bold, design: .rounded))
                                        .foregroundStyle(list.occasion.ink)
                                }
                            }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .accessibilityHidden(true)
    }
}

struct GiftCard: View {
    let gift: Gift
    let lists: [Wishlist]
    let onOpen: () -> Void
    let onAdd: (UUID) -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 6) {
                ProductImage(urlString: gift.imageURL, tint: Theme.skyTint)
                    .frame(height: 120)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                Text(gift.title ?? "Gift idea")
                    .font(.wb(.subheadline, .heavy))
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .topLeading)
                    .padding(.horizontal, 4)
                if let price = WishLogic.formatPrice(gift.price) {
                    Text(price)
                        .font(.wb(.subheadline, .black))
                        .foregroundStyle(Theme.primaryInk)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 4)
                }
            }
            .padding(8)
            .wbCard(radius: 18)
        }
        .buttonStyle(CardPressStyle())
        .accessibilityHint("Opens the product. Touch and hold to add it to a wishlist.")
        .contextMenu {
            Button(action: onOpen) { Label("Open Product", systemImage: "safari") }
            if !lists.isEmpty {
                Menu {
                    ForEach(lists) { list in
                        Button(list.name) { onAdd(list.id) }
                    }
                } label: {
                    Label("Add to a Wishlist", systemImage: "plus.circle")
                }
            }
        }
    }
}

/// A 48 pt tinted, chunky icon button for the header.
struct HeaderButton: View {
    let systemImage: String
    let label: String
    let tint: Color
    let ink: Color
    let edge: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .frame(width: 42, height: 42)
        }
        .buttonStyle(ChunkyButtonStyle(fill: tint, edge: edge, foreground: ink, stroke: edge.opacity(0.6),
                                       height: 44, radius: 14, depth: 4, fullWidth: false, horizontalPadding: 0))
        .accessibilityLabel(label)
    }
}
