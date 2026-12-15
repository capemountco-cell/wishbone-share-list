import SwiftUI
import UIKit

struct ProductCard: View {
    let item: WishItem
    let showsClaims: Bool
    let onOpen: () -> Void
    let onClaim: () -> Void
    let onEdit: () -> Void
    let onRefresh: () -> Void
    let onDelete: () -> Void

    @State private var confirmDelete = false

    private var isClaimed: Bool { showsClaims && item.claimed }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Button(action: onOpen) {
                    ProductImage(urlString: item.imageURL)
                        .aspectRatio(4 / 5, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(item.displayTitle)")

                Menu {
                    menuItems
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.text)
                        .frame(width: 32, height: 32)
                        .background(.ultraThinMaterial, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Options for \(item.displayTitle)")

                if isClaimed {
                    claimedBadge
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(8)
                        .allowsHitTesting(false)
                }
            }

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.displayBrand)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Text(item.displayTitle)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.text)
                        .strikethrough(isClaimed, color: Theme.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if item.status == .partial {
                        Text("Details missing · tap ••• to edit")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                    }
                    if let note = item.note, !note.isEmpty {
                        Text(note)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(2)
                            .italic()
                    }
                    Spacer(minLength: 0)
                    HStack(alignment: .center) {
                        if let price = WishLogic.formatPrice(item.price) {
                            Text(price)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(Theme.text)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 16))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 28, height: 28)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(CardPressStyle())
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).stroke(Theme.border))
        .shadow(color: .black.opacity(0.05), radius: 3, y: 1)
        .opacity(isClaimed ? 0.75 : 1)
        .contextMenu { menuItems }
        .confirmationDialog("Delete this item?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: onDelete)
        }
        .accessibilityElement(children: .contain)
    }

    private var claimedBadge: some View {
        Label(item.claimedBy.map { "Claimed by \($0)" } ?? "Claimed", systemImage: "checkmark.seal.fill")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Theme.success, in: Capsule())
    }

    @ViewBuilder
    private var menuItems: some View {
        Button(action: onOpen) {
            Label("Open Product", systemImage: "safari")
        }
        if showsClaims {
            Button(action: onClaim) {
                if item.claimed {
                    Label("Unclaim", systemImage: "arrow.uturn.backward")
                } else {
                    Label("Claim Gift", systemImage: "checkmark.seal")
                }
            }
        }
        Button(action: onEdit) {
            Label("Edit Details", systemImage: "pencil")
        }
        Button(action: onRefresh) {
            Label("Refresh Details", systemImage: "arrow.clockwise")
        }
        Button {
            UIPasteboard.general.string = item.openURL?.absoluteString ?? item.url
        } label: {
            Label("Copy Link", systemImage: "doc.on.doc")
        }
        if let url = item.openURL {
            ShareLink(item: url, subject: Text(item.displayTitle)) {
                Label("Share Product", systemImage: "square.and.arrow.up")
            }
        }
        Divider()
        Button(role: .destructive) {
            confirmDelete = true
        } label: {
            Label("Delete", systemImage: "trash")
        }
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
        .presentationDetents([.medium, .large])
        .tint(Theme.primary)
    }

    private func clean(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
