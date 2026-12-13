//  Savings.swift
//  Shared between the app and the widget extension: how much money is saved
//  compared with the old habit, and the storage both can read (app group).

import Foundation

struct SavingsData: Codable, Equatable {
    /// Times of all logged sticks (seconds since 1970).
    var sticks: [Double] = []
    /// Old habit: sticks per day.
    var baseline: Int = 20
    /// Price of a pack of 20, in euro.
    var packPrice: Double = 4
    var jokers: Int = 0

    var stickPrice: Double { packPrice / 20 }

    func count(on day: Date) -> Int {
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        guard let end = cal.date(byAdding: .day, value: 1, to: start) else { return 0 }
        return sticks.filter { $0 >= start.timeIntervalSince1970 && $0 < end.timeIntervalSince1970 }.count
    }

    /// Counting starts on the first FULL day: the day after the first logged stick.
    var firstFullDay: Date? {
        guard let first = sticks.min() else { return nil }
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date(timeIntervalSince1970: first)))
    }

    /// Saved so far today. The old habit is spread evenly over 08:00-24:00, so the
    /// day does not start with a full pack "saved" in the morning.
    func savedToday(at now: Date) -> Double {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        guard let first = firstFullDay, today >= first else { return 0 }
        let hours = Double(cal.component(.hour, from: now)) + Double(cal.component(.minute, from: now)) / 60
        let part = min(1, max(0, (hours - 8) / 16))
        return (Double(baseline) * part - Double(count(on: now))) * stickPrice
    }

    /// Saved on all finished days plus today so far. Days above the old habit count against it.
    func savedTotal(at now: Date) -> Double {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        guard let first = firstFullDay, today >= first else { return 0 }
        let days = cal.dateComponents([.day], from: first, to: today).day ?? 0
        let smoked = sticks.filter { $0 >= first.timeIntervalSince1970 && $0 < today.timeIntervalSince1970 }.count
        return Double(days * baseline - smoked) * stickPrice + savedToday(at: now)
    }

    static func euro(_ v: Double) -> String {
        let cents = Int((abs(v) * 100).rounded())
        return (v < 0 && cents > 0 ? "-" : "") + String(format: "€%d.%02d", cents / 100, cents % 100)
    }
}

/// Storage that both the app and the widget can open. The app group name is
/// changed by the sideload tool, so it is read from the provisioning profile.
enum SharedStore {
    static let groupID: String? = {
        var names = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        names += profileGroups()
        return names.first { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil }
    }()

    private static var fileURL: URL? {
        groupID.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }?
            .appendingPathComponent("savings.json")
    }

    private static func profileGroups() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let a = data.range(of: Data("<?xml".utf8)),
              let b = data.range(of: Data("</plist>".utf8), in: a.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                from: data.subdata(in: a.lowerBound..<b.upperBound), format: nil) as? [String: Any],
              let ent = plist["Entitlements"] as? [String: Any]
        else { return [] }
        return (ent["com.apple.security.application-groups"] as? [String] ?? []).sorted()
    }

    static func load() -> SavingsData? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SavingsData.self, from: data)
    }

    @discardableResult
    static func save(_ s: SavingsData) -> Bool {
        guard let url = fileURL, let data = try? JSONEncoder().encode(s) else { return false }
        // Readable while the phone is locked: the app also writes in the background.
        return (try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }
}
