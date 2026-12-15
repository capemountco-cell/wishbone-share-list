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

/// The app's colours (the extension can't link the app's theme file, which needs the store).
private enum Palette {
    static func hex(_ v: UInt32) -> Color {
        Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
    static let background = hex(0xFAF7F2)
    static let text = hex(0x2B2233)
    static let muted = hex(0x6E6474)
    static let primary = hex(0xE2335F)
    static let primaryEdge = hex(0xA8193F)
    static let success = hex(0x128A5E)
    static let border = hex(0xECE6DF)
    static let edge = hex(0xE2DAD1)
    static let mintTint = hex(0xDDF3EA)
    static let mintInk = hex(0x157553)
    static let skyTint = hex(0xE3F0FD)
    static let skyInk = hex(0x1F6FB8)
}

private extension Font {
    static func wb(_ style: Font.TextStyle, _ weight: Font.Weight = .bold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

struct ShareView: View {
    @Bindable var model: ShareModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(headerTitle)
                    .font(.wb(.title2, .black))
                    .foregroundStyle(Palette.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if model.phase == .choosing || model.phase == .loading {
                    Button { model.close() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(Palette.text)
                            .frame(width: 36, height: 36)
                            .background(Palette.border, in: Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Cancel")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 8)

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Palette.background.ignoresSafeArea())
        .tint(Palette.primary)
        .preferredColorScheme(.light)
    }

    private var headerTitle: String {
        switch model.phase {
        case .choosing, .loading, .noLinks: return "Save to Wishbone"
        case .done, .copied: return ""
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
        case .noLinks:
            message(icon: "link", tint: Palette.skyTint, ink: Palette.skyInk, title: "No link here",
                    detail: "Share a product page from Safari or a shopping app to save it.")
        case .choosing:
            chooser
        case .done(let title):
            VStack(spacing: 16) {
                Spacer(minLength: 0)
                message(icon: "checkmark", tint: Palette.mintTint, ink: Palette.mintInk, title: title,
                        detail: "Wishbone fills in the name, price and photo when you open it.")
                VStack(spacing: 12) {
                    Button("Open Wishbone") { model.openWishbone() }
                        .buttonStyle(ChunkyButton())
                    Button("Done") { model.close() }
                        .buttonStyle(ChunkyButton(white: true))
                }
                .padding(.horizontal, 20)
                Spacer(minLength: 0)
            }
        case .copied:
            VStack(spacing: 16) {
                message(icon: "doc.on.clipboard", tint: Palette.skyTint, ink: Palette.skyInk, title: "Link copied",
                        detail: "Open Wishbone and tap Paste to add it.")
                Button("Done") { model.close() }
                    .buttonStyle(ChunkyButton())
                    .padding(.horizontal, 20)
            }
        }
    }

    private var chooser: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(model.rows.prefix(3)) { row in
                        HStack(spacing: 12) {
                            Image(systemName: "link")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(Palette.skyInk)
                                .frame(width: 40, height: 40)
                                .background(Palette.skyTint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(WishLogic.titleFromURL(row.url) ?? row.detail)
                                    .font(.wb(.subheadline, .heavy))
                                    .foregroundStyle(Palette.text)
                                    .lineLimit(2)
                                Text(row.host)
                                    .font(.wb(.footnote, .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                        }
                    }
                    if model.urls.count > 3 {
                        Text("+ \(model.urls.count - 3) more")
                            .font(.wb(.footnote, .heavy))
                            .foregroundStyle(Palette.muted)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(CardStyle())

                if !model.lists.isEmpty {
                    Text("Add it to")
                        .font(.wb(.subheadline, .heavy))
                        .foregroundStyle(Palette.muted)
                        .padding(.top, 6)
                    FlowChips(model: model)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(addTitle) { model.add() }
                .buttonStyle(ChunkyButton())
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Palette.background.ignoresSafeArea(edges: .bottom))
        }
    }

    private var addTitle: String {
        if let id = model.selected, let list = model.lists.first(where: { $0.id == id }) {
            return "Add to \(list.name)"
        }
        return model.urls.count == 1 ? "Save it" : "Save \(model.urls.count) gifts"
    }

    private func message(icon: String, tint: Color, ink: Color, title: String, detail: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(ink)
                .frame(width: 80, height: 80)
                .background(tint, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .font(.wb(.title3, .black))
                .foregroundStyle(Palette.text)
                .multilineTextAlignment(.center)
            Text(detail)
                .font(.wb(.subheadline, .semibold))
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
        }
        .padding(24)
    }
}

/// List choices as wrapping pills, plus "Choose in Wishbone".
private struct FlowChips: View {
    @Bindable var model: ShareModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(model.lists) { list in
                chip(list.name, detail: list.itemCount == 1 ? "1 gift" : "\(list.itemCount) gifts",
                     isOn: model.selected == list.id) { model.selected = list.id }
            }
            chip("Choose in Wishbone", detail: "Pick a list or make a new one", isOn: model.selected == nil) {
                model.selected = nil
            }
        }
    }

    private func chip(_ name: String, detail: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(.white)
                    .opacity(isOn ? 1 : 0)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(isOn ? Palette.primary : Color.white))
                    .overlay(Circle().strokeBorder(isOn ? Palette.primaryEdge : Palette.edge, lineWidth: 2))
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                        .font(.wb(.headline, .heavy))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                    Text(detail)
                        .font(.wb(.footnote, .semibold))
                        .foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(CardStyle(highlight: isOn))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct CardStyle: ViewModifier {
    var highlight = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content
            .background(shape.fill(Color.white))
            .overlay(shape.strokeBorder(highlight ? Palette.primary : Palette.border, lineWidth: 2))
            .background(shape.fill(highlight ? Palette.primaryEdge : Palette.edge).offset(y: 3))
            .padding(.bottom, 3)
    }
}

/// The app's chunky button: a coloured face on a darker edge that sinks when pressed.
private struct ChunkyButton: ButtonStyle {
    var white = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let pressed = configuration.isPressed
        return configuration.label
            .font(.wb(.headline, .heavy))
            .foregroundStyle(white ? Palette.text : .white)
            .lineLimit(1)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(shape.fill(white ? Color.white : Palette.primary))
            .overlay { if white { shape.strokeBorder(Palette.border, lineWidth: 2) } }
            .offset(y: pressed ? 4 : 0)
            .background(shape.fill(white ? Palette.edge : Palette.primaryEdge).offset(y: 5))
            .padding(.bottom, 5)
            .contentShape(Rectangle())
            .animation(.spring(response: 0.18, dampingFraction: 0.6), value: pressed)
    }
}
