import SwiftUI
import UIKit

/// The list cards on Home.
/// - Tap: open the list.
/// - Touch and hold, then drag: move it.
/// - Touch and hold without moving: a pink ring runs around the card. Keep holding until it closes to delete.
struct ReorderableLists: View {
    let lists: [Wishlist]
    let onOpen: (UUID) -> Void
    let onReorder: ([UUID]) -> Void
    let onDelete: (Wishlist) -> Void
    /// VoiceOver's Delete action: asks first, since there's no ring to hold.
    let onAskDelete: (Wishlist) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var order: [UUID]?
    @State private var frames: [UUID: CGRect] = [:]
    @State private var dragID: UUID?
    @State private var dragStartMidY: CGFloat = 0
    @State private var fingerY: CGFloat = 0
    @State private var holdID: UUID?
    @State private var holdProgress: CGFloat = 0
    @State private var holdTask: Task<Void, Never>?
    @State private var suppressTap = false

    static let holdDuration: Double = 1.3
    private let space = "wb.cards"

    private var shown: [Wishlist] {
        guard let order else { return lists }
        let byID = Dictionary(uniqueKeysWithValues: lists.map { ($0.id, $0) })
        return order.compactMap { byID[$0] }
    }

    var body: some View {
        VStack(spacing: 16) {
            ForEach(shown) { list in
                card(list)
            }
        }
        .coordinateSpace(name: space)
        .onPreferenceChange(CardFrames.self) { frames = $0 }
    }

    private func card(_ list: Wishlist) -> some View {
        let dragging = dragID == list.id
        let holding = holdID == list.id
        return ListCard(list: list)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: CardFrames.self, value: [list.id: geo.frame(in: .named(space))])
                }
            )
            // Touches go to UIKit recognizers so a swipe that starts on a card still scrolls the page:
            // the hold only begins once the finger has stayed still for a moment.
            .overlay {
                HoldSurface(
                    onTap: {
                        guard !suppressTap, dragID == nil, holdID == nil else { return }
                        onOpen(list.id)
                    },
                    onHoldBegan: {
                        if holdID == nil && dragID == nil { beginHold(list) }
                    },
                    onHoldMoved: { t in
                        if dragID == nil, hypot(t.width, t.height) > 10 { beginDrag(list) }
                        if dragID == list.id { updateDrag(t.height) }
                    },
                    onHoldEnded: { finish() }
                )
                .accessibilityHidden(true)
            }
            .overlay {
                if holding {
                    RoundedRectangle(cornerRadius: 27, style: .continuous)
                        .trim(from: 0, to: holdProgress)
                        .stroke(Theme.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .padding(-3)
                        .allowsHitTesting(false)
                    Text("Keep holding to delete")
                        .font(.wb(.subheadline, .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Theme.primary, in: Capsule())
                        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .scaleEffect(dragging ? 1.04 : (holding ? 0.98 : 1))
            .shadow(color: .black.opacity(dragging ? 0.18 : 0), radius: 16, y: 8)
            .offset(y: dragging ? fingerY - (frames[list.id]?.midY ?? fingerY) : 0)
            .zIndex(dragging ? 1 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.75), value: holding)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens the list. Touch and hold, then drag to move it. Keep holding to delete it.")
            .accessibilityAction { onOpen(list.id) }
            .accessibilityAction(named: "Move up") { move(list.id, by: -1) }
            .accessibilityAction(named: "Move down") { move(list.id, by: 1) }
            .accessibilityAction(named: list.isOwnedHere ? "Delete" : "Remove") { onAskDelete(list) }
    }

    // MARK: Hold to delete

    private func beginHold(_ list: Wishlist) {
        suppressTap = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        holdID = list.id
        holdProgress = 0
        withAnimation(.linear(duration: Self.holdDuration)) { holdProgress = 1 }
        holdTask?.cancel()
        holdTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.holdDuration))
            guard !Task.isCancelled, holdID == list.id, dragID == nil else { return }
            holdID = nil
            holdProgress = 0
            Haptics.success()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { onDelete(list) }
        }
    }

    private func cancelHold() {
        holdTask?.cancel()
        holdTask = nil
        guard holdID != nil else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            holdProgress = 0
            holdID = nil
        }
    }

    // MARK: Drag to move

    private func beginDrag(_ list: Wishlist) {
        cancelHold()
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        order = lists.map(\.id)
        dragStartMidY = frames[list.id]?.midY ?? 0
        fingerY = dragStartMidY
        dragID = list.id
    }

    private func updateDrag(_ dy: CGFloat) {
        guard let id = dragID, var current = order, let from = current.firstIndex(of: id) else { return }
        fingerY = dragStartMidY + dy
        // Where the card would land: after every other card whose middle is above the finger.
        let target = current.filter { $0 != id }.filter { (frames[$0]?.midY ?? .infinity) < fingerY }.count
        guard target != from else { return }
        current.remove(at: from)
        current.insert(id, at: min(target, current.count))
        UISelectionFeedbackGenerator().selectionChanged()
        withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8)) { order = current }
    }

    private func finish() {
        if dragID != nil, let order {
            onReorder(order)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                dragID = nil
            }
            self.order = nil
        }
        cancelHold()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            suppressTap = false
        }
    }

    private func move(_ id: UUID, by step: Int) {
        var ids = lists.map(\.id)
        guard let i = ids.firstIndex(of: id), ids.indices.contains(i + step) else { return }
        ids.swapAt(i, i + step)
        withAnimation { onReorder(ids) }
    }
}

/// Tap, and touch-and-hold, for one card. UIKit's long press fails as soon as the finger moves before it fires,
/// so the scroll view's pan wins a swipe; once the hold has begun, the scroll view stays still and the finger
/// drags the card.
private struct HoldSurface: UIViewRepresentable {
    var onTap: () -> Void
    var onHoldBegan: () -> Void
    var onHoldMoved: (CGSize) -> Void
    var onHoldEnded: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.hold(_:)))
        hold.minimumPressDuration = 0.35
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
        private var start: CGPoint = .zero

        init(_ parent: HoldSurface) { self.parent = parent }

        @objc func tap() { parent.onTap() }

        @objc func hold(_ g: UILongPressGestureRecognizer) {
            let point = g.location(in: nil)
            switch g.state {
            case .began:
                start = point
                parent.onHoldBegan()
            case .changed:
                parent.onHoldMoved(CGSize(width: point.x - start.x, height: point.y - start.y))
            case .ended, .cancelled, .failed:
                parent.onHoldEnded()
            default:
                break
            }
        }
    }
}

private struct CardFrames: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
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
