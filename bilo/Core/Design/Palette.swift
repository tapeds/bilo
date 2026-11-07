import SwiftUI

enum Palette {
    struct AccentOption: Identifiable {
        let name: String
        let color: Color
        var id: String { name }
    }

    static let paper = Color(red: 0.035, green: 0.035, blue: 0.035)
    static let card = Color(red: 0.105, green: 0.105, blue: 0.105)
    static let ink = Color.white
    static let muted = Color(red: 0.68, green: 0.68, blue: 0.68)
    static let system = Color.white
    static let green = Color(red: 0.13, green: 0.83, blue: 0.59)
    static let lime = Color(red: 0.76, green: 0.96, blue: 0.25)
    static let line = Color(red: 0.25, green: 0.25, blue: 0.25)
    static let coral = Color(red: 1.0, green: 0.34, blue: 0.25)

    static let accentOptions: [AccentOption] = [
        AccentOption(name: "mint", color: Palette.green), AccentOption(name: "coral", color: Palette.coral),
        AccentOption(name: "amber", color: Color(red: 0.94, green: 0.65, blue: 0.30)),
        AccentOption(name: "violet", color: Color(red: 0.72, green: 0.58, blue: 0.92)),
        AccentOption(name: "sky", color: Color(red: 0.40, green: 0.72, blue: 0.90))
    ]

    static var accent: Color {
        let selectedName = UserDefaults.standard.string(forKey: "appearance.accent") ?? "mint"
        return accentOptions.first(where: { $0.name == selectedName })?.color ?? green
    }

    static func fluidWash(primary: Color, secondary: Color, cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(card)
    }
}
