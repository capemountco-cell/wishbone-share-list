import SwiftUI

struct HomeView: View {
    @Environment(WishlistStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var path: [UUID]
    @State private var showCreate = false
    @State private var showSettings = false
    @State private var showPin = false
    @State private var browser: IdentifiableURL?
    @State private var listToDelete: Wishlist?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if store.lists.isEmpty {
                    emptyState
                } else {
                    ForEach(store.sortedLists) { list in
                        NavigationLink(value: list.id) {
                            ListCard(list: list)
                        }
                        .buttonStyle(CardPressStyle())
                        .contextMenu {
                            Button(role: .destructive) {
                                listToDelete = list
                            } label: {
                                Label("Delete List", systemImage: "trash")
                            }
                        }
                        .transition(.scale(scale: 0.95).combined(with: .opacity))
                    }
                }

                Button {
                    showCreate = true
                } label: {
                    Label("New wishlist", systemImage: "plus")
                }
                .buttonStyle(.chunky)
                .padding(.top, 4)

                friendButton

                if store.giftsEnabled && !store.gifts.isEmpty {
                    giftIdeas
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
            .frame(maxWidth: Theme.maxContentWidth)
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8), value: store.lists.map(\.id))
        }
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showCreate) {
            CreateListSheet { name, occasion in
                let list = store.createList(name: name, occasion: occasion)
                showCreate = false
                Haptics.success()
                path.append(list.id)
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
                path = [id]
            }
        }
        .confirmationDialog(
            "Delete \"\(listToDelete?.name ?? "")\"?",
            isPresented: Binding(get: { listToDelete != nil }, set: { if !$0 { listToDelete = nil } }),
            titleVisibility: .visible,
            presenting: listToDelete
        ) { list in
            Button(list.share?.isOwner == true ? "Delete and Stop Sharing" : "Delete", role: .destructive) {
                Task { await store.deleteList(list.id) }
            }
        } message: { list in
            Text(list.share?.isOwner == true
                 ? "This removes the list from this iPhone and from everyone you shared it with."
                 : "This removes the list from this iPhone.")
        }
        .productBrowser($browser)
        .task { await store.loadGifts() }
        .refreshable { await store.loadGifts() }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting)
                    .font(.wb(.subheadline, .bold))
                    .foregroundStyle(Theme.muted)
                Text("Your wishlists")
                    .font(.wb(.largeTitle, .black))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            IconTileButton(systemImage: "gearshape", label: "Settings", size: 48) {
                showSettings = true
            }
        }
        .padding(.top, 12)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            IconBadge(systemImage: "gift", tint: Theme.pinkTint, ink: Theme.pinkInk, size: 88)
            Text("Make your first wishlist")
                .font(.wb(.title2, .black))
                .foregroundStyle(Theme.text)
            Text("Paste links from any shop. Everything stays on this iPhone, no account needed.")
                .font(.wb(.body, .semibold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .wbCard(radius: 24)
    }

    private var friendButton: some View {
        Button {
            showPin = true
        } label: {
            HStack(spacing: 14) {
                IconBadge(systemImage: "person.2", tint: Theme.skyTint, ink: Theme.skyInk, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open a friend's list")
                        .font(.wb(.body, .heavy))
                        .foregroundStyle(Theme.text)
                    Text("Got a 6-digit PIN? Enter it here.")
                        .font(.wb(.subheadline, .semibold))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(minHeight: 68)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Theme.edge, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(CardPressStyle())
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
                if let share = list.share {
                    Tag(text: share.isOwner ? "Shared" : "Friend's", systemImage: "person.2.fill", fill: Theme.skyTint, ink: Theme.skyInk)
                } else {
                    Tag(text: "Private", systemImage: "iphone")
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
        }
        .padding(12)
        .wbCard(radius: 24)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the list")
    }

    private var summary: String {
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
