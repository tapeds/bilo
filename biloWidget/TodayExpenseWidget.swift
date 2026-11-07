import WidgetKit
import SwiftUI

struct TodayExpenseEntry: TimelineEntry {
    let date: Date
    let snapshot: TodayWidgetSnapshot
}

struct TodayExpenseProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayExpenseEntry {
        TodayExpenseEntry(date: .now, snapshot: TodayWidgetDataManager.shared.loadSnapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayExpenseEntry) -> Void) {
        let snapshot = TodayWidgetDataManager.shared.loadSnapshot()
        completion(TodayExpenseEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayExpenseEntry>) -> Void) {
        let snapshot = TodayWidgetDataManager.shared.loadSnapshot()
        let currentDate = Date.now
        let entry = TodayExpenseEntry(date: currentDate, snapshot: snapshot)

        // Refresh at the next 30-minute interval or when explicitly triggered by Bilo
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: currentDate)
            ?? currentDate.addingTimeInterval(1800)

        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }
}

struct TodayExpenseWidget: Widget {
    let kind: String = "TodayExpenseWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodayExpenseProvider()) { entry in
            TodayExpenseWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("Today's Expense")
        .description("Track today's spending progress against your dynamic safe limit.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}
