import SwiftUI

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

    static func ambientColors(for tab: AppTab, workspace: String? = nil, colorName: String? = nil) -> AmbientColors {
        if let colorName {
            switch colorName.lowercased() {
            case "mint":
                return AmbientColors(
                    primary: Color(red: 0.52, green: 0.88, blue: 0.78),
                    secondary: Color(red: 0.45, green: 0.75, blue: 0.95)
                )
            case "coral":
                return AmbientColors(
                    primary: Color(red: 0.95, green: 0.55, blue: 0.50),
                    secondary: Color(red: 0.95, green: 0.75, blue: 0.50)
                )
            case "rose":
                return AmbientColors(
                    primary: Color(red: 0.95, green: 0.62, blue: 0.76),
                    secondary: Color(red: 0.78, green: 0.66, blue: 0.95)
                )
            case "violet", "lavender":
                return AmbientColors(
                    primary: Color(red: 0.75, green: 0.60, blue: 0.95),
                    secondary: Color(red: 0.95, green: 0.55, blue: 0.70)
                )
            case "sky", "blue":
                return AmbientColors(
                    primary: Color(red: 0.40, green: 0.75, blue: 0.95),
                    secondary: Color(red: 0.50, green: 0.88, blue: 0.80)
                )
            case "lime":
                return AmbientColors(
                    primary: Color(red: 0.75, green: 0.95, blue: 0.40),
                    secondary: Color(red: 0.45, green: 0.85, blue: 0.75)
                )
            case "amber", "orange":
                return AmbientColors(
                    primary: Color(red: 0.95, green: 0.80, blue: 0.55),
                    secondary: Color(red: 0.95, green: 0.60, blue: 0.45)
                )
            case "teal":
                return AmbientColors(
                    primary: Color(red: 0.35, green: 0.85, blue: 0.80),
                    secondary: Color(red: 0.45, green: 0.75, blue: 0.95)
                )
            case "indigo":
                return AmbientColors(
                    primary: Color(red: 0.60, green: 0.55, blue: 0.95),
                    secondary: Color(red: 0.78, green: 0.65, blue: 0.95)
                )
            default:
                break
            }
        }
        if let workspace, workspace.contains("Japan") {
            return AmbientColors(
                primary: Color(red: 0.95, green: 0.62, blue: 0.76), // cherry blossom rose
                secondary: Color(red: 0.78, green: 0.66, blue: 0.95) // light wisteria violet
            )
        }
        switch tab {
        case .overview:
            return AmbientColors(
                primary: Color(red: 0.52, green: 0.88, blue: 0.78), // soft mint
                secondary: Color(red: 0.45, green: 0.75, blue: 0.95) // ice sky
            )
        case .activity:
            return AmbientColors(
                primary: Color(red: 0.75, green: 0.60, blue: 0.95), // lavender
                secondary: Color(red: 0.95, green: 0.55, blue: 0.70) // blush rose
            )
        case .bills:
            return AmbientColors(
                primary: Color(red: 0.40, green: 0.82, blue: 0.88), // ice cyan
                secondary: Color(red: 0.65, green: 0.65, blue: 0.95) // soft periwinkle
            )
        case .accounts:
            return AmbientColors(
                primary: Color(red: 0.95, green: 0.80, blue: 0.55), // champagne gold
                secondary: Color(red: 0.95, green: 0.60, blue: 0.45) // soft amber peach
            )
        }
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
