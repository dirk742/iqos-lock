//  Stats.swift
//  Smoking statistics: every stick the app detects is logged with its time.
//  Shows a Stats tab and a daily summary notification.

import Charts
import Foundation
import SwiftUI
import UserNotifications

extension IQOSManager {
    static let dailySummaryID = "iqoslock.daily"

    /// Logs `n` finished sticks at `date` (more than one if the app missed some while disconnected).
    func logSticks(_ n: Int, at date: Date) {
        guard n > 0 else { return }
        stickLog.append(contentsOf: Array(repeating: date, count: min(n, 60)))
        persistStats()
        scheduleDailySummary()
    }

    func sticks(on day: Date) -> [Date] {
        let cal = Calendar.current
        return stickLog.filter { cal.isDate($0, inSameDayAs: day) }.sorted()
    }

    func averageGapMinutes(_ times: [Date]) -> Int? {
        guard times.count >= 2 else { return nil }
        let gaps = zip(times.dropFirst(), times).map { $0.timeIntervalSince($1) }.filter { $0 > 60 }
        guard !gaps.isEmpty else { return nil }
        return Int((gaps.reduce(0, +) / Double(gaps.count) / 60).rounded())
    }

    /// Average sticks per day over the `days` full days before `day`.
    func averagePerDay(before day: Date, days: Int) -> Double? {
        let cal = Calendar.current
        guard let first = stickLog.min() else { return nil }
        let start = cal.startOfDay(for: day)
        var total = 0, counted = 0
        for i in 1...days {
            guard let d = cal.date(byAdding: .day, value: -i, to: start) else { continue }
            if d < cal.startOfDay(for: first) { break }
            total += sticks(on: d).count
            counted += 1
        }
        return counted > 0 ? Double(total) / Double(counted) : nil
    }

    func summaryText(for day: Date) -> String {
        let cal = Calendar.current
        let today = sticks(on: day)
        var parts = ["\(today.count) sticks"]
        if let y = cal.date(byAdding: .day, value: -1, to: day), stickLog.contains(where: { $0 < cal.startOfDay(for: day) }) {
            parts.append("yesterday \(sticks(on: y).count)")
        }
        if let avg = averagePerDay(before: day, days: 7) {
            parts.append(String(format: "7-day average %.1f", avg))
        }
        var text = parts.joined(separator: " · ")
        if let gap = averageGapMinutes(today) { text += "\nAverage time between sticks: \(gap) min" }
        text += "\nLock time today: \(lockMinutesOn(day)) min"
        text += "\nSaved in total: \(SavingsData.euro(savings.savedTotal(at: day)))"
        return text
    }

    /// (Re)schedules the next daily summary with the numbers known so far.
    func scheduleDailySummary() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.dailySummaryID])
        guard summaryEnabled else { return }
        let cal = Calendar.current
        let now = Date()
        var target = cal.date(bySettingHour: summaryHour, minute: 0, second: 0, of: now) ?? now
        if target <= now { target = cal.date(byAdding: .day, value: 1, to: target) ?? target }
        let content = UNMutableNotificationContent()
        content.title = "Your IQOS day"
        content.body = summaryText(for: target)
        content.sound = .default
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: target)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        center.add(UNNotificationRequest(identifier: Self.dailySummaryID, content: content, trigger: trigger))
    }
}

struct DayCount: Identifiable {
    let day: Date
    let count: Int
    var id: Date { day }
}

struct StatsView: View {
    @Environment(IQOSManager.self) private var m

    var body: some View {
        @Bindable var mb = m
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { ctx in
                let now = ctx.date
                let today = m.sticks(on: now)
                let cal = Calendar.current
                let yesterday = cal.date(byAdding: .day, value: -1, to: now).map { m.sticks(on: $0).count } ?? 0
                List {
                    Section("Today") {
                        StatRow(icon: "flame", title: "Sticks", value: "\(today.count)")
                        StatRow(icon: "clock.arrow.circlepath", title: "Yesterday", value: "\(yesterday)")
                        if let avg = m.averagePerDay(before: now, days: 7) {
                            StatRow(icon: "chart.bar", title: "7-day average", value: String(format: "%.1f", avg))
                        }
                        if let gap = m.averageGapMinutes(today) {
                            StatRow(icon: "timer", title: "Average time between", value: "\(gap) min")
                        }
                        if let last = m.stickLog.max() {
                            StatRow(icon: "clock", title: "Last stick", value: last.formatted(date: cal.isDateInToday(last) ? .omitted : .abbreviated, time: .shortened))
                        }
                        StatRow(icon: "lock", title: "Lock time today", value: "\(m.lockMinutesOn(now)) min")
                    }

                    SavingsSection(now: now)

                    Section("Last 14 days") {
                        let data = (0..<14).reversed().compactMap { i -> DayCount? in
                            guard let d = cal.date(byAdding: .day, value: -i, to: cal.startOfDay(for: now)) else { return nil }
                            return DayCount(day: d, count: m.sticks(on: d).count)
                        }
                        Chart(data) { item in
                            BarMark(x: .value("Day", item.day, unit: .day), y: .value("Sticks", item.count))
                                .annotation(position: .top) {
                                    if item.count > 0 { Text("\(item.count)").font(.caption2) }
                                }
                        }
                        .chartXAxis {
                            AxisMarks(values: .stride(by: .day, count: 2)) { _ in
                                AxisValueLabel(format: .dateTime.day().month(.defaultDigits))
                            }
                        }
                        .frame(height: 180)
                    }

                    if !today.isEmpty {
                        Section("Today's sticks") {
                            ForEach(Array(today.enumerated()), id: \.offset) { item in
                                HStack {
                                    Text("#\(item.offset + 1)")
                                    Spacer()
                                    Text(item.element.formatted(date: .omitted, time: .shortened)).monospacedDigit()
                                }
                            }
                        }
                    }

                    Section {
                        Toggle("Daily summary notification", isOn: $mb.summaryEnabled)
                        if m.summaryEnabled {
                            Stepper("At \(m.summaryHour):00", value: $mb.summaryHour, in: 0...23)
                        }
                    } footer: {
                        Text("Sticks are counted when the app sees the IQOS stick counter go up, so keep the app connected. Sticks smoked while it was not connected are counted at the moment it reconnects.")
                    }
                }
            }
            .navigationTitle("Stats")
        }
    }
}
