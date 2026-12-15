import SwiftUI
import UIKit
import SafariServices
import CoreImage.CIFilterBuiltins

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

/// The web app's "Cream-Luxe" design tokens.
enum Theme {
    static let background = Color(hex: 0xF1F1F1)
    static let text = Color(hex: 0x0F0F0F)
    static let primary = Color(hex: 0x470314)
    static let accent = Color(hex: 0x7E2035)
    static let muted = Color(hex: 0x8A8A8A)
    static let outline = Color(hex: 0x666666)
    static let border = Color(hex: 0xE0E0E0)
    static let inputBorder = Color(hex: 0xD7D7D7)
    static let pressed = Color(hex: 0xD8D8D8)
    static let inputFill = Color(hex: 0xFAFAFA)
    static let card = Color.white
    static let success = Color(hex: 0x2E7D4F)

    static let cardRadius: CGFloat = 14
    static let controlRadius: CGFloat = 12
    static let dialogRadius: CGFloat = 24
    static let maxContentWidth: CGFloat = 680
}

struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 56
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Theme.primary.opacity(configuration.isPressed ? 0.85 : 1))
            .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Rectangle())
    }
}

struct OutlineButtonStyle: ButtonStyle {
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.outline)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(configuration.isPressed ? Color.white : Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                    .stroke(Theme.outline, lineWidth: 2)
            )
            .contentShape(Rectangle())
    }
}

/// Cards turn #D8D8D8 while pressed, like the web app.
struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Theme.pressed : Color.clear)
    }
}

struct CloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.text.opacity(0.7))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Close dialog")
    }
}

/// Text field inside the web app's bordered input container (single border, accent on focus).
struct BorderedField: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(keyboard)
            .focused($focused)
            .font(.system(size: 17))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(Color.white)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                    .stroke(focused ? Theme.primary : Theme.inputBorder, lineWidth: 1)
            )
            .shadow(color: focused ? Theme.primary.opacity(0.12) : .clear, radius: 4)
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
    }
}

enum Haptics {
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
}

struct IdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// Opens product pages inside the app.
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.preferredControlTintColor = UIColor(Theme.primary)
        vc.dismissButtonStyle = .close
        return vc
    }

    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

extension View {
    /// Presents product links in an in-app browser.
    func productBrowser(_ item: Binding<IdentifiableURL?>) -> some View {
        fullScreenCover(item: item) { link in
            SafariView(url: link.url).ignoresSafeArea()
        }
    }
}

func browsable(_ url: URL?) -> IdentifiableURL? {
    guard let url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
    return IdentifiableURL(url: url)
}

enum QRCode {
    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "H"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)) else { return nil }
        // #0F0F0F modules on white.
        let colored = output.applyingFilter("CIFalseColor", parameters: [
            "inputColor0": CIColor(red: 15 / 255, green: 15 / 255, blue: 15 / 255),
            "inputColor1": CIColor(red: 1, green: 1, blue: 1),
        ])
        guard let cg = CIContext().createCGImage(colored, from: colored.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct ProductImage: View {
    let urlString: String?

    var body: some View {
        Rectangle()
            .fill(Theme.inputFill)
            .overlay {
                if let s = urlString, let url = URL(string: s) {
                    AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        case .failure:
                            placeholder
                        default:
                            ProgressView().tint(Theme.muted)
                        }
                    }
                } else {
                    placeholder
                }
            }
            .clipped()
    }

    private var placeholder: some View {
        VStack(spacing: 6) {
            Image(systemName: "gift")
                .font(.system(size: 26, weight: .regular))
            Text("No image")
                .font(.system(size: 13))
        }
        .foregroundStyle(Theme.muted)
    }
}

struct ToastOverlay: View {
    @Environment(WishlistStore.self) private var store

    var body: some View {
        VStack {
            if let toast = store.toast {
                HStack(spacing: 10) {
                    Image(systemName: icon(toast.kind))
                        .foregroundStyle(color(toast.kind))
                    Text(toast.text)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.text)
                        .multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.white, in: Capsule())
                .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                .padding(.horizontal, 20)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture { store.toast = nil }
                .accessibilityAddTraits(.isStaticText)
                .task(id: toast.id) {
                    try? await Task.sleep(for: .seconds(2.2))
                    if store.toast?.id == toast.id { store.toast = nil }
                }
            }
            Spacer()
        }
        .padding(.top, 6)
        .animation(.spring(duration: 0.3), value: store.toast)
    }

    private func icon(_ kind: ToastMessage.Kind) -> String {
        switch kind {
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .error: return "exclamationmark.circle.fill"
        }
    }

    private func color(_ kind: ToastMessage.Kind) -> Color {
        switch kind {
        case .success: return Theme.success
        case .info: return Theme.primary
        case .error: return .red
        }
    }
}
