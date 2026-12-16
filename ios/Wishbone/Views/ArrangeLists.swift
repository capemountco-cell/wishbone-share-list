import SwiftUI
import UIKit

/// The list cards on Home.
/// - Tap: open the list.
/// - Touch and hold, or tap ≡: switch to Arrange, where lists are short rows you drag into order.
/// Holding never deletes: that's a swipe in Arrange, with Undo.
struct ListCards: View {
    let lists: [Wishlist]
    let onOpen: (UUID) -> Void
    let onArrange: (UUID?) -> Void
    /// VoiceOver's Delete action: asks first.
    let onAskDelete: (Wishlist) -> Void

    var body: some View {
        VStack(spacing: 16) {
            ForEach(lists) { list in
                card(list)
            }
        }
    }

    private func card(_ list: Wishlist) -> some View {
        ListCard(list: list)
            // UIKit recognizers, so a swipe that starts on a card still scrolls the page.
            .overlay {
                HoldSurface(
                    onTap: { onOpen(list.id) },
                    onHold: {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        onArrange(list.id)
                    }
                )
                .accessibilityHidden(true)
            }
            .overlay(alignment: .bottomTrailing) {
                Button {
                    Haptics.tap()
                    onArrange(list.id)
                } label: {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Theme.muted.opacity(0.75))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .padding(.trailing, 10)
                .padding(.bottom, 14)
                .accessibilityHidden(true)
            }
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens the list")
            .accessibilityAction { onOpen(list.id) }
            .accessibilityAction(named: "Arrange lists") { onArrange(list.id) }
            .accessibilityAction(named: list.isOwnedHere ? "Delete" : "Remove") { onAskDelete(list) }
    }
}

/// Arrange: every list as a short row. Hold a row and drag; the others slide out of the way and the page scrolls
/// near the edges (iOS's own list reordering). Swipe a row left to delete it.
struct ArrangeLists: View {
    let title: String
    let lists: [Wishlist]
    let focus: UUID?
    let onMove: ([UUID]) -> Void
    let onDelete: (Wishlist) -> Void
    let onDone: () -> Void

    @State private var flash: UUID?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Color.clear.frame(width: 76, height: 44)
                Text(title)
                    .font(.wb(.title2, .black))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                Button("Done", action: onDone)
                    .buttonStyle(ChunkyButtonStyle(height: 44, radius: 14, fullWidth: false, font: .wb(.body, .black), horizontalPadding: 14))
                    .frame(width: 76)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            Text("Hold a list and drag to change the order. Swipe left to delete.")
                .font(.wb(.subheadline, .bold))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 8)

            ScrollViewReader { proxy in
                List {
                    ForEach(lists) { list in
                        row(list)
                            .id(list.id)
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
                    }
                    .onMove { from, to in
                        var ids = lists.map(\.id)
                        ids.move(fromOffsets: from, toOffset: to)
                        UISelectionFeedbackGenerator().selectionChanged()
                        onMove(ids)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .onAppear {
                    guard let focus else { return }
                    flash = focus
                    proxy.scrollTo(focus, anchor: .center)
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.2))
                        withAnimation(.easeOut(duration: 0.4)) { flash = nil }
                    }
                }
            }
        }
        .frame(maxWidth: Theme.maxContentWidth)
        .frame(maxWidth: .infinity)
    }

    private func row(_ list: Wishlist) -> some View {
        let lit = flash == list.id
        return HStack(spacing: 12) {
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
                        .accessibilityLabel(list.share == nil ? "Private" : "Shared")
                }
                Text(ListCard.summary(list))
                    .font(.wb(.subheadline, .bold))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(lit ? Theme.primary : Theme.muted.opacity(0.75))
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .frame(minHeight: 72)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(lit ? Theme.primary : Theme.border, lineWidth: lit ? 2.5 : 2)
        }
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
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

/// Tap and touch-and-hold for one card, on UIKit recognizers: the hold fails as soon as the finger moves, so a
/// swipe that starts on a card scrolls the page.
private struct HoldSurface: UIViewRepresentable {
    var onTap: () -> Void
    var onHold: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.hold(_:)))
        hold.minimumPressDuration = 0.4
        hold.allowableMovement = 10
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap))
        tap.require(toFail: hold)
        view.addGestureRecognizer(hold)
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject {
        var parent: HoldSurface
        init(_ parent: HoldSurface) { self.parent = parent }
        @objc func tap() { parent.onTap() }
        @objc func hold(_ g: UILongPressGestureRecognizer) {
            if g.state == .began { parent.onHold() }
        }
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
