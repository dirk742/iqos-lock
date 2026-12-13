//  Joker.swift
//  Reward for smoking less: a day below the 7-day average earns one joker for
//  the next day. A joker halves one lock time. Waiting time itself earns nothing,
//  so a night's sleep gives no credit.

import Foundation
import SwiftUI

extension IQOSManager {
    static let maxJokers = 2
    static let jokerMinDays = 3

    /// Average of up to 7 full days before `day`; nil with fewer than 3 full days.
    func jokerAverage(before day: Date) -> Double? {
        let cal = Calendar.current
        let s = savings
        guard let first = s.firstFullDay else { return nil }
        let start = cal.startOfDay(for: day)
        let days = (1...7).compactMap { cal.date(byAdding: .day, value: -$0, to: start) }.filter { $0 >= first }
        guard days.count >= Self.jokerMinDays else { return nil }
        return Double(days.map { s.count(on: $0) }.reduce(0, +)) / Double(days.count)
    }

    /// Checks every finished day once. Called after the stick counter was read,
    /// so sticks smoked while disconnected are in the log first.
    func awardJokers(now: Date = Date()) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        guard let yesterday = cal.date(byAdding: .day, value: -1, to: today) else { return }
        guard let checked = jokerCheckedDay else {
            jokerCheckedDay = yesterday      // first run: start with today
            return
        }
        guard var day = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: checked)), day < today else { return }
        while day < today {
            if jokersEnabled, let avg = jokerAverage(before: day) {
                let n = sticks(on: day).count
                if Double(n) < avg, jokers < Self.maxJokers {
                    jokers += 1
                    info("Joker earned: \(n) sticks, average \(String(format: "%.1f", avg))")
                }
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        jokerCheckedDay = yesterday
        persistStats()
    }

    /// A joker can be used once per lock, while the IQOS is waiting.
    var canUseJoker: Bool {
        guard jokersEnabled, jokers > 0, let until = unlockAt, until > Date(), let stick = lastStickAt else { return false }
        return jokerUsedFor != stick
    }

    func useJoker() {
        guard canUseJoker, let until = unlockAt, let stick = lastStickAt else { return }
        let now = Date()
        let half = stick.addingTimeInterval(until.timeIntervalSince(stick) / 2)
        jokers -= 1
        jokerUsedFor = stick
        lockMinutesThisStick = max(1, Int((half.timeIntervalSince(stick) / 60).rounded()))
        unlockAt = max(now, half)
        if half > now { scheduleUnlockNotification() } else { cancelUnlockNotification() }
        info("Joker used: free at \(max(now, half).formatted(date: .omitted, time: .shortened))")
        updateLockActivity()
        persistStats()
        Task { await autoLockTick() }
    }
}

struct JokerRow: View {
    @Environment(IQOSManager.self) private var m
    @State private var asking = false

    var body: some View {
        if m.jokersEnabled {
            HStack {
                Label("Jokers: \(m.jokers) of \(IQOSManager.maxJokers)", systemImage: "gift")
                Spacer()
                if m.canUseJoker {
                    Button("Use joker") { asking = true }.buttonStyle(.borderedProminent)
                }
            }
            .confirmationDialog("Halve this lock time?", isPresented: $asking, titleVisibility: .visible) {
                Button("Use 1 joker") { m.useJoker() }
                Button("Keep it", role: .cancel) {}
            }
        }
    }
}

struct SavingsSection: View {
    @Environment(IQOSManager.self) private var m
    let now: Date

    var body: some View {
        let s = m.savings
        Section {
            StatRow(icon: "eurosign.circle", title: "Total saved", value: SavingsData.euro(s.savedTotal(at: now)))
            StatRow(icon: "sun.max", title: "Today so far", value: SavingsData.euro(s.savedToday(at: now)))
            if m.jokersEnabled {
                StatRow(icon: "gift", title: "Jokers", value: "\(m.jokers)")
                if let avg = m.jokerAverage(before: now) {
                    StatRow(icon: "target", title: "Joker tomorrow if below", value: String(format: "%.1f", avg))
                }
            }
        } header: { Text("Saved") }
          footer: { Text("Compared with \(m.baseline) sticks a day at \(SavingsData.euro(m.packPrice)) a pack, from the first full day. Today's old habit is spread over 08:00-24:00.") }
    }
}
