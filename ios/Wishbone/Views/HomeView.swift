import SwiftUI

struct HomeView: View {
    @Environment(WishlistStore.self) private var store
    @Binding var path: [UUID]
    @State private var showCreate = false
    @State private var showSettings = false
    @State private var browser: IdentifiableURL?
    @State private var listToDelete: Wishlist?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                hero
                if !store.lists.isEmpty {
                    myLists
                }
                if store.giftsEnabled && !store.gifts.isEmpty {
                    latestGifts
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
            .frame(maxWidth: Theme.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.background, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 18, weight: .medium))
                        .frame(width: 44, height: 44)
                }
                .tint(Theme.text)
                .accessibilityLabel("Settings")
            }
        }
        .sheet(isPresented: $showCreate) {
            CreateListSheet { name in
                let list = store.createList(name: name)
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

    // MARK: Hero

    private var hero: some View {
        VStack(spacing: 12) {
            Image("Logo")
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(height: 120)
                .padding(.top, store.lists.isEmpty ? 48 : 4)
                .padding(.bottom, 12)
                .accessibilityLabel("Wishbone")

            VStack(spacing: 4) {
                Text("Create and save wishlists with ease.")
                Text("No account. Everything stays on your phone.")
            }
            .font(.system(size: 17))
            .foregroundStyle(Theme.text)
            .multilineTextAlignment(.center)
            .padding(.bottom, 8)

            Button {
                showCreate = true
            } label: {
                Label("Create a Wishlist", systemImage: "plus")
            }
            .buttonStyle(PrimaryButtonStyle())
            .frame(maxWidth: 448)
        }
    }

    // MARK: My lists

    private var myLists: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("My Wishlists")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Theme.text)
                .padding(.top, 16)

            ForEach(store.sortedLists) { list in
                NavigationLink(value: list.id) {
                    ListRow(list: list)
                }
                .buttonStyle(CardPressStyle())
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).stroke(Theme.border))
                .shadow(color: .black.opacity(0.04), radius: 3, y: 1)
                .contextMenu {
                    Button(role: .destructive) {
                        listToDelete = list
                    } label: {
                        Label("Delete List", systemImage: "trash")
                    }
                }
            }
        }
    }

    // MARK: Latest gift ideas

    private var latestGifts: some View {
        VStack(spacing: 14) {
            Text("Latest Gift Ideas")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity)
                .padding(.top, 20)

            LazyVGrid(columns: columns, spacing: 14) {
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
                }
            }
        }
    }
}

struct ListRow: View {
    let list: Wishlist

    var body: some View {
        HStack(spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 3) {
                Text(list.name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text(summary)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                if let share = list.share {
                    Label(share.isOwner ? "Shared · PIN \(share.pin)" : "Shared with you", systemImage: "person.2.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.primary)
                        .labelStyle(.titleAndIcon)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
        .padding(12)
        .frame(minHeight: 76)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var summary: String {
        let count = list.items.count
        let items = count == 1 ? "1 item" : "\(count) items"
        return "\(items) · \(WishLogic.formatTotal(WishLogic.totals(list.items).total))"
    }

    private var thumbnail: some View {
        let image = list.items.first(where: { $0.imageURL != nil })?.imageURL
        return Group {
            if image != nil {
                ProductImage(urlString: image)
            } else {
                Rectangle().fill(Theme.primary.opacity(0.08))
                    .overlay(Image(systemName: "gift.fill").foregroundStyle(Theme.primary))
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct GiftCard: View {
    let gift: Gift
    let lists: [Wishlist]
    let onOpen: () -> Void
    let onAdd: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onOpen) {
                ProductImage(urlString: gift.imageURL)
                    .frame(height: 168)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(gift.title ?? "Untitled Product")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack {
                        if let price = WishLogic.formatPrice(gift.price) {
                            Text(price)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.text)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.muted)
                    }
                    if let merchant = WishLogic.cleanBrand(gift.merchant) {
                        Text(merchant)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(CardPressStyle())
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).stroke(Theme.border))
        .shadow(color: .black.opacity(0.04), radius: 3, y: 1)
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
