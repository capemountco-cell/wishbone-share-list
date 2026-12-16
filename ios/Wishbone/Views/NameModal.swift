import SwiftUI

/// A Wishbone-styled pop-up asking for a name, in place of the grey system alert.
/// The card pops in over the dimmed screen with the keyboard up; Return or Save confirms.
struct NameModal: View {
    let title: String
    let systemImage: String
    let placeholder: String
    let confirmTitle: String
    let initial: String
    var fieldLabel = "List name"
    /// A few lines of free text (a note) instead of one name.
    var multiline = false
    /// Saving nothing is allowed (it clears a note).
    var allowEmpty = false
    var footnote: String? = nil
    var badgeTint = Theme.pinkTint
    var badgeInk = Theme.primaryInk
    let onSave: (String) -> Void
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var text = ""
    @State private var shown = false
    @FocusState private var focused: Bool

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ZStack {
            Theme.text.opacity(shown ? 0.38 : 0)
                .ignoresSafeArea()
                .onTapGesture { close() }
                .accessibilityHidden(true)

            if shown {
                card
                    .padding(.horizontal, 20)
                    .frame(maxWidth: 440)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            text = initial
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.78)) {
                shown = true
            }
            focused = true
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(badgeInk)
                    .frame(width: 44, height: 44)
                    .background(badgeTint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.wb(.title2, .black))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(fieldLabel)
                    .font(.wb(.footnote, .heavy))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
                HStack(alignment: multiline ? .top : .center, spacing: 4) {
                    Group {
                        if multiline {
                            TextField(placeholder, text: $text, axis: .vertical)
                                .lineLimit(3...8)
                                .padding(.vertical, 12)
                        } else {
                            TextField(placeholder, text: $text)
                                .submitLabel(.done)
                                .onSubmit(save)
                        }
                    }
                    .font(.wb(multiline ? .body : .title3, .heavy))
                    .foregroundStyle(Theme.text)
                    .tint(Theme.primary)
                    .focused($focused)
                    .accessibilityLabel(fieldLabel)
                    if !text.isEmpty {
                        Button {
                            text = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(Color(hex: 0xC9C1CC))
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Clear name")
                    }
                }
                .padding(.leading, 14)
                .padding(.trailing, 2)
                .frame(minHeight: 54)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(focused ? Theme.primary : Theme.border, lineWidth: focused ? 2.5 : 2)
                }
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
                if let footnote {
                    Text(footnote)
                        .font(.wb(.footnote, .bold))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                }
            }

            HStack(spacing: 10) {
                Button("Cancel", action: close)
                    .buttonStyle(ChunkyButtonStyle(fill: .white, edge: Theme.border, foreground: Theme.text, stroke: Theme.border,
                                                   height: 52, radius: 16, font: .wb(.headline, .black)))
                Button(confirmTitle, action: save)
                    .buttonStyle(ChunkyButtonStyle(height: 52, radius: 16, font: .wb(.headline, .black)))
                    .disabled(trimmed.isEmpty && !allowEmpty)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 20)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Theme.border, lineWidth: 2)
        }
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Theme.border)
                .offset(y: 5)
        )
        .shadow(color: Theme.text.opacity(0.22), radius: 24, y: 14)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private func save() {
        guard !trimmed.isEmpty || allowEmpty else { return }
        Haptics.success()
        let name = trimmed
        dismiss { onSave(name) }
    }

    private func close() {
        dismiss {}
    }

    private func dismiss(then action: @escaping () -> Void) {
        focused = false
        withAnimation(.easeOut(duration: 0.18)) { shown = false }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            action()
            onClose()
        }
    }
}

extension View {
    /// Shows a `NameModal` over everything, including the navigation bar, without the full-screen slide.
    func nameModal(
        isPresented: Binding<Bool>,
        title: String,
        systemImage: String,
        placeholder: String,
        confirmTitle: String = "Save",
        initial: @escaping () -> String = { "" },
        style: NameModalStyle = NameModalStyle(),
        onSave: @escaping (String) -> Void
    ) -> some View {
        modifier(NameModalPresenter(isPresented: isPresented, title: title, systemImage: systemImage,
                                    placeholder: placeholder, confirmTitle: confirmTitle, initial: initial,
                                    style: style, onSave: onSave))
    }
}

/// The parts of a `NameModal` that change between a name and a note.
struct NameModalStyle {
    var fieldLabel = "List name"
    var multiline = false
    var allowEmpty = false
    var footnote: String? = nil
    var badgeTint = Theme.pinkTint
    var badgeInk = Theme.primaryInk
}

private struct NameModalPresenter: ViewModifier {
    @Binding var isPresented: Bool
    let title: String
    let systemImage: String
    let placeholder: String
    let confirmTitle: String
    let initial: () -> String
    let style: NameModalStyle
    let onSave: (String) -> Void

    @State private var cover = false

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) { _, value in
                guard value != cover else { return }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { cover = value }
            }
            .onChange(of: cover) { _, value in
                if !value { isPresented = false }
            }
            .fullScreenCover(isPresented: $cover) {
                NameModal(title: title, systemImage: systemImage, placeholder: placeholder, confirmTitle: confirmTitle,
                          initial: initial(), fieldLabel: style.fieldLabel, multiline: style.multiline,
                          allowEmpty: style.allowEmpty, footnote: style.footnote, badgeTint: style.badgeTint,
                          badgeInk: style.badgeInk, onSave: onSave) {
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { cover = false }
                }
                .presentationBackground(.clear)
            }
    }
}
