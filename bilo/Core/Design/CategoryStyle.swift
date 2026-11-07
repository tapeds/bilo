import SwiftUI

enum CategoryStyle {
    struct ColorOption: Identifiable {
        let name: String
        let label: String
        let color: Color
        var id: String { name }
    }

    static let colors: [ColorOption] = [
        ColorOption(name: "mint", label: "Mint", color: Palette.green),
        ColorOption(name: "coral", label: "Coral", color: Palette.coral),
        ColorOption(name: "lime", label: "Lime", color: Palette.lime),
        ColorOption(name: "blue", label: "Blue", color: Color(red: 0.22, green: 0.55, blue: 0.95)),
        ColorOption(name: "violet", label: "Violet", color: Color(red: 0.70, green: 0.53, blue: 0.92)),
        ColorOption(name: "amber", label: "Amber", color: Color(red: 0.95, green: 0.68, blue: 0.28)),
        ColorOption(name: "sky", label: "Sky", color: Color(red: 0.30, green: 0.72, blue: 0.96)),
        ColorOption(name: "indigo", label: "Indigo", color: Color(red: 0.40, green: 0.43, blue: 0.93)),
        ColorOption(name: "rose", label: "Rose", color: Color(red: 0.94, green: 0.42, blue: 0.62)),
        ColorOption(name: "teal", label: "Teal", color: Color(red: 0.10, green: 0.72, blue: 0.68)),
        ColorOption(name: "orange", label: "Orange", color: Color(red: 0.98, green: 0.53, blue: 0.22)),
        ColorOption(name: "grey", label: "Grey", color: Color(red: 0.55, green: 0.58, blue: 0.65))
    ]

    static let icons = [
        "fork.knife", "car.fill", "bag.fill", "bolt.fill", "arrow.triangle.2.circlepath",
        "house.fill", "ellipsis", "heart.fill", "pawprint.fill", "airplane",
        "gamecontroller.fill", "gift.fill", "cup.and.saucer.fill", "cart.fill",
        "cross.case.fill", "book.fill"
    ]

    static func color(named name: String?, categoryName: String? = nil) -> Color {
        if let name {
            if name == "slate" { return Color(red: 0.55, green: 0.58, blue: 0.65) }
            if let color = colors.first(where: { $0.name == name })?.color { return color }
        }
        switch categoryName?.lowercased() {
        case "food & dining", "food":
            return Palette.coral
        case "transport", "transportation":
            return Color(red: 0.22, green: 0.55, blue: 0.95)
        case "shopping":
            return Palette.green
        case "bills & utilities", "utilities":
            return Palette.lime
        case "subscriptions":
            return Palette.muted
        case "others":
            return Color(red: 0.55, green: 0.58, blue: 0.65)
        default:
            return Color(red: 0.55, green: 0.58, blue: 0.65)
        }
    }
}
