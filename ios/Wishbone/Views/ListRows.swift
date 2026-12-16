import SwiftUI
import UIKit

/// Home's wishlists as compact rows, inside a `List`.
/// - Tap: open the list.
/// - Touch and hold, then drag: move it right there; the page scrolls near the edges (iOS's own list reordering).
/// - Swipe left: delete, with Undo.
struct ListRows: View {
    let lists: [Wishlist]
    let onOpen: (UUID) -> Void
    let onMove: ([UUID]) -> Void
    let onDelete: (Wishlist) -> Void

    var body: some View {
        ForEach(lists) { list in
            Button {
                onOpen(list.id)
            } label: {
                row(list)
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 5, leading: 20, bottom: 5, trailing: 20))
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive) {
                    Haptics.tap()
                    withAnimation { onDelete(list) }
                } label: {
                    Label(list.isOwnedHere ? "Delete" : "Remove", systemImage: "trash")
                }
                .tint(Theme.danger)
            }
            .accessibilityHint("Opens the list")
            .accessibilityAction(named: "Move up") { move(list.id, by: -1) }
            .accessibilityAction(named: "Move down") { move(list.id, by: 1) }
            .accessibilityAction(named: list.isOwnedHere ? "Delete" : "Remove") { onDelete(list) }
        }
        .onMove { from, to in
            var ids = lists.map(\.id)
            ids.move(fromOffsets: from, toOffset: to)
            UISelectionFeedbackGenerator().selectionChanged()
            onMove(ids)
        }
    }

    private func move(_ id: UUID, by step: Int) {
        var ids = lists.map(\.id)
        guard let i = ids.firstIndex(of: id), ids.indices.contains(i + step) else { return }
        ids.swapAt(i, i + step)
        onMove(ids)
    }

    private func row(_ list: Wishlist) -> some View {
        HStack(spacing: 12) {
            thumbnail(list)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(list.name)
                        .font(.wb(.headline, .black))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Image(systemName: list.share == nil ? "lock.fill" : "person.2.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.muted.opacity(0.8))
                        .accessibilityLabel(list.share == nil ? "Private" : (list.share?.isOwner == true ? "Shared" : "Friend's list"))
                }
                Text(Self.summary(list))
                    .font(.wb(.subheadline, .bold))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.muted.opacity(0.75))
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .frame(minHeight: 72)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Theme.border, lineWidth: 2)
        }
        .contentShape(Rectangle())
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    static func summary(_ list: Wishlist) -> String {
        let count = list.items.count
        guard count > 0 else { return "No gifts yet" }
        let gifts = count == 1 ? "1 gift" : "\(count) gifts"
        return "\(gifts) · \(WishLogic.formatTotal(WishLogic.totals(list.items).total))"
    }

    private func thumbnail(_ list: Wishlist) -> some View {
        let images = Array(list.items.compactMap(\.imageURL).prefix(4))
        return Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            ForEach(0..<2, id: \.self) { r in
                GridRow {
                    ForEach(0..<2, id: \.self) { c in
                        let i = r * 2 + c
                        Group {
                            if i < images.count {
                                ProductImage(urlString: images[i], tint: .white)
                            } else {
                                Rectangle().fill(Color.white)
                            }
                        }
                        .frame(width: 20.5, height: 20.5)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
        }
        .padding(4)
        .frame(width: 52, height: 52)
        .background(list.occasion.tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// "Deleted Bre · Undo", shown above the bottom bar for a few seconds.
struct UndoBar: View {
    let name: String
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "trash.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.pinkTint)
                .accessibilityHidden(true)
            Text("Deleted \(name)")
                .font(.wb(.subheadline, .heavy))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 8)
            Button(action: onUndo) {
                Text("Undo")
                    .font(.wb(.subheadline, .black))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 40)
                    .background(Color.white, in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Undo delete")
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 4)
        .background(Theme.text, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .frame(maxWidth: Theme.maxContentWidth)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .onAppear {
            UIAccessibility.post(notification: .announcement, argument: "Deleted \(name). Undo is available.")
        }
    }
}
