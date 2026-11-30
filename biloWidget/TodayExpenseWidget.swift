import WidgetKit
import SwiftUI

struct TodayExpenseEntry: TimelineEntry {
    let date: Date
    let snapshot: TodayWidgetSnapshot
}

struct TodayExpenseProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayExpenseEntry {
        let now = Date.now
        return TodayExpenseEntry(date: now, snapshot: TodayWidgetDataManager.shared.loadSnapshot(for: now))
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayExpenseEntry) -> Void) {
        let now = Date.now
        let snapshot = TodayWidgetDataManager.shared.loadSnapshot(for: now)
        completion(TodayExpenseEntry(date: now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayExpenseEntry>) -> Void) {
        let calendar = Calendar.current
        let currentDate = Date.now
        let baseSnapshot = TodayWidgetDataManager.shared.loadSnapshot(for: currentDate, calendar: calendar)
        var entries: [TodayExpenseEntry] = [
            TodayExpenseEntry(date: currentDate, snapshot: baseSnapshot)
        ]

        let todayStart = calendar.startOfDay(for: currentDate)
        for dayOffset in 1...14 {
            if let midnight = calendar.date(byAdding: .day, value: dayOffset, to: todayStart) {
                let daySnapshot = baseSnapshot.resolved(for: midnight, calendar: calendar)
                entries.append(TodayExpenseEntry(date: midnight, snapshot: daySnapshot))
            }
        }

        let thirtyMinutesLater = calendar.date(byAdding: .minute, value: 30, to: currentDate)
            ?? currentDate.addingTimeInterval(1800)
        let nextMidnight = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? thirtyMinutesLater
        let nextUpdate = min(thirtyMinutesLater, nextMidnight)

        let timeline = Timeline(entries: entries, policy: .after(nextUpdate))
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
