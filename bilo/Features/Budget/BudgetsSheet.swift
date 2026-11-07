import SwiftUI
import SwiftData

struct BudgetsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    BudgetRow(name: "Food & dining", detail: "Rp 1,24 jt of Rp 2 jt", amount: "62%", progress: 0.62, icon: "fork.knife", tint: Color(red: 0.87, green: 0.73, blue: 0.52))
                    BudgetRow(name: "Getting around", detail: "Rp 420 rb of Rp 750 rb", amount: "56%", progress: 0.56, icon: "tram.fill", tint: Color(red: 0.63, green: 0.73, blue: 0.79))
                    BudgetRow(name: "Little pleasures", detail: "Rp 385 rb of Rp 500 rb", amount: "77%", progress: 0.77, icon: "sparkles", tint: Color(red: 0.78, green: 0.68, blue: 0.77))
                }
                .padding(18)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(22)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Monthly budgets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.foregroundStyle(Palette.ink) } }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }
}
