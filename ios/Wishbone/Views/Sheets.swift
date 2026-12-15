import SwiftUI
import UIKit

// MARK: - Create

struct CreateListSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onCreate: (String, Occasion) -> Void
    @State private var occasion: Occasion = .birthday
    @State private var name = Occasion.birthday.suggestedName
    @State private var nameEdited = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("New wishlist")
                        .font(.wb(.title, .black))
                        .foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    CloseButton { dismiss() }
                }

                Text("What's it for?")
                    .font(.wb(.headline, .heavy))
                    .foregroundStyle(Theme.text)
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Occasion.choices) { option in
                        occasionTile(option)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Name")
                        .font(.wb(.headline, .heavy))
                        .foregroundStyle(Theme.text)
                    BorderedField(placeholder: "My wishlist", text: Binding(
                        get: { name },
                        set: { name = $0; nameEdited = true }
                    ))
                    .submitLabel(.done)
                    .onSubmit { onCreate(name, occasion) }
                }

                Button("Create wishlist") { onCreate(name, occasion) }
                    .buttonStyle(.chunky)
                    .padding(.top, 6)
                Text("Saved on this iPhone. You can share it later.")
                    .font(.wb(.subheadline, .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 24)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Theme.dialogRadius)
        .scrollBounceBehavior(.basedOnSize)
        .presentationBackground(.white)
    }

    private func occasionTile(_ option: Occasion) -> some View {
        let on = option == occasion
        return Button {
            occasion = option
            if !nameEdited { name = option.suggestedName }
            Haptics.tap()
        } label: {
            VStack(spacing: 8) {
                IconBadge(systemImage: option.symbol, tint: option.tint, ink: option.ink, size: 48)
                Text(option.label)
                    .font(.wb(.subheadline, .heavy))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 100)
            .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(on ? option.ink : Theme.border, lineWidth: on ? 3 : 2)
            )
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(on ? option.ink : Theme.edge).offset(y: 3))
            .padding(.bottom, 3)
            .scaleEffect(on ? 1.03 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: on)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.label)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

// MARK: - PIN

struct PinEntrySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WishlistStore.self) private var store
    let onOpened: (UUID) -> Void

    @State private var pin = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    Text("Open a friend's list")
                        .font(.wb(.title2, .black))
                        .foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    CloseButton { dismiss() }
                }
                Text("Type the 6-digit PIN they sent you.")
                    .font(.wb(.body, .semibold))
                    .foregroundStyle(Theme.muted)

                PinField(pin: $pin, onComplete: submit)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)

                if let error {
                    Text(error)
                        .font(.wb(.subheadline, .bold))
                        .foregroundStyle(Theme.danger)
                        .frame(maxWidth: .infinity)
                }

                HStack(spacing: 12) {
                    Button("Cancel") { dismiss() }
                        .buttonStyle(OutlineButtonStyle(height: 50))
                        .disabled(busy)
                    Button {
                        submit()
                    } label: {
                        if busy { ProgressView().tint(.white) } else { Text("Open list") }
                    }
                    .buttonStyle(PrimaryButtonStyle(height: 50))
                    .disabled(pin.count != WishLogic.pinLength || busy)
                }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Theme.dialogRadius)
        .scrollBounceBehavior(.basedOnSize)
        .presentationBackground(.white)
    }

    private func submit() {
        guard WishLogic.isValidPin(pin), !busy else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                let id = try await store.openShared(pin: pin)
                Haptics.success()
                dismiss()
                onOpened(id)
            } catch {
                Haptics.error()
                self.error = (error as? APIError)?.message ?? APIError.unknown.message
                pin = ""
            }
        }
    }
}

/// Six masked boxes over a hidden number-pad field.
struct PinField: View {
    @Binding var pin: String
    let onComplete: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            TextField("", text: $pin)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($focused)
                .foregroundStyle(.clear)
                .tint(.clear)
                .frame(width: 1, height: 1)
                .opacity(0.02)
                .accessibilityLabel("PIN")
            HStack(spacing: 8) {
                ForEach(0..<WishLogic.pinLength, id: \.self) { i in
                    let filled = i < pin.count
                    let current = i == pin.count && focused
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(current ? Theme.primary : Theme.inputBorder, lineWidth: current ? 3 : 2)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(filled ? Theme.pinkTint : Theme.inputFill))
                        .frame(width: 46, height: 56)
                        .scaleEffect(current ? 1.06 : 1)
                        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: pin.count)
                        .overlay(
                            Circle()
                                .fill(Theme.text)
                                .frame(width: 12, height: 12)
                                .opacity(filled ? 1 : 0)
                        )
                }
            }
            .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onAppear { focused = true }
        .onChange(of: pin) { _, value in
            let digits = String(value.filter { $0.isASCII && $0.isNumber }.prefix(WishLogic.pinLength))
            if digits != value { pin = digits }
            if digits.count == WishLogic.pinLength { onComplete() }
        }
    }
}

// MARK: - Share

struct ShareListSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WishlistStore.self) private var store
    let listID: UUID

    @State private var busy = false
    @State private var confirmStop = false
    @State private var copied: String?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Share your wishlist")
                        .font(.wb(.title2, .black))
                        .foregroundStyle(Theme.text)
                        .padding(.trailing, 40)
                    if let list = store.list(listID) {
                        if let share = list.share {
                            shared(list, share)
                        } else {
                            notShared(list)
                        }
                    }
                }
                .padding(20)
                .padding(.top, 12)
            }
            CloseButton { dismiss() }
                .padding(6)
        }
        .presentationDetents([.large])
        .presentationCornerRadius(Theme.dialogRadius)
        .scrollBounceBehavior(.basedOnSize)
        .presentationBackground(.white)
        .confirmationDialog("Stop sharing this list?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Stop Sharing", role: .destructive) { stopSharing() }
        } message: {
            Text("The PIN stops working and the online copy is deleted. Your list stays on this iPhone.")
        }
    }

    private func notShared(_ list: Wishlist) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("\"\(list.name)\" is saved only on this iPhone. Sharing is optional.")
                .font(.wb(.body, .semibold))
                .foregroundStyle(Theme.text)
            VStack(alignment: .leading, spacing: 12) {
                benefit("number.square", "Get a 6-digit PIN and QR code for family and friends")
                benefit("checkmark.seal", "They can claim gifts, so nobody buys the same thing twice")
                benefit("arrow.triangle.2.circlepath", "Changes sync live to everyone with the PIN")
            }
            Button {
                startSharing()
            } label: {
                if busy { ProgressView().tint(.white) } else { Label("Turn on sharing", systemImage: "person.2.fill") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy)
            .padding(.top, 4)
            Text("You can stop sharing any time. That deletes the online copy.")
                .font(.wb(.footnote, .semibold))
                .foregroundStyle(Theme.muted)
        }
    }

    private func benefit(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(Theme.primaryInk)
                .frame(width: 26)
            Text(text)
                .font(.wb(.subheadline, .semibold))
                .foregroundStyle(Theme.text)
        }
    }

    private func shared(_ list: Wishlist, _ share: ShareInfo) -> some View {
        let link = WishLogic.shareURL(pin: share.pin).absoluteString
        return VStack(alignment: .leading, spacing: 16) {
            Text(share.isOwner ? "Anyone with this PIN or QR code can view your wishlist" : "This list was shared with you")
                .font(.wb(.subheadline, .semibold))
                .foregroundStyle(Theme.muted)

            if let qr = QRCode.image(for: link) {
                Image(uiImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 200, height: 200)
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityLabel("QR code for this wishlist")
            }

            HStack(spacing: 8) {
                readOnlyField(link)
                copyButton(label: nil, value: link, what: "Link")
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("PIN")
                    .font(.wb(.subheadline, .heavy))
                    .foregroundStyle(Theme.text)
                HStack(spacing: 8) {
                    Text(share.pin)
                        .font(.wb(.title2, .black))
                        .tracking(4)
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).strokeBorder(Theme.inputBorder, lineWidth: 2))
                        .textSelection(.enabled)
                    copyButton(label: "Copy PIN", value: share.pin, what: "PIN")
                }
            }

            ShareLink(item: WishLogic.shareMessage(listName: list.name, pin: share.pin)) {
                Label("Send invite", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(ChunkyButtonStyle(fill: Theme.blue, edge: Theme.blueEdge))
            .padding(.top, 4)

            if share.isOwner {
                Button(role: .destructive) {
                    confirmStop = true
                } label: {
                    if busy { ProgressView() } else { Text("Stop Sharing") }
                }
                .font(.wb(.body, .heavy))
                .frame(maxWidth: .infinity, minHeight: 48)
                .disabled(busy)
            }
        }
    }

    private func readOnlyField(_ text: String) -> some View {
        Text(text)
            .font(.wb(.subheadline, .semibold))
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).strokeBorder(Theme.inputBorder, lineWidth: 2))
            .textSelection(.enabled)
    }

    private func copyButton(label: String?, value: String, what: String) -> some View {
        Button {
            UIPasteboard.general.string = value
            Haptics.success()
            copied = what
            store.show("\(what) copied", .success)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: copied == what ? "checkmark" : "doc.on.doc")
                if let label { Text(label) }
            }
            .font(.wb(.subheadline, .heavy))
            .foregroundStyle(Theme.primaryInk)
            .padding(.horizontal, label == nil ? 0 : 14)
            .frame(minWidth: 48, minHeight: 48)
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).strokeBorder(Theme.inputBorder, lineWidth: 2))
        }
        .accessibilityLabel("Copy \(what)")
    }

    private func startSharing() {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.startSharing(listID)
                Haptics.success()
            } catch {
                Haptics.error()
                store.show(error)
            }
        }
    }

    private func stopSharing() {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.stopSharing(listID)
                store.show("Sharing stopped. The list is only on this iPhone now.", .success)
            } catch {
                store.show(error)
            }
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WishlistStore.self) private var store
    let onOpenList: (UUID) -> Void
    @State private var showPin = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section {
                    Button {
                        showPin = true
                    } label: {
                        Label("Open a Shared List", systemImage: "number.square")
                            .frame(minHeight: 32)
                    }
                } header: {
                    Text("Shared lists")
                } footer: {
                    Text("Someone shared a Wishbone list with you? Enter their 6-digit PIN. To share one of your lists, open it and tap Share.")
                }

                Section {
                    TextField("Your name", text: $store.claimName)
                        .textContentType(.givenName)
                } header: {
                    Text("Gift claims")
                } footer: {
                    Text("Shown on gifts you claim on shared lists, so others know it's taken. Optional.")
                }

                Section {
                    Toggle("Add my finds to Latest Gift Ideas", isOn: $store.shareToFeed)
                        .tint(Theme.primary)
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("Wishbone has no accounts. Your wishlists are saved only on this iPhone unless you turn on sharing for a list. When this switch is on, products you add (never your list, name or PIN) appear in the public Latest Gift Ideas feed.")
                }

                Section {
                    LabeledContent("Wishlists on this iPhone", value: "\(store.lists.count)")
                    LabeledContent("Shared lists", value: "\(store.lists.filter(\.isShared).count)")
                    LabeledContent("Version", value: Bundle.main.appVersion)
                } header: {
                    Text("About")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showPin) {
                PinEntrySheet { id in
                    showPin = false
                    onOpenList(id)
                }
            }
        }
        .tint(Theme.primary)
    }
}

extension Bundle {
    var appVersion: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}
