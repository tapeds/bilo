import Testing
@testable import bilo
import SwiftUI

struct CategoryStyleTests {
    @Test func colorPaletteContainsTwelveColorsWithoutWhite() {
        #expect(CategoryStyle.colors.count == 12)

        // Ensure no color option is pure white / Palette.system
        for option in CategoryStyle.colors {
            #expect(option.color != Palette.system, "Color \(option.name) should not be white")
            #expect(!option.name.isEmpty)
            #expect(!option.label.isEmpty)
        }
    }

    @Test func blueAndGreyColorsAreProperlyDefined() {
        let blueOption = CategoryStyle.colors.first { $0.name == "blue" }
        #expect(blueOption != nil)
        #expect(blueOption?.label == "Blue")

        let greyOption = CategoryStyle.colors.first { $0.name == "grey" }
        #expect(greyOption != nil)
        #expect(greyOption?.label == "Grey")
    }

    @Test func categoryColorFallbacksMapAppropriately() {
        #expect(CategoryStyle.color(named: nil, categoryName: "Food & dining") == Palette.coral)
        #expect(CategoryStyle.color(named: nil, categoryName: "Shopping") == Palette.green)
        #expect(CategoryStyle.color(named: nil, categoryName: "Bills & utilities") == Palette.lime)
        #expect(CategoryStyle.color(named: nil, categoryName: "Subscriptions") == Palette.muted)

        // Transport should resolve to Blue, not white
        let transportColor = CategoryStyle.color(named: nil, categoryName: "Transport")
        #expect(transportColor != Palette.system)

        // Default / Unknown category should resolve to Grey, not white
        let defaultColor = CategoryStyle.color(named: nil, categoryName: "Uncategorized")
        #expect(defaultColor != Palette.system)
    }

    @Test func legacyColorNamesResolveGracefully() {
        // "slate" was renamed to "grey", test that "slate" still resolves to a valid color
        let slateColor = CategoryStyle.color(named: "slate")
        #expect(slateColor != Palette.system)
    }

    @Test func iconsListHasStandardExpectedSymbols() {
        #expect(CategoryStyle.icons.contains("fork.knife"))
        #expect(CategoryStyle.icons.contains("car.fill"))
        #expect(CategoryStyle.icons.contains("bag.fill"))
        #expect(CategoryStyle.icons.contains("bolt.fill"))
        #expect(CategoryStyle.icons.count >= 10)
    }
}
