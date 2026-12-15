import SwiftUI
import UIKit

/// A gift on a list. Tap for details; touch and hold for quick actions.
struct ProductCard: View {
    let item: WishItem
    let showsClaims: Bool
    let onTap: () -> Void
    let onOpen: () -> Void
    let onClaim: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var isClaimed: Bool { showsClaims && item.claimed }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topLeading) {
                    ProductImage(urlString: item.imageURL)
                        .aspectRatio(4 / 5, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .opacity(isClaimed ? 0.6 : 1)
                    if isClaimed {
                        Tag(text: item.claimedBy.map { "Claimed by \($0)" } ?? "Claimed", systemImage: "checkmark",
                            fill: Theme.success, ink: .white)
                            .padding(8)
                    } else if item.status == .partial {
                        Tag(text: "Needs details", systemImage: "pencil", fill: Theme.sunTint, ink: Theme.sunInk)
                            .padding(8)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.displayBrand)
                        .font(.wb(.footnote, .heavy))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Text(item.displayTitle)
                        .font(.wb(.subheadline, .heavy))
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let price = WishLogic.formatPrice(item.price) {
                        Text(price)
                            .font(.wb(.headline, .black))
                            .foregroundStyle(Theme.primaryInk)
                            .padding(.top, 1)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(6)
            .frame(maxHeight: .infinity, alignment: .top)
            .wbCard()
        }
        .buttonStyle(CardPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Shows details and actions")
        .contextMenu {
            Button(action: onOpen) { Label("View in Store", systemImage: "cart") }
            if showsClaims {
                Button(action: onClaim) {
                    Label(item.claimed ? "Unclaim" : "I'm Buying It", systemImage: item.claimed ? "arrow.uturn.backward" : "checkmark")
                }
            }
            Button(action: onEdit) { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive, action: onDelete) { Label("Remove", systemImage: "trash") }
        }
    }

    private var accessibilityText: String {
        var parts = [item.displayTitle, item.displayBrand]
        if let price = WishLogic.formatPrice(item.price) { parts.append(price) }
        if isClaimed { parts.append("claimed") }
        return parts.joined(separator: ", ")
    }
}

/// Everything you can do with one gift, as big friendly buttons.
struct ItemDetailSheet: View {
    let listID: UUID
    let itemID: String
    let onOpen: (WishItem) -> Void
    let onClaim: (WishItem) -> Void
    let onEdit: (WishItem) -> Void
    let onRefresh: (WishItem) -> Void
    let onDelete: (WishItem) -> Void

    @Environment(WishlistStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var reminder: ReminderPlan?
    @State private var editingReminder = false
    @State private var changingPhoto = false

    var body: some View {
        let list = store.list(listID)
        if let item = list?.items.first(where: { $0.id == itemID }) {
            content(item, showsClaims: list?.showsClaims ?? true, shared: list?.isShared ?? false)
        } else {
            VStack(spacing: 12) {
                Text("This gift was removed.")
                    .font(.wb(.headline, .heavy))
                Button("Close") { dismiss() }.buttonStyle(.chunkyWhite)
            }
            .padding(24)
            .presentationDetents([.large])
        }
    }

    private func content(_ item: WishItem, showsClaims: Bool, shared: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Spacer()
                    CloseButton { dismiss() }
                }
                .padding(.bottom, -12)

                HStack(alignment: .center, spacing: 16) {
                    Button {
                        changingPhoto = true
                    } label: {
                        ProductImage(urlString: item.imageURL)
                            .frame(width: 120, height: 150)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(alignment: .bottom) {
                                Label("Change", systemImage: "photo.on.rectangle")
                                    .font(.wb(.caption, .black))
                                    .foregroundStyle(Theme.text)
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: 30)
                                    .background(.white.opacity(0.94), in: Capsule())
                                    .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1.5))
                                    .padding(.bottom, 8)
                            }
                    }
                    .buttonStyle(CardPressStyle())
                    .accessibilityLabel("Change photo")
                    .accessibilityHint("Pick a photo that matches the colour you want")
                    VStack(alignment: .leading, spacing: 6) {
                        Text([item.displayBrand, URL(string: item.url)?.host?.replacingOccurrences(of: "www.", with: "")].compactMap { $0 }.uniqued().joined(separator: " · "))
                            .font(.wb(.subheadline, .heavy))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                        Text(item.displayTitle)
                            .font(.wb(.title3, .black))
                            .foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        if let price = WishLogic.formatPrice(item.price) {
                            Text(price)
                                .font(.wb(.title2, .black))
                                .foregroundStyle(Theme.primaryInk)
                        }
                    }
                }

                if let note = item.note, !note.isEmpty {
                    Label(note, systemImage: "text.quote")
                        .font(.wb(.subheadline, .semibold))
                        .foregroundStyle(Theme.outline)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.sunken, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                if item.status == .partial {
                    Label("The store didn't share all the details. Tap Edit to fill them in, or Refresh to try again.", systemImage: "info.circle")
                        .font(.wb(.subheadline, .semibold))
                        .foregroundStyle(Theme.sunInk)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.sunTint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                VStack(spacing: 10) {
                    Button { onOpen(item) } label: {
                        Label("View in store", systemImage: "cart")
                    }
                    .buttonStyle(.chunky)

                    if showsClaims {
                        if item.claimed {
                            Button { onClaim(item) } label: {
                                Label(item.claimedBy.map { "Claimed by \($0) · Undo" } ?? "Claimed · Undo", systemImage: "arrow.uturn.backward")
                            }
                            .buttonStyle(.chunkyWhite)
                        } else {
                            Button { onClaim(item) } label: {
                                Label("I'm buying it", systemImage: "checkmark")
                            }
                            .buttonStyle(.chunkyGreen)
                        }
                        Text(shared ? "Claiming tells everyone with the list it's taken." : "Mark it once it's bought, so you can keep track.")
                            .font(.wb(.subheadline, .semibold))
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                }

                HStack(alignment: .top, spacing: 8) {
                    action("Edit", "pencil", Theme.sunTint, Theme.sunInk) { onEdit(item) }
                    action("Refresh", "arrow.clockwise", Theme.skyTint, Theme.skyInk) { onRefresh(item) }
                    action(reminder?.shortSummary() ?? "Remind", reminder == nil ? "bell" : "bell.badge.fill", Theme.grapeTint, Theme.grapeInk) {
                        editingReminder = true
                    }
                    .accessibilityLabel(reminder.map { "Reminder, \($0.summary())" } ?? "Remind me")
                    .accessibilityHint("Get a notification about this gift at a time you pick")
                    if let url = item.openURL {
                        ShareLink(item: url, subject: Text(item.displayTitle)) {
                            actionLabel("Share", "square.and.arrow.up", Theme.mintTint, Theme.mintInk)
                        }
                        .buttonStyle(CardPressStyle())
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 4)

                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Remove from list", systemImage: "trash")
                        .font(.wb(.body, .heavy))
                        .foregroundStyle(Theme.danger)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.pinkTint, lineWidth: 2))
                        .contentShape(Rectangle())
                }
                .buttonStyle(CardPressStyle())
                .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Theme.dialogRadius)
        .scrollBounceBehavior(.basedOnSize)
        .presentationBackground(.white)
        .confirmationDialog("Remove this gift?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                dismiss()
                onDelete(item)
            }
        }
        .task(id: item.id) { await loadReminder() }
        .sheet(isPresented: $changingPhoto) {
            PhotoPickerSheet(listID: listID, item: item)
        }
        .sheet(isPresented: $editingReminder) {
            ReminderSheet(item: item, existing: reminder) { plan in
                setReminder(plan, for: item)
            } onRemove: {
                ItemReminders.cancel(itemID: item.id)
                withAnimation { reminder = nil }
                store.show("Reminder removed", .info)
            }
        }
    }

    private func loadReminder() async {
        let plan = await ItemReminders.pending(itemID: itemID)
        withAnimation { reminder = plan }
    }

    private func setReminder(_ plan: ReminderPlan, for item: WishItem) {
        let listName = store.list(listID)?.name ?? "Wishbone"
        Task {
            switch await ItemReminders.schedule(plan, for: ReminderTarget(listID: listID, itemID: item.id), item: item, listName: listName) {
            case .scheduled:
                Haptics.success()
                withAnimation { reminder = plan }
                store.show("I'll remind you \(plan.summary().lowercasedFirst)", .success)
            case .denied:
                store.show("Turn on notifications for Wishbone in Settings to get reminders.", .error)
            case .failed:
                store.show("Couldn't set that reminder. Try again.", .error)
            }
        }
    }

    private func action(_ title: String, _ icon: String, _ tint: Color, _ ink: Color, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            actionLabel(title, icon, tint, ink)
        }
        .buttonStyle(CardPressStyle())
        .frame(maxWidth: .infinity)
    }

    private func actionLabel(_ title: String, _ icon: String, _ tint: Color, _ ink: Color) -> some View {
        VStack(spacing: 8) {
            IconBadge(systemImage: icon, tint: tint, ink: ink, size: 56)
            Text(title)
                .font(.wb(.subheadline, .heavy))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 88)
        .contentShape(Rectangle())
    }
}

private extension String {
    /// "Today 8:00 PM" → "today 8:00 PM", so it reads well mid-sentence.
    var lowercasedFirst: String {
        guard let first else { return self }
        let word = prefix { $0 != " " }
        // Keep weekday and month names capitalised.
        if ["Today", "Tomorrow", "Every", "Monthly"].contains(String(word)) {
            return first.lowercased() + dropFirst()
        }
        return self
    }
}

private extension Array where Element == String {
    /// Drops repeats, ignoring case ("Zara · zara.com" stays, "Zara · Zara" doesn't).
    func uniqued() -> [String] {
        var seen = Set<String>()
        return filter { seen.insert($0.lowercased()).inserted }
    }
}

struct EditItemSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: WishItem
    let onSave: (WishItem) -> Void

    @State private var title: String
    @State private var brand: String
    @State private var price: String
    @State private var note: String

    init(item: WishItem, onSave: @escaping (WishItem) -> Void) {
        self.item = item
        self.onSave = onSave
        _title = State(initialValue: item.title ?? "")
        _brand = State(initialValue: item.brand ?? "")
        _price = State(initialValue: item.price.map { String(format: "%.2f", $0) } ?? "")
        _note = State(initialValue: item.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Product name", text: $title, axis: .vertical)
                        .lineLimit(1...3)
                    TextField("Brand", text: $brand)
                    HStack {
                        Text("$").foregroundStyle(Theme.muted)
                        TextField("Price", text: $price)
                            .keyboardType(.decimalPad)
                    }
                } header: {
                    Text("Product")
                }
                Section {
                    TextField("Size, color, or anything else", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                } header: {
                    Text("Note")
                }
                Section {
                    Text(item.url)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .textSelection(.enabled)
                        .lineLimit(3)
                } header: {
                    Text("Link")
                }
            }
            .navigationTitle("Edit Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var edited = item
                        edited.title = clean(title)
                        edited.brand = clean(brand)
                        edited.price = WishLogic.parsePrice(price)
                        edited.note = clean(note)
                        onSave(edited)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
        .tint(Theme.primary)
    }

    private func clean(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
