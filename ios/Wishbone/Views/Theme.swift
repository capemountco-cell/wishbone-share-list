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

/// Wishbone's friendly look: warm paper background, chunky rounded controls, rounded type.
enum Theme {
    // Surfaces
    static let background = Color(hex: 0xFAF7F2)
    static let card = Color.white
    static let sunken = Color(hex: 0xF1ECE6)
    static let border = Color(hex: 0xECE6DF)
    static let edge = Color(hex: 0xE2DAD1)
    static let inputBorder = Color(hex: 0xE2DAD1)
    static let inputFill = Color(hex: 0xFAF7F2)
    static let pressed = Color(hex: 0xF1ECE6)
    static let scrim = Color(hex: 0x4A4048)

    // Text
    static let text = Color(hex: 0x2B2233)
    static let muted = Color(hex: 0x6E6474)
    static let outline = Color(hex: 0x4F4555)

    // Brand
    static let primary = Color(hex: 0xE2335F)
    static let primaryEdge = Color(hex: 0xA8193F)
    static let primaryInk = Color(hex: 0xC2264F)
    static let accent = Color(hex: 0xE2335F)
    static let blue = Color(hex: 0x2374C8)
    static let blueEdge = Color(hex: 0x164F8A)
    static let success = Color(hex: 0x128A5E)
    static let successEdge = Color(hex: 0x0D6646)
    static let danger = Color(hex: 0xB3203F)

    // Soft tints with a readable ink for each
    static let pinkTint = Color(hex: 0xFDE4EA), pinkInk = Color(hex: 0xC2264F)
    static let mintTint = Color(hex: 0xDDF3EA), mintInk = Color(hex: 0x157553)
    static let skyTint = Color(hex: 0xE3F0FD), skyInk = Color(hex: 0x1F6FB8)
    static let sunTint = Color(hex: 0xFFF1CC), sunInk = Color(hex: 0x8A5A00)
    static let grapeTint = Color(hex: 0xEFE7FB), grapeInk = Color(hex: 0x6A3FB5)
    static let sandTint = Color(hex: 0xF1ECE6), sandInk = Color(hex: 0x4F4555)

    static let cardRadius: CGFloat = 20
    static let controlRadius: CGFloat = 18
    static let dialogRadius: CGFloat = 28
    static let maxContentWidth: CGFloat = 680
}

extension Font {
    /// Rounded system type that follows the person's text size setting.
    static func wb(_ style: Font.TextStyle, _ weight: Font.Weight = .bold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

extension Occasion {
    var symbol: String {
        switch self {
        case .birthday: return "birthday.cake"
        case .holidays: return "gift"
        case .wedding: return "heart"
        case .pets: return "pawprint.fill"
        case .home: return "house"
        case .me: return "person"
        case .general: return "gift"
        }
    }

    var tint: Color {
        switch self {
        case .birthday, .general: return Theme.pinkTint
        case .holidays: return Theme.mintTint
        case .wedding: return Theme.grapeTint
        case .pets: return Theme.skyTint
        case .home: return Theme.sunTint
        case .me: return Theme.sandTint
        }
    }

    var ink: Color {
        switch self {
        case .birthday, .general: return Theme.pinkInk
        case .holidays: return Theme.mintInk
        case .wedding: return Theme.grapeInk
        case .pets: return Theme.skyInk
        case .home: return Theme.sunInk
        case .me: return Theme.sandInk
        }
    }
}

// MARK: - Buttons

/// A chunky, pressable button: a coloured face sitting on a darker edge that sinks when pressed.
struct ChunkyButtonStyle: ButtonStyle {
    var fill: Color = Theme.primary
    var edge: Color = Theme.primaryEdge
    var foreground: Color = .white
    var stroke: Color? = nil
    var height: CGFloat = 56
    var radius: CGFloat = Theme.controlRadius
    var depth: CGFloat = 5
    var fullWidth = true
    var font: Font = .wb(.headline, .heavy)
    var horizontalPadding: CGFloat = 18

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return configuration.label
            .font(font)
            .foregroundStyle(foreground)
            .multilineTextAlignment(.center)
            .padding(.horizontal, horizontalPadding)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: height)
            .background(shape.fill(fill))
            .overlay {
                if let stroke { shape.strokeBorder(stroke, lineWidth: 2) }
            }
            .offset(y: pressed ? depth - 1 : 0)
            .background(shape.fill(edge).offset(y: depth))
            .padding(.bottom, depth)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.6), value: pressed)
            .onChange(of: configuration.isPressed) { _, down in
                if down && isEnabled { Haptics.tap() }
            }
    }
}

extension ButtonStyle where Self == ChunkyButtonStyle {
    static var chunky: ChunkyButtonStyle { ChunkyButtonStyle() }
    static var chunkyWhite: ChunkyButtonStyle {
        ChunkyButtonStyle(fill: .white, edge: Theme.edge, foreground: Theme.text, stroke: Theme.border)
    }
    static var chunkyGreen: ChunkyButtonStyle { ChunkyButtonStyle(fill: Theme.success, edge: Theme.successEdge) }
    static var chunkyBlue: ChunkyButtonStyle { ChunkyButtonStyle(fill: Theme.blue, edge: Theme.blueEdge, height: 50) }
}

/// The main call to action (kept for older call sites).
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        ChunkyButtonStyle(height: height).makeBody(configuration: configuration)
    }
}

/// A secondary action: white, outlined, same chunky feel.
struct OutlineButtonStyle: ButtonStyle {
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        ChunkyButtonStyle(fill: .white, edge: Theme.edge, foreground: Theme.text, stroke: Theme.border, height: height)
            .makeBody(configuration: configuration)
    }
}

/// Cards sink a little and dim while pressed.
struct CardPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

/// A white card with a soft border and a thicker bottom edge.
struct WBCard: ViewModifier {
    var radius: CGFloat = Theme.cardRadius
    var padding: CGFloat = 0
    var fill: Color = Theme.card

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(Theme.border, lineWidth: 2))
            .background(shape.fill(Theme.edge).offset(y: 3))
            .padding(.bottom, 3)
    }
}

extension View {
    func wbCard(radius: CGFloat = Theme.cardRadius, padding: CGFloat = 0, fill: Color = Theme.card) -> some View {
        modifier(WBCard(radius: radius, padding: padding, fill: fill))
    }
}

/// A round 44 pt icon button on a white chunky tile (settings, close, back).
struct IconTileButton: View {
    let systemImage: String
    let label: String
    var size: CGFloat = 44
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .frame(width: size - 6, height: size - 6)
        }
        .buttonStyle(ChunkyButtonStyle(fill: .white, edge: Theme.edge, foreground: Theme.text, stroke: Theme.border,
                                       height: size - 4, radius: 14, depth: 4, fullWidth: false, horizontalPadding: 0))
        .accessibilityLabel(label)
    }
}

struct CloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Theme.text)
                .frame(width: 36, height: 36)
                .background(Theme.sunken, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Close")
    }
}

/// A pill chip, optionally selected (sort options, list choices).
struct ChipButtonStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.wb(.subheadline, .heavy))
            .foregroundStyle(selected ? .white : Theme.text)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Capsule().fill(selected ? Theme.text : Color.white))
            .overlay(Capsule().strokeBorder(selected ? Theme.text : Theme.border, lineWidth: 2))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .contentShape(Capsule())
    }
}

/// A small rounded tag ("Private", "Shared", "Claimed").
struct Tag: View {
    let text: String
    let systemImage: String
    var fill: Color = Theme.sunken
    var ink: Color = Theme.outline

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.wb(.caption, .heavy))
            .foregroundStyle(ink)
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(fill, in: Capsule())
    }
}

/// A tinted rounded square holding an icon.
struct IconBadge: View {
    let systemImage: String
    var tint: Color
    var ink: Color
    var size: CGFloat = 48

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.45, weight: .bold, design: .rounded))
            .foregroundStyle(ink)
            .frame(width: size, height: size)
            .background(tint, in: RoundedRectangle(cornerRadius: size * 0.33, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The little grab handle at the top of our sheets.
struct SheetHandle: View {
    var body: some View {
        Capsule()
            .fill(Theme.edge)
            .frame(width: 44, height: 5)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .accessibilityHidden(true)
    }
}

/// Text field in a rounded, softly filled box.
struct BorderedField: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(keyboard)
            .focused($focused)
            .font(.wb(.body, .bold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                    .strokeBorder(focused ? Theme.primary : Theme.inputBorder, lineWidth: 2)
            )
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
        vc.preferredControlTintColor = UIColor(Theme.primaryInk)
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
        let colored = output.applyingFilter("CIFalseColor", parameters: [
            "inputColor0": CIColor(red: 43 / 255, green: 34 / 255, blue: 51 / 255),
            "inputColor1": CIColor(red: 1, green: 1, blue: 1),
        ])
        guard let cg = CIContext().createCGImage(colored, from: colored.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct ProductImage: View {
    let urlString: String?
    var tint: Color = Theme.sunken

    var body: some View {
        Rectangle()
            .fill(tint)
            .overlay {
                if let s = urlString, let url = URL(string: s) {
                    AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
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
        Image(systemName: "gift")
            .font(.system(size: 30, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.muted)
            .accessibilityHidden(true)
    }
}

struct ToastOverlay: View {
    @Environment(WishlistStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack {
            if let toast = store.toast {
                HStack(spacing: 10) {
                    Image(systemName: icon(toast.kind))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(color(toast.kind))
                    Text(toast.text)
                        .font(.wb(.subheadline, .heavy))
                        .foregroundStyle(Theme.text)
                        .multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .background(.white, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 2))
                .shadow(color: Theme.text.opacity(0.12), radius: 16, y: 6)
                .padding(.horizontal, 20)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .scale(scale: 0.9)).combined(with: .opacity))
                .onTapGesture { store.toast = nil }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isStaticText)
                .task(id: toast.id) {
                    UIAccessibility.post(notification: .announcement, argument: toast.text)
                    try? await Task.sleep(for: .seconds(2.4))
                    if store.toast?.id == toast.id { store.toast = nil }
                }
            }
            Spacer()
        }
        .padding(.top, 6)
        .animation(reduceMotion ? .default : .spring(response: 0.35, dampingFraction: 0.7), value: store.toast)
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
        case .info: return Theme.blue
        case .error: return Theme.danger
        }
    }
}
