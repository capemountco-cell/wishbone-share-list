import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// "Wishbone" in the share sheet: Safari or any shopping app → pick a list → done.
/// Links are handed to the app through the shared inbox; when that isn't available the
/// app is opened with a `wishbone://import` link instead.
@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private let model = ShareModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        model.close = { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
        model.openApp = { [weak self] url in
            self?.open(url) ?? false
        }

        let host = UIHostingController(rootView: ShareView(model: model))
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        host.didMove(toParent: self)

        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        Task { await model.load(items) }
    }

    /// Opens the Wishbone app. Extensions can't call UIApplication.shared or open(_:), but the
    /// application object is reachable through the responder chain and answers the same message.
    private func open(_ url: URL) -> Bool {
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        typealias OpenURL = @convention(c) (NSObject, Selector, NSURL, NSDictionary, (@convention(block) (Bool) -> Void)?) -> Void
        var responder: UIResponder? = self
        while let current = responder {
            if current is UIApplication, current.responds(to: selector) {
                let open = unsafeBitCast(current.method(for: selector), to: OpenURL.self)
                open(current, selector, url as NSURL, NSDictionary(), nil)
                return true
            }
            responder = current.next
        }
        return false
    }
}

@MainActor
@Observable
final class ShareModel {
    enum Phase: Equatable {
        case loading
        case noLinks
        case choosing
        case done(String)
        case copied
    }

    var phase: Phase = .loading
    var urls: [String] = []
    var lists: [ListSummary] = []
    var selected: UUID?

    @ObservationIgnored var close: () -> Void = {}
    @ObservationIgnored var openApp: (URL) -> Bool = { _ in false }
    @ObservationIgnored let inbox = ShareInbox.shared()

    var rows: [ImportRow] {
        urls.map { ImportRow(url: $0, selected: true, duplicate: false) }
    }

    func load(_ items: [NSExtensionItem]) async {
        var texts: [String] = []
        for item in items {
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL,
                   !url.isFileURL {
                    texts.append(url.absoluteString)
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                          let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                    texts.append(text)
                }
            }
            if let text = item.attributedContentText?.string { texts.append(text) }
        }
        urls = WishLogic.extractURLs(from: texts.joined(separator: "\n"))
        lists = inbox?.readLists() ?? []
        if let last = inbox?.lastListID, lists.contains(where: { $0.id == last }) {
            selected = last
        } else {
            selected = lists.first?.id
        }
        phase = urls.isEmpty ? .noLinks : .choosing
    }

    func add() {
        guard !urls.isEmpty else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if let inbox {
            inbox.append(PendingImport(urls: urls, listID: selected))
            if let selected { inbox.lastListID = selected }
            let name = lists.first { $0.id == selected }?.name
            phase = .done(name.map { "Added to \($0)" } ?? "Sent to Wishbone")
            return
        }
        // No shared container: hand the links over by opening the app.
        if let link = WishLogic.importLink(urls: urls, listID: nil), openApp(link) {
            close()
        } else {
            UIPasteboard.general.string = urls.joined(separator: "\n")
            phase = .copied
        }
    }

    func openWishbone() {
        if let link = WishLogic.importLink(urls: [], listID: nil) { _ = openApp(link) }
        close()
    }
}

private enum Palette {
    static let background = Color(red: 0xF1 / 255, green: 0xF1 / 255, blue: 0xF1 / 255)
    static let text = Color(red: 0x0F / 255, green: 0x0F / 255, blue: 0x0F / 255)
    static let primary = Color(red: 0x47 / 255, green: 0x03 / 255, blue: 0x14 / 255)
    static let muted = Color(red: 0x8A / 255, green: 0x8A / 255, blue: 0x8A / 255)
    static let success = Color(red: 0x2E / 255, green: 0x7D / 255, blue: 0x4F / 255)
    static let border = Color(red: 0xE0 / 255, green: 0xE0 / 255, blue: 0xE0 / 255)
}

struct ShareView: View {
    @Bindable var model: ShareModel

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.background.ignoresSafeArea())
                .navigationTitle("Wishbone")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        if model.phase == .choosing || model.phase == .loading {
                            Button("Cancel") { model.close() }
                                .tint(Palette.text)
                        }
                    }
                }
        }
        .tint(Palette.primary)
        .preferredColorScheme(.light)
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
        case .noLinks:
            message(icon: "link.badge.plus", title: "No link found",
                    detail: "Share a product page from Safari or a shopping app to add it to a wishlist.")
        case .choosing:
            chooser
        case .done(let title):
            VStack(spacing: 16) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(Palette.success)
                Text(title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Palette.text)
                    .multilineTextAlignment(.center)
                Text("Wishbone fills in the name, price and photo when you open it.")
                    .font(.system(size: 15))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                VStack(spacing: 10) {
                    Button("Open Wishbone") { model.openWishbone() }
                        .buttonStyle(FilledButton())
                    Button("Done") { model.close() }
                        .buttonStyle(PlainLargeButton())
                }
                .padding(.top, 8)
            }
            .padding(24)
        case .copied:
            VStack(spacing: 16) {
                message(icon: "doc.on.clipboard", title: "Link copied",
                        detail: "Open Wishbone and tap Paste to add it.")
                Button("Done") { model.close() }
                    .buttonStyle(FilledButton())
                    .padding(.horizontal, 24)
            }
        }
    }

    private var chooser: some View {
        List {
            Section {
                ForEach(model.rows.prefix(3)) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.host)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Text(row.detail)
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .frame(minHeight: 44)
                }
                if model.urls.count > 3 {
                    Text("+ \(model.urls.count - 3) more")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.muted)
                }
            } header: {
                Text(model.urls.count == 1 ? "Link" : "\(model.urls.count) links")
            }

            if !model.lists.isEmpty {
                Section {
                    ForEach(model.lists) { list in
                        listRow(name: list.name,
                                detail: list.itemCount == 1 ? "1 item" : "\(list.itemCount) items",
                                shared: list.isShared,
                                isOn: model.selected == list.id) {
                            model.selected = list.id
                        }
                    }
                    listRow(name: "Choose in Wishbone", detail: "Pick a list or make a new one", shared: false,
                            isOn: model.selected == nil) {
                        model.selected = nil
                    }
                } header: {
                    Text("Add to")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(model.urls.count == 1 ? "Add to Wishlist" : "Add \(model.urls.count) Items") { model.add() }
                .buttonStyle(FilledButton())
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Palette.background.opacity(0.97).ignoresSafeArea(edges: .bottom))
        }
    }

    private func listRow(name: String, detail: String, shared: Bool, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isOn ? Palette.primary : Palette.border)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Palette.text)
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                if shared {
                    Image(systemName: "person.2.fill").foregroundStyle(Palette.muted)
                }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func message(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundStyle(Palette.primary)
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Palette.text)
            Text(detail)
                .font(.system(size: 15))
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
        }
        .padding(24)
    }
}

private struct FilledButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Palette.primary.opacity(configuration.isPressed ? 0.85 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
    }
}

private struct PlainLargeButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, minHeight: 50)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}
