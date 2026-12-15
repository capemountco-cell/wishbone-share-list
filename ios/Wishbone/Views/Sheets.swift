import SwiftUI
import UIKit

// MARK: - Create

struct CreateListSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onCreate: (String) -> Void
    @State private var name = ""

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Create A Wishlist")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.text)
                Text("Give your wishlist a name (optional)")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.muted)
                Text("List Name")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .padding(.top, 2)
                BorderedField(placeholder: "My Wishlist", text: $name)
                    .submitLabel(.done)
                    .onSubmit { onCreate(name) }
                Button("Create") { onCreate(name) }
                    .buttonStyle(PrimaryButtonStyle(height: 50))
                    .padding(.top, 4)
            }
            .padding(18)
            .padding(.top, 8)
            CloseButton { dismiss() }
                .padding(4)
        }
        .presentationDetents([.height(320)])
        .presentationCornerRadius(Theme.dialogRadius)
        .presentationBackground(.white)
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
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Enter Your PIN")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.text)
                Text("Enter the 6-digit PIN someone shared with you to open their wishlist.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.muted)

                PinField(pin: $pin, onComplete: submit)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)

                if let error {
                    Text(error)
                        .font(.system(size: 14))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity)
                }

                HStack(spacing: 12) {
                    Button("Back") { dismiss() }
                        .buttonStyle(OutlineButtonStyle(height: 50))
                        .disabled(busy)
                    Button {
                        submit()
                    } label: {
                        if busy { ProgressView().tint(.white) } else { Text("Access Wishlist") }
                    }
                    .buttonStyle(PrimaryButtonStyle(height: 50))
                    .disabled(pin.count != WishLogic.pinLength || busy)
                }
            }
            .padding(18)
            .padding(.top, 8)
            CloseButton { dismiss() }
                .padding(4)
        }
        .presentationDetents([.height(380)])
        .presentationCornerRadius(Theme.dialogRadius)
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
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(current ? Theme.primary : Theme.primary.opacity(0.4), lineWidth: current ? 2 : 1)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.inputFill))
                        .frame(width: 46, height: 54)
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
                    Text("Share Your Wishlist")
                        .font(.system(size: 24, weight: .bold))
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
                .font(.system(size: 16))
                .foregroundStyle(Theme.text)
            VStack(alignment: .leading, spacing: 12) {
                benefit("number.square", "Get a 6-digit PIN and QR code for family and friends")
                benefit("checkmark.seal", "They can claim gifts, so nobody buys the same thing twice")
                benefit("arrow.triangle.2.circlepath", "Changes sync live to everyone with the PIN")
            }
            Button {
                startSharing()
            } label: {
                if busy { ProgressView().tint(.white) } else { Label("Turn On Sharing", systemImage: "person.2.fill") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy)
            .padding(.top, 4)
            Text("You can stop sharing any time. That deletes the online copy.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
        }
    }

    private func benefit(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(Theme.primary)
                .frame(width: 26)
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.text)
        }
    }

    private func shared(_ list: Wishlist, _ share: ShareInfo) -> some View {
        let link = WishLogic.shareURL(pin: share.pin).absoluteString
        return VStack(alignment: .leading, spacing: 16) {
            Text(share.isOwner ? "Anyone with this PIN or QR code can view your wishlist" : "This list was shared with you")
                .font(.system(size: 15))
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
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.text)
                HStack(spacing: 8) {
                    Text(share.pin)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .tracking(4)
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).stroke(Theme.primary.opacity(0.4), lineWidth: 2))
                        .textSelection(.enabled)
                    copyButton(label: "Copy PIN", value: share.pin, what: "PIN")
                }
            }

            ShareLink(item: WishLogic.shareMessage(listName: list.name, pin: share.pin)) {
                Label("Send Invite", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(PrimaryButtonStyle(height: 52))
            .padding(.top, 4)

            if share.isOwner {
                Button(role: .destructive) {
                    confirmStop = true
                } label: {
                    if busy { ProgressView() } else { Text("Stop Sharing") }
                }
                .font(.system(size: 16, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .disabled(busy)
            }
        }
    }

    private func readOnlyField(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15))
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).stroke(Theme.primary.opacity(0.4), lineWidth: 2))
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
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Theme.primary)
            .padding(.horizontal, label == nil ? 0 : 14)
            .frame(minWidth: 48, minHeight: 48)
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).stroke(Theme.primary.opacity(0.4), lineWidth: 1))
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
