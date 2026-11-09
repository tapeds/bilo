import SwiftUI
import UIKit
import CoreText

// MARK: - Cabin Typeface (Impallari Type, Rodrigo Fuenzalida — SIL OFL)

enum CabinFont {
    /// Registers the bundled variable font once per process (app and widget each have their own copy).
    private static let registration: Void = {
        guard let url = Bundle.main.url(forResource: "Cabin", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    private static let weightAxis = 2003265652 // 'wght'

    static func uiFont(size: CGFloat, weight: Font.Weight) -> UIFont {
        _ = registration
        let value: CGFloat
        switch weight {
        case .ultraLight, .thin, .light, .regular: value = 400
        case .medium: value = 500
        case .semibold: value = 600
        default: value = 700
        }
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: "Cabin-Regular",
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [weightAxis: value]
        ])
        let font = UIFont(descriptor: descriptor, size: size)
        return font.familyName.hasPrefix("Cabin") ? font : UIFont.systemFont(ofSize: size, weight: .init(rawValue: (value - 400) / 600 * 0.3))
    }
}

extension Font {
    static func cabin(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font(CabinFont.uiFont(size: size, weight: weight) as CTFont)
    }
}

enum Palette {
    struct AmbientColors {
        let primary: Color
        let secondary: Color
    }

    static let paper = Color(red: 0.035, green: 0.035, blue: 0.035)
    static let card = Color(red: 0.105, green: 0.105, blue: 0.105)
    static let cardElevated = Color(red: 0.125, green: 0.125, blue: 0.130)
    static let ink = Color.white
    static let muted = Color(red: 0.68, green: 0.68, blue: 0.68)
    static let system = Color.white
    static let green = Color(red: 0.13, green: 0.83, blue: 0.59)
    static let lime = Color(red: 0.76, green: 0.96, blue: 0.25)
    static let yellow = Color(red: 0.96, green: 0.76, blue: 0.20)
    static let line = Color(red: 0.22, green: 0.22, blue: 0.22)
    static let coral = Color(red: 1.0, green: 0.34, blue: 0.25)

    static let accent = green

    static var accentGradient: LinearGradient {
        LinearGradient(
            colors: [accent, accent.opacity(0.82)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func ambientColors(
        for tab: AppTab,
        workspace: String? = nil,
        colorName: String? = nil,
        workspaceId: UUID? = nil
    ) -> AmbientColors {
        let baseHue: Double
        if let colorName {
            let anchor = anchorHue(for: colorName)
            let jitter = uuidJitter(from: workspaceId)
            baseHue = wrapHue(anchor + jitter)
        } else if let workspaceId {
            baseHue = pureUuidHue(from: workspaceId)
        } else if let workspace, workspace.contains("Japan") {
            baseHue = anchorHue(for: "rose")
        } else {
            baseHue = anchorHue(for: "mint")
        }

        // 90° Quadrant Spacing across the 4 tabs
        let tabStep: Double
        switch tab {
        case .overview:
            tabStep = 0.0     // 0° (Base)
        case .activity:
            tabStep = 0.25    // +90°
        case .bills:
            tabStep = 0.50    // +180°
        case .accounts:
            tabStep = 0.75    // +270°
        }

        let primaryHue = wrapHue(baseHue + tabStep)
        // Secondary orb shifted by ~29° (0.08) for a lush analogous dual-tone
        let secondaryHue = wrapHue(primaryHue + 0.08)

        let isGrey = (colorName?.lowercased() == "grey" || colorName?.lowercased() == "slate")
        let primarySat = isGrey ? 0.22 : 0.48
        let primaryBri = isGrey ? 0.85 : 0.92
        let secondarySat = isGrey ? 0.26 : 0.52
        let secondaryBri = isGrey ? 0.88 : 0.94

        return AmbientColors(
            primary: Color(hue: primaryHue, saturation: primarySat, brightness: primaryBri),
            secondary: Color(hue: secondaryHue, saturation: secondarySat, brightness: secondaryBri)
        )
    }

    private static func anchorHue(for colorName: String?) -> Double {
        guard let name = colorName?.lowercased() else { return 0.458 }
        switch name {
        case "coral":
            return 0.033 // ~12°
        case "orange":
            return 0.069 // ~25°
        case "amber":
            return 0.106 // ~38°
        case "lime":
            return 0.236 // ~85°
        case "mint":
            return 0.458 // ~165°
        case "teal":
            return 0.489 // ~176°
        case "sky":
            return 0.550 // ~198°
        case "blue":
            return 0.597 // ~215°
        case "indigo":
            return 0.661 // ~238°
        case "violet", "lavender":
            return 0.744 // ~268°
        case "rose":
            return 0.931 // ~335°
        case "grey", "slate":
            return 0.580 // ~209°
        default:
            return 0.458
        }
    }

    private static func uuidJitter(from uuid: UUID?) -> Double {
        guard let uuid else { return 0 }
        let u = uuid.uuid
        let hash = (UInt32(u.0) << 24) | (UInt32(u.1) << 16) | (UInt32(u.2) << 8) | UInt32(u.3)
        let normalized = Double(hash % 1000) / 1000.0
        return (normalized - 0.5) * 0.10 // ±0.05 (approx ±18°)
    }

    private static func pureUuidHue(from uuid: UUID) -> Double {
        let u = uuid.uuid
        let hash = (UInt32(u.4) << 24) | (UInt32(u.5) << 16) | (UInt32(u.6) << 8) | UInt32(u.7)
        return Double(hash % 1000) / 1000.0
    }

    private static func wrapHue(_ h: Double) -> Double {
        let rem = h.truncatingRemainder(dividingBy: 1.0)
        return rem < 0 ? rem + 1.0 : rem
    }

    static func fluidWash(primary: Color = Palette.accent, secondary: Color = Color.white, cornerRadius: CGFloat = 22) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(card)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [primary.opacity(0.08), secondary.opacity(0.02), Color.clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(0.18), location: 0.0),
                                .init(color: Color.white.opacity(0.06), location: 0.45),
                                .init(color: Color.white.opacity(0.02), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.42), radius: 14, x: 0, y: 7)
    }
}

// MARK: - Reusable Card Modifier

struct BiloCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 18
    var strokeOpacity: Double = 0.16

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Palette.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    stops: [
                                        .init(color: Color.white.opacity(strokeOpacity), location: 0.0),
                                        .init(color: Color.white.opacity(strokeOpacity * 0.4), location: 0.45),
                                        .init(color: Color.white.opacity(0.02), location: 1.0)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: Color.black.opacity(0.40), radius: 14, x: 0, y: 7)
            )
    }
}

extension View {
    func biloCard(cornerRadius: CGFloat = 18, strokeOpacity: Double = 0.16) -> some View {
        modifier(BiloCardModifier(cornerRadius: cornerRadius, strokeOpacity: strokeOpacity))
    }
}

// MARK: - Reusable Spring Button Style

struct BiloSpringButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.68), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == BiloSpringButtonStyle {
    static var biloSpring: BiloSpringButtonStyle { BiloSpringButtonStyle() }
    static func biloSpring(scale: CGFloat) -> BiloSpringButtonStyle { BiloSpringButtonStyle(pressedScale: scale) }
}

// MARK: - Shared Motion Curves

extension Animation {
    /// Clean, non-bouncy transition for tab switches and screen-level state changes.
    static var biloTab: Animation { .snappy(duration: 0.25, extraBounce: 0.0) }
    /// Smooth directional step transition (e.g. Keypad <-> Details).
    static var biloStep: Animation { .snappy(duration: 0.28, extraBounce: 0.0) }
    /// Crisp transition for segmented controls, filter pills, and picker selections.
    static var biloSelection: Animation { .snappy(duration: 0.22, extraBounce: 0.0) }
    /// Smooth settle for numeric rollovers, progress bars, and list additions/removals.
    static var biloData: Animation { .snappy(duration: 0.26, extraBounce: 0.0) }
}

