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
    @State private var editingNote = false
    @State private var renameText = ""
    @State private var editing: WishItem?
    @State private var browser: IdentifiableURL?
    @State private var confirmDelete = false
    @State private var clipboardOffer = false
    @State private var claimTarget: WishItem?
    @State private var claimNameDraft = ""
    @State private var importDraft: ImportDraft?
    @State private var selected: SelectedItem?
    @FocusState private var inputFocused: Bool

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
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
            VStack(alignment: .leading, spacing: 16) {
                summaryCard(list)
                noteCard(list)
                if !list.items.isEmpty { sortChips }
                grid(list)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: Theme.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        // Only shared lists have anything to refresh. Kept on the scroll view itself so
        // sheets opened from this screen don't inherit pull to refresh.
        .refreshable(when: list.isShared) { await store.sync(listID, quiet: false) }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if clipboardOffer { clipboardCard(list) }
                InputBar(text: $input, isAdding: store.isAdding(to: listID), focused: $inputFocused, onAdd: add, onPaste: pasteAndAdd)
            }
            .padding(.top, 10)
            .background(
                Theme.background
                    .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 2) }
                    .ignoresSafeArea(edges: .bottom)
            )
        }
        .navigationTitle(list.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(Theme.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(Theme.text)
        .toolbar { toolbarMenu(list) }
        .task(id: pollKey(list)) { await poll(list) }
        .onAppear { checkClipboard() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { checkClipboard() }
        }
        .onChange(of: ReminderRouter.shared.target, initial: true) { _, target in
            openReminder(target, in: list)
        }
        .sheet(isPresented: $showShare) { ShareListSheet(listID: listID) }
        .sheet(item: $importDraft) { draft in
            BatchImportSheet(listID: listID, text: draft.text)
        }
        .sheet(item: $selected) { selection in
            ItemDetailSheet(
                listID: listID,
                itemID: selection.id,
                onOpen: { item in afterClosingDetail { browser = browsable(item.openURL) } },
                onClaim: { item in toggleClaim(item) },
                onEdit: { item in afterClosingDetail { editing = item } },
                onRefresh: { item in refresh(item) },
                onDelete: { item in delete(item) }
            )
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
        .nameModal(isPresented: $editingNote, title: "Note", systemImage: "note.text", placeholder: "Shoe size 7.5, ring size 6…",
                   initial: { store.list(listID)?.notes ?? "" },
                   style: NameModalStyle(fieldLabel: "Sizes, colours, anything worth knowing", multiline: true, allowEmpty: true,
                                         footnote: "Friends see this note when you share the list.",
                                         badgeTint: Theme.sunTint, badgeInk: Theme.sunInk)) { text in
            Task {
                do { try await store.setNotes(text, for: listID) } catch { store.show(error) }
            }
        }
        .nameModal(isPresented: $renaming, title: "Rename list", systemImage: "pencil", placeholder: "List name",
                   initial: { renameText }) { name in
            Task {
                do { try await store.renameList(listID, to: name) } catch { store.show(error) }
            }
        }
        .alert("I'm buying it", isPresented: Binding(get: { claimTarget != nil }, set: { if !$0 { claimTarget = nil } })) {
            TextField("Your name (optional)", text: $claimNameDraft)
            Button("Cancel", role: .cancel) { claimTarget = nil }
            Button("I'm buying it") {
                store.claimName = claimNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                if let item = claimTarget { setClaimed(true, item) }
                claimTarget = nil
            }
        } message: {
            Text("Others with this list will see it's taken, so nobody buys it twice.")
        }
        .confirmationDialog("Delete \"\(list.name)\"?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(list.share?.isOwner == true ? "Delete and stop sharing" : "Delete", role: .destructive) {
                path.removeAll { $0 == listID }
                store.removeList(listID)
            }
        } message: {
            Text(list.share?.isOwner == true
                 ? "This removes the list from this iPhone and from everyone you shared it with."
                 : "This removes the list from this iPhone.")
        }
        .productBrowser($browser)
    }

    /// A tapped reminder for a gift on this list opens that gift.
    private func openReminder(_ target: ReminderTarget?, in list: Wishlist) {
        guard let target, target.listID == listID else { return }
        ReminderRouter.shared.target = nil
        guard list.items.contains(where: { $0.id == target.itemID }) else {
            store.show("That gift isn't on this list anymore", .info)
            return
        }
        let open = { selected = SelectedItem(id: target.itemID) }
        if selected != nil || editing != nil || showShare || importDraft != nil {
            selected = nil
            editing = nil
            showShare = false
            importDraft = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: open)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: open)
        }
    }

    /// Sheets can't stack, so close the gift sheet first, then show the next thing.
    private func afterClosingDetail(_ next: @escaping () -> Void) {
        selected = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: next)
    }

    // MARK: Note

    /// A small sticky under the summary for things that aren't gifts (sizes, colours). Only the owner can edit it.
    @ViewBuilder
    private func noteCard(_ list: Wishlist) -> some View {
        let editable = list.isOwnedHere
        if !list.notes.isEmpty {
            let card = HStack(alignment: .top, spacing: 10) {
                Image(systemName: "note.text")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.sunInk)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Note")
                        .font(.wb(.footnote, .black))
                        .foregroundStyle(Theme.sunInk)
                    Text(list.notes)
                        .font(.wb(.body, .heavy))
                        .foregroundStyle(Theme.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if editable {
                    Image(systemName: "pencil")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.sunInk)
                        .frame(width: 32, height: 32)
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: 0xFFF6D6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color(hex: 0xF3DE9A), lineWidth: 2)
            }
            .accessibilityElement(children: .combine)

            if editable {
                Button { editingNote = true } label: { card }
                    .buttonStyle(CardPressStyle())
                    .accessibilityHint("Edit the note")
            } else {
                card
            }
        } else if editable {
            Button {
                editingNote = true
            } label: {
                Label("Add a note: sizes, colours, anything", systemImage: "note.text")
                    .font(.wb(.subheadline, .black))
                    .foregroundStyle(Theme.sunInk)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color(hex: 0xE5D9B3), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Summary

    private func summaryCard(_ list: Wishlist) -> some View {
        let totals = WishLogic.totals(list.items)
        let count = list.items.count
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                IconBadge(systemImage: list.occasion.symbol, tint: list.occasion.tint, ink: list.occasion.ink, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(WishLogic.formatTotal(totals.total))
                        .font(.wb(.title, .black))
                        .foregroundStyle(Theme.text)
                        .contentTransition(.numericText())
                    Text(count == 1 ? "1 gift" : "\(count) gifts")
                        .font(.wb(.subheadline, .bold))
                        .foregroundStyle(Theme.muted)
                    if list.showsClaims && totals.claimedCount > 0 {
                        Text("\(totals.claimedCount) claimed · \(WishLogic.formatTotal(totals.remaining)) to go")
                            .font(.wb(.footnote, .bold))
                            .foregroundStyle(Theme.success)
                    }
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { summaryButtons(list) }
                VStack(spacing: 10) { summaryButtons(list) }
            }

            Label {
                if let share = list.share {
                    Text("Shared · PIN \(share.pin)")
                        .accessibilityLabel("Shared. PIN \(share.pin.map(String.init).joined(separator: " "))")
                } else {
                    Text("Private: only on this iPhone until you share it")
                }
            } icon: {
                Image(systemName: list.isShared ? "person.2.fill" : "lock.fill")
            }
            .font(.wb(.footnote, .bold))
            .foregroundStyle(Theme.muted)

            if list.surpriseMode && list.isOwnedHere {
                Label("Surprise mode: you won't see which gifts friends are buying", systemImage: "eye.slash.fill")
                    .font(.wb(.footnote, .bold))
                    .foregroundStyle(Theme.grapeInk)
            }
        }
        .wbCard(padding: 16)
        .animation(.default, value: totals)
    }

    @ViewBuilder
    private func summaryButtons(_ list: Wishlist) -> some View {
        Button {
            showShare = true
        } label: {
            Label(list.isShared ? "Sharing" : "Share list", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(.chunkyBlue)
        Button {
            importDraft = ImportDraft(text: "")
        } label: {
            Label("Add many", systemImage: "plus.square.on.square")
        }
        .buttonStyle(ChunkyButtonStyle(fill: .white, edge: Theme.edge, foreground: Theme.text, stroke: Theme.border, height: 50))
    }

    private var sortChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SortOrder.allCases) { order in
                    Button {
                        withAnimation(.spring(duration: 0.35)) { sortRaw = order.rawValue }
                        Haptics.tap()
                    } label: {
                        Text(order.chipLabel)
                    }
                    .buttonStyle(ChipButtonStyle(selected: order == sort))
                    .accessibilityLabel("Sort: \(order.label)")
                    .accessibilityAddTraits(order == sort ? .isSelected : [])
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: Grid

    @ViewBuilder
    private func grid(_ list: Wishlist) -> some View {
        let adding = store.isAdding(to: listID)
        if list.items.isEmpty && !adding {
            VStack(spacing: 10) {
                IconBadge(systemImage: "gift.fill", tint: Theme.pinkTint, ink: Theme.pinkInk, size: 72)
                    .padding(.bottom, 4)
                Text("Nothing here yet")
                    .font(.wb(.title3, .black))
                    .foregroundStyle(Theme.text)
                Text("Copy a product link in Safari or any shopping app, then tap Paste below. Copy a whole page of links and we'll add each one.")
                    .font(.wb(.subheadline, .semibold))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                Text("Or tap Share in Safari and pick Wishbone.")
                    .font(.wb(.footnote, .bold))
                    .foregroundStyle(Theme.outline)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.vertical, 32)
            .wbCard()
        } else {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(0..<min(store.addingCount(to: listID), 4), id: \.self) { _ in
                    AddingCard()
                }
                ForEach(WishLogic.sorted(list.items, by: sort)) { item in
                    ProductCard(
                        item: item,
                        showsClaims: list.showsClaims,
                        onTap: { selected = SelectedItem(id: item.id) },
                        onOpen: { browser = browsable(item.openURL) },
                        onClaim: { toggleClaim(item) },
                        onEdit: { editing = item },
                        onDelete: { delete(item) }
                    )
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.35), value: list.items)
            .animation(.spring(duration: 0.35), value: sortRaw)
        }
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
                        Label("Rename", systemImage: "pencil")
                    }
                    Toggle(isOn: Binding(get: { list.surpriseMode }, set: { on in
                        store.setSurpriseMode(on, for: listID)
                        Haptics.tap()
                        store.show(on ? "Surprise mode on: gifts friends are buying stay hidden from you"
                                      : "Surprise mode off: you'll see which gifts are claimed", .info)
                    })) {
                        Label("Surprise mode", systemImage: "eye.slash")
                    }
                }
                Divider()
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label(list.isOwnedHere ? "Delete list" : "Remove from this iPhone", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(Theme.text)
                    .frame(width: 40, height: 40)
                    .background(Color.white, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.border, lineWidth: 2))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("List options")
        }
    }

    // MARK: Clipboard

    private func clipboardCard(_ list: Wishlist) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBadge(systemImage: "link", tint: Theme.skyTint, ink: Theme.skyInk, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("You copied a link")
                        .font(.wb(.headline, .heavy))
                        .foregroundStyle(Theme.text)
                    Text("Want it on this list?")
                        .font(.wb(.subheadline, .semibold))
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                CloseButton { dismissClipboardOffer() }
                    .accessibilityLabel("Not now")
            }
            Button {
                let text = clipboardText()
                dismissClipboardOffer()
                addOrImport(text)
            } label: {
                Text("Add to \(list.name)").lineLimit(1)
            }
            .buttonStyle(ChunkyButtonStyle(height: 50))
        }
        .wbCard(padding: 14)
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
                    store.show("Added to your list", .success)
                } else {
                    Haptics.warning()
                    store.show("Link saved. Tap it to add the details.", .info)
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
                ItemReminders.cancel(itemID: item.id)
                Haptics.tap()
                store.show("Removed", .success)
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

/// Bottom bar: a link field and a chunky Paste / Add button.
struct InputBar: View {
    @Binding var text: String
    let isAdding: Bool
    var focused: FocusState<Bool>.Binding
    let onAdd: () -> Void
    let onPaste: () -> Void

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "link")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
                TextField("Paste a product link", text: $text)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused(focused)
                    .onSubmit(onAdd)
                    .font(.wb(.body, .bold))
                    .foregroundStyle(Theme.text)
                    .disabled(isAdding)
                    .layoutPriority(1)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .background(Color.white, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                    .strokeBorder(focused.wrappedValue ? Theme.primary : Theme.inputBorder, lineWidth: 2)
            )
            .contentShape(Rectangle())
            .onTapGesture { focused.wrappedValue = true }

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
                .frame(minWidth: 56)
            }
            .buttonStyle(ChunkyButtonStyle(height: 52, fullWidth: false))
            .fixedSize()
            .disabled(isAdding)
            .accessibilityLabel(isAdding ? "Adding" : (isEmpty ? "Paste link" : "Add link"))
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .frame(maxWidth: Theme.maxContentWidth)
    }
}

struct AddingCard: View {
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.sunken)
                .aspectRatio(4 / 5, contentMode: .fit)
                .overlay(
                    Image(systemName: "gift.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(Theme.primary.opacity(0.55))
                        .scaleEffect(pulse ? 1.12 : 0.92)
                )
                .padding(8)
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 4).fill(Theme.border).frame(width: 60, height: 10)
                RoundedRectangle(cornerRadius: 4).fill(Theme.border).frame(height: 12)
                Text("Finding details…")
                    .font(.wb(.footnote, .bold))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .wbCard()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Adding a gift")
    }
}

/// The gift whose details sheet is open.
struct SelectedItem: Identifiable, Hashable {
    let id: String
}

/// Text handed to the import sheet.
struct ImportDraft: Identifiable {
    let id = UUID()
    let text: String
}

extension View {
    /// Pull to refresh only when there's something to refresh.
    @ViewBuilder
    func refreshable(when enabled: Bool, action: @escaping @Sendable () async -> Void) -> some View {
        if enabled { refreshable(action: action) } else { self }
    }
}
