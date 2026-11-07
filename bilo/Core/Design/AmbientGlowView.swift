import SwiftUI

struct AmbientGlowView: View {
    let tab: AppTab
    var workspaceId: UUID? = nil
    var workspace: String? = nil
    var colorName: String? = nil

    private var colors: Palette.AmbientColors {
        Palette.ambientColors(for: tab, workspace: workspace, colorName: colorName, workspaceId: workspaceId)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                // Primary soft elliptical glow orb
                Ellipse()
                    .fill(colors.primary)
                    .frame(width: proxy.size.width * 0.95, height: 280)
                    .offset(x: -proxy.size.width * 0.16, y: -50)
                    .blur(radius: 85)
                    .opacity(0.18)

                // Secondary soft elliptical glow orb
                Ellipse()
                    .fill(colors.secondary)
                    .frame(width: proxy.size.width * 0.88, height: 260)
                    .offset(x: proxy.size.width * 0.22, y: -10)
                    .blur(radius: 95)
                    .opacity(0.16)
            }
            .animation(.easeInOut(duration: 0.45), value: tab)
            .animation(.easeInOut(duration: 0.45), value: workspaceId)
            .animation(.easeInOut(duration: 0.45), value: workspace)
            .animation(.easeInOut(duration: 0.45), value: colorName)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}
