//  SavingsWidget.swift
//  Home-screen (and lock-screen) widget: money saved today and in total.

import SwiftUI
import WidgetKit

struct SavingsEntry: TimelineEntry {
    let date: Date
    let data: SavingsData?
}

struct SavingsProvider: TimelineProvider {
    func placeholder(in context: Context) -> SavingsEntry { SavingsEntry(date: Date(), data: SavingsData()) }

    func getSnapshot(in context: Context, completion: @escaping (SavingsEntry) -> Void) {
        completion(SavingsEntry(date: Date(), data: SharedStore.load() ?? (context.isPreview ? SavingsData() : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SavingsEntry>) -> Void) {
        let data = SharedStore.load()
        let now = Date()
        let entries = (0..<24).map { SavingsEntry(date: now.addingTimeInterval(Double($0) * 1800), data: data) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct SavingsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SavingsWidget", provider: SavingsProvider()) { entry in
            SavingsWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(.systemBackground) }
        }
        .configurationDisplayName("Money saved")
        .description("What you saved today and in total by smoking less.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct SavingsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SavingsEntry

    var body: some View {
        if let d = entry.data {
            let today = SavingsData.euro(d.savedToday(at: entry.date))
            let total = SavingsData.euro(d.savedTotal(at: entry.date))
            let n = d.count(on: entry.date)
            if family == .accessoryRectangular {
                VStack(alignment: .leading) {
                    Text("Saved \(total)").font(.headline)
                    Text("Today \(today)")
                    Text("\(n) stick\(n == 1 ? "" : "s") today")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Total saved", systemImage: "eurosign.circle.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(.teal)
                    Text(total)
                        .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                        .minimumScaleFactor(0.5).lineLimit(1)
                    Spacer(minLength: 0)
                    Text("Today \(today)").font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
                    Text("\(n) of \(d.baseline) sticks" + (d.jokers > 0 ? " · \(d.jokers) joker\(d.jokers == 1 ? "" : "s")" : ""))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        } else {
            Text("Open IQOS Lock once").font(.footnote).foregroundStyle(.secondary)
        }
    }
}
