import SwiftUI
import UIKit

struct ListView: View {
    let listID: UUID
    @Binding var path: [UUID]

    @Environment(WishlistStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("wb.sortOrder") private var sortRaw = SortOrder.priceHighToLow.rawValue
    @AppStorage("wb.clipboardSeen") private var clipboardSeen = -1

    @State private var input = ""
    @State private var showShare = false
    @State private var renaming = false
    @State private var renameText = ""
    @State private var editing: WishItem?
    @State private var browser: IdentifiableURL?
    @State private var confirmDelete = false
    @State private var clipboardOffer = false
    @State private var claimTarget: WishItem?
    @State private var claimNameDraft = ""
    @State private var importDraft: ImportDraft?
    @FocusState private var inputFocused: Bool

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    private var sort: SortOrder { SortOrder(rawValue: sortRaw) ?? .priceHighToLow }

    var body: some View {
        if let list = store.list(listID) {
            content(list)
        } else {
            ContentUnavailableView("This list is gone", systemImage: "gift", description: Text("It was deleted from this iPhone."))
                .background(Theme.background)
        }
    }

    private func content(_ list: Wishlist) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                header(list)
                totalBar(list)
                grid(list)
                footerLogo
            }
            .frame(maxWidth: Theme.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                if clipboardOffer { clipboardBanner }
                InputBar(text: $input, isAdding: store.isAdding(to: listID), focused: $inputFocused, onAdd: add, onPaste: pasteAndAdd)
            }
            .padding(.top, 8)
            .background(Theme.background.opacity(0.95).ignoresSafeArea(edges: .bottom))
        }
        .navigationTitle(list.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.background, for: .navigationBar)
        .toolbar { toolbarMenu(list) }
        .refreshable { await store.sync(listID, quiet: false) }
        .task(id: pollKey(list)) { await poll(list) }
        .onAppear { checkClipboard() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { checkClipboard() }
        }
        .sheet(isPresented: $showShare) { ShareListSheet(listID: listID) }
        .sheet(item: $importDraft) { draft in
            BatchImportSheet(listID: listID, text: draft.text)
        }
        .sheet(item: $editing) { item in
            EditItemSheet(item: item) { edited in
                Task {
                    do {
                        try await store.saveEdits(edited, in: listID)
                        store.show("Saved", .success)
                    } catch {
                        store.show(error)
                    }
                }
            }
        }
        .alert("Rename List", isPresented: $renaming) {
            TextField("List name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let name = renameText
                Task {
                    do { try await store.renameList(listID, to: name) } catch { store.show(error) }
                }
            }
        }
        .alert("Claim this gift?", isPresented: Binding(get: { claimTarget != nil }, set: { if !$0 { claimTarget = nil } })) {
            TextField("Your name (optional)", text: $claimNameDraft)
            Button("Cancel", role: .cancel) { claimTarget = nil }
            Button("Claim") {
                store.claimName = claimNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                if let item = claimTarget { setClaimed(true, item) }
                claimTarget = nil
            }
        } message: {
            Text("Others with this list will see it's taken, so nobody buys it twice.")
        }
        .confirmationDialog("Delete \"\(list.name)\"?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(list.share?.isOwner == true ? "Delete and Stop Sharing" : "Delete", role: .destructive) {
                path.removeAll { $0 == listID }
                Task { await store.deleteList(listID) }
            }
        } message: {
            Text(list.share?.isOwner == true
                 ? "This removes the list from this iPhone and from everyone you shared it with."
                 : "This removes the list from this iPhone.")
        }
        .productBrowser($browser)
    }

    // MARK: Header (PIN left, Share right — like the web app)

    private func header(_ list: Wishlist) -> some View {
        HStack(spacing: 16) {
            if let share = list.share {
                (Text("PIN: ").foregroundStyle(Theme.muted) + Text(share.pin).fontWeight(.bold).foregroundStyle(Theme.text))
                    .font(.system(size: 16))
                    .accessibilityLabel("PIN \(share.pin.map(String.init).joined(separator: " "))")
            } else {
                Label("Saved on this iPhone", systemImage: "iphone")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            Button {
                showShare = true
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
    }

    // MARK: Total + sort

    private func totalBar(_ list: Wishlist) -> some View {
        let totals = WishLogic.totals(list.items)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 16) {
                Text("Total: \(WishLogic.formatTotal(totals.total))")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .contentTransition(.numericText())
                Spacer(minLength: 0)
                Menu {
                    Picker("Sort", selection: $sortRaw) {
                        ForEach(SortOrder.allCases) { order in
                            Text(order.label).tag(order.rawValue)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(sort.shortLabel)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold))
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Theme.background)
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).stroke(Theme.border))
                }
                .accessibilityLabel("Sort, \(sort.label)")
            }
            if list.showsClaims && totals.claimedCount > 0 {
                Text("\(totals.claimedCount) claimed · \(WishLogic.formatTotal(totals.remaining)) still to get")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .animation(.default, value: totals)
    }

    // MARK: Grid

    @ViewBuilder
    private func grid(_ list: Wishlist) -> some View {
        let adding = store.isAdding(to: listID)
        if list.items.isEmpty && !adding {
            VStack(spacing: 8) {
                Image(systemName: "gift")
                    .font(.system(size: 36))
                    .foregroundStyle(Theme.primary.opacity(0.6))
                    .padding(.bottom, 4)
                Text("No items yet")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Theme.muted)
                Text("Paste a product link below to get started.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.muted)
                Text("Tip: copy one link, or a whole page of links, in Safari or any shopping app. Come back and Wishbone offers to add them.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 56)
        } else {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(0..<min(store.addingCount(to: listID), 4), id: \.self) { _ in
                    AddingCard()
                }
                ForEach(WishLogic.sorted(list.items, by: sort)) { item in
                    ProductCard(
                        item: item,
                        showsClaims: list.showsClaims,
                        onOpen: { browser = browsable(item.openURL) },
                        onClaim: { toggleClaim(item) },
                        onEdit: { editing = item },
                        onRefresh: { refresh(item) },
                        onDelete: { delete(item) }
                    )
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 12)
            .animation(.spring(duration: 0.35), value: list.items)
            .animation(.spring(duration: 0.35), value: sortRaw)
        }
    }

    private var footerLogo: some View {
        Button {
            path.removeAll()
        } label: {
            Image("Logo")
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(height: 64)
                .opacity(0.9)
                .frame(maxWidth: .infinity, minHeight: 88)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 20)
        .accessibilityLabel("Wishbone home")
    }

    @ToolbarContentBuilder
    private func toolbarMenu(_ list: Wishlist) -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                if list.isOwnedHere {
                    Button {
                        renameText = list.name
                        renaming = true
                    } label: {
                        Label("Rename List", systemImage: "pencil")
                    }
                }
                Button {
                    importDraft = ImportDraft(text: "")
                } label: {
                    Label("Import Links…", systemImage: "square.and.arrow.down.on.square")
                }
                Button {
                    showShare = true
                } label: {
                    Label(list.isShared ? "Sharing & PIN" : "Share List…", systemImage: "person.2")
                }
                if list.isOwnedHere {
                    Toggle(isOn: Binding(get: { list.surpriseMode }, set: { store.setSurpriseMode($0, for: listID) })) {
                        Label("Surprise Mode", systemImage: "eye.slash")
                    }
                }
                Divider()
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label(list.isOwnedHere ? "Delete List" : "Remove from This iPhone", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 44, height: 44)
            }
            .tint(Theme.text)
            .accessibilityLabel("List options")
        }
    }

    // MARK: Clipboard

    private var clipboardBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "link")
                .foregroundStyle(Theme.primary)
            Text("Add the links you copied?")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.text)
            Spacer(minLength: 0)
            Button("Not now") {
                dismissClipboardOffer()
            }
            .font(.system(size: 15))
            .foregroundStyle(Theme.muted)
            .frame(minHeight: 44)
            Button("Add") {
                let text = clipboardText()
                dismissClipboardOffer()
                addOrImport(text)
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(minHeight: 36)
            .background(Theme.accent, in: Capsule())
            .frame(minHeight: 44)
        }
        .padding(.horizontal, 14)
        .background(.white, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        .padding(.horizontal, 16)
        .frame(maxWidth: Theme.maxContentWidth)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// Checks for copied links without reading them (no paste prompt until the person taps Add).
    /// A copied link, or copied text that contains links (a Safari selection), both count.
    private func checkClipboard() {
        let pasteboard = UIPasteboard.general
        let change = pasteboard.changeCount
        guard change != clipboardSeen else {
            if clipboardOffer { withAnimation { clipboardOffer = false } }
            return
        }
        if pasteboard.hasURLs {
            withAnimation { clipboardOffer = true }
        } else if pasteboard.hasStrings {
            pasteboard.detectPatterns(for: [.probableWebURL]) { result in
                let found = (try? result.get())?.contains(.probableWebURL) == true
                DispatchQueue.main.async {
                    withAnimation { clipboardOffer = found && UIPasteboard.general.changeCount == change }
                }
            }
        } else {
            withAnimation { clipboardOffer = false }
        }
    }

    /// Everything on the clipboard: a copied text selection plus any copied links.
    private func clipboardText() -> String {
        let pasteboard = UIPasteboard.general
        var parts: [String] = []
        if let s = pasteboard.string { parts.append(s) }
        if let urls = pasteboard.urls { parts.append(contentsOf: urls.map(\.absoluteString)) }
        return parts.joined(separator: "\n")
    }

    private func dismissClipboardOffer() {
        clipboardSeen = UIPasteboard.general.changeCount
        withAnimation { clipboardOffer = false }
    }

    // MARK: Actions

    private func add() {
        let text = input
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        input = ""
        inputFocused = false
        addOrImport(text, restoreOnFailure: true)
    }

    private func pasteAndAdd() {
        let text = clipboardText()
        guard !text.isEmpty else {
            store.show("Copy a product link first, then tap Paste.", .info)
            return
        }
        dismissClipboardOffer()
        addOrImport(text)
    }

    /// One link is added right away; several open the import sheet so each becomes its own item.
    private func addOrImport(_ text: String, restoreOnFailure: Bool = false) {
        if WishLogic.extractURLs(from: text).count > 1 {
            importDraft = ImportDraft(text: text)
        } else {
            addText(text, restoreOnFailure: restoreOnFailure)
        }
    }

    private func addText(_ text: String, restoreOnFailure: Bool = false) {
        Task {
            do {
                let status = try await store.addItem(to: listID, text: text)
                if status == .full {
                    Haptics.success()
                    store.show("Item added", .success)
                } else {
                    Haptics.warning()
                    store.show("Link saved. Tap ••• → Edit to add details, or Refresh later.", .info)
                }
            } catch {
                Haptics.error()
                if restoreOnFailure { input = text }
                store.show(error)
            }
        }
    }

    private func toggleClaim(_ item: WishItem) {
        if item.claimed {
            setClaimed(false, item)
        } else if store.claimName.isEmpty && store.list(listID)?.isShared == true {
            claimNameDraft = ""
            claimTarget = item
        } else {
            setClaimed(true, item)
        }
    }

    private func setClaimed(_ claimed: Bool, _ item: WishItem) {
        Task {
            do {
                try await store.setClaimed(claimed, itemID: item.id, in: listID)
                Haptics.success()
            } catch {
                store.show(error)
            }
        }
    }

    private func refresh(_ item: WishItem) {
        Task {
            do {
                let found = try await store.refreshItem(item.id, in: listID)
                store.show(found ? "Details updated" : "The store didn't share more details. You can edit them.", found ? .success : .info)
            } catch {
                store.show(error)
            }
        }
    }

    private func delete(_ item: WishItem) {
        Task {
            do {
                try await store.deleteItem(item.id, from: listID)
                Haptics.tap()
                store.show("Item deleted", .success)
            } catch {
                store.show(error)
            }
        }
    }

    // MARK: Live sync for shared lists

    private func pollKey(_ list: Wishlist) -> String {
        "\(list.isShared)-\(scenePhase == .active)"
    }

    private func poll(_ list: Wishlist) async {
        guard list.isShared, scenePhase == .active else { return }
        while !Task.isCancelled {
            await store.sync(listID)
            try? await Task.sleep(for: .seconds(8))
        }
    }
}

/// Bottom bar: [ Paste a link from any site | Paste ]
struct InputBar: View {
    @Binding var text: String
    let isAdding: Bool
    var focused: FocusState<Bool>.Binding
    let onAdd: () -> Void
    let onPaste: () -> Void

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(spacing: 8) {
            TextField("Paste a link from any site", text: $text)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .focused(focused)
                .onSubmit(onAdd)
                .font(.system(size: 16))
                .foregroundStyle(Color(hex: 0x333333))
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .disabled(isAdding)

            Button {
                isEmpty ? onPaste() : onAdd()
            } label: {
                Group {
                    if isAdding {
                        ProgressView().tint(.white)
                    } else {
                        Text(isEmpty ? "Paste" : "Add")
                    }
                }
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .frame(minWidth: 76, minHeight: 44)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            }
            .disabled(isAdding)
            .opacity(isAdding ? 0.6 : 1)
            .accessibilityLabel(isAdding ? "Adding" : (isEmpty ? "Paste link" : "Add link"))
        }
        .padding(8)
        .frame(minHeight: 60)
        .background(Color.white, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                .stroke(focused.wrappedValue ? Theme.accent : Theme.inputBorder, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.06), radius: 10, y: 2)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: Theme.maxContentWidth)
    }
}

struct AddingCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(Theme.inputFill)
                .aspectRatio(4 / 5, contentMode: .fit)
                .overlay(ProgressView().tint(Theme.primary))
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 4).fill(Theme.border).frame(width: 60, height: 10)
                RoundedRectangle(cornerRadius: 4).fill(Theme.border).frame(height: 12)
                Text("Reading product…")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            }
            .padding(10)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).stroke(Theme.border))
        .accessibilityLabel("Adding item")
    }
}

/// Text handed to the import sheet.
struct ImportDraft: Identifiable {
    let id = UUID()
    let text: String
}
