import SwiftUI
import SwiftData

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var preferences: [FinancePreferences]
    @AppStorage("overview.showSafeToSpend") private var showSafeToSpend = true
    @AppStorage("overview.showNetWorth") private var showNetWorth = true
    @AppStorage("overview.showTopCategories") private var showTopCategories = true
    @AppStorage("overview.showCashFlow") private var showCashFlow = true
    @AppStorage("appearance.accent") private var accentName = "mint"
    private var monthStartDay: Int { preferences.first?.cycleStartDay ?? 1 }
    private var currencyCode: String { preferences.first?.currencyCode ?? "IDR" }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                settingsRow("Currency", detail: currencyCode, icon: "banknote")
                VStack(alignment: .leading, spacing: 12) {
                    Text("Accent color").font(.system(size: 19, weight: .semibold)).foregroundStyle(Palette.ink)
                    Text("Used for highlights and controls").font(.system(size: 17, weight: .regular)).foregroundStyle(Palette.muted)
                    HStack(spacing: 15) {
                        ForEach(Palette.accentOptions) { option in
                            Button { accentName = option.name } label: {
                                Circle().fill(option.color).frame(width: 34, height: 34)
                                    .overlay(Circle().stroke(Palette.ink, lineWidth: accentName == option.name ? 2 : 0).padding(-4))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(option.name.capitalized) accent")
                            .accessibilityAddTraits(accentName == option.name ? .isSelected : [])
                        }
                    }
                }
                .padding(16)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 8) {
                    Text("Monthly cycle").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.muted)
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Month starts on").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.ink)
                            Text("Used by activity and bills calendar").font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        Picker("Month starts on", selection: Binding(get: { monthStartDay }, set: updateCycleDay)) {
                            ForEach(1...31, id: \.self) { day in Text("\(day)").tag(day) }
                        }
                        .pickerStyle(.menu)
                        .tint(Palette.system)
                    }
                }
                .padding(14)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 9) {
                    Text("Overview cards").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.muted)
                    Toggle("Safe to spend", isOn: $showSafeToSpend)
                    Toggle("Net worth", isOn: $showNetWorth)
                    Toggle("Top categories", isOn: $showTopCategories)
                    Toggle("Cash flow", isOn: $showCashFlow)
                }
                .font(.system(size: 14, weight: .medium))
                .tint(Palette.accent)
                .foregroundStyle(Palette.ink)
                .padding(14)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                Spacer()
            }
            }
            .padding(22)
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.foregroundStyle(Palette.ink) } }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }

    private func updateCycleDay(_ day: Int) {
        if let preference = preferences.first {
            preference.cycleStartDay = day
        } else {
            modelContext.insert(FinancePreferences(cycleStartDay: day))
        }
    }

    private func settingsRow(_ title: String, detail: String, icon: String) -> some View {
        HStack(spacing: 13) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(Palette.system)
                .frame(width: 36, height: 36).background(Palette.accent.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                Text(detail).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
        }
        .padding(13)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
