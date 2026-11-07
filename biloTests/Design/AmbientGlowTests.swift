import Testing
@testable import bilo
import SwiftUI
import Foundation

@MainActor
struct AmbientGlowTests {
    @Test func tabsInSameWorkspaceProduceDifferentColors() {
        let workspaceId = UUID()
        let overview = Palette.ambientColors(for: .overview, colorName: "mint", workspaceId: workspaceId)
        let activity = Palette.ambientColors(for: .activity, colorName: "mint", workspaceId: workspaceId)
        let bills = Palette.ambientColors(for: .bills, colorName: "mint", workspaceId: workspaceId)
        let accounts = Palette.ambientColors(for: .accounts, colorName: "mint", workspaceId: workspaceId)

        // All 4 tabs should have distinct primary colors
        #expect(overview.primary != activity.primary)
        #expect(overview.primary != bills.primary)
        #expect(overview.primary != accounts.primary)
        #expect(activity.primary != bills.primary)
        #expect(activity.primary != accounts.primary)
        #expect(bills.primary != accounts.primary)

        // Within each tab, primary and secondary orbs should be distinct
        #expect(overview.primary != overview.secondary)
        #expect(activity.primary != activity.secondary)
        #expect(bills.primary != bills.secondary)
        #expect(accounts.primary != accounts.secondary)
    }

    @Test func differentWorkspacesProduceDifferentColors() {
        let ws1 = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let ws2 = UUID(uuidString: "99999999-9999-9999-9999-999999999999")!

        let colors1 = Palette.ambientColors(for: .overview, colorName: "rose", workspaceId: ws1)
        let colors2 = Palette.ambientColors(for: .overview, colorName: "sky", workspaceId: ws2)

        #expect(colors1.primary != colors2.primary)
    }

    @Test func ambientColorGenerationIsDeterministic() {
        let wsId = UUID()
        let first = Palette.ambientColors(for: .bills, colorName: "amber", workspaceId: wsId)
        let second = Palette.ambientColors(for: .bills, colorName: "amber", workspaceId: wsId)

        #expect(first.primary == second.primary)
        #expect(first.secondary == second.secondary)
    }
}
