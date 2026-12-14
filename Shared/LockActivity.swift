//  LockActivity.swift
//  Shared between the app and the widget extension: the data shown in the
//  lock-screen / Dynamic Island countdown (Live Activity).

import ActivityKit
import Foundation

struct LockActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// When the current lock window started (stick finished). nil = IQOS is free.
        var lockStart: Date?
        /// When the IQOS is free again. nil = IQOS is free.
        var lockEnd: Date?
        /// Lock time of this stick in minutes (= number of segments, max 60).
        var minutes: Int
        var sticksToday: Int
        var lastStick: Date?
        /// Total money saved, ready to show (nil in activities from older versions).
        var saved: String?

        var isLocked: Bool {
            guard let end = lockEnd else { return false }
            return end > Date()
        }
        /// The time is over, but the IQOS has not confirmed the unlock yet.
        var isUnlocking: Bool { lockEnd != nil && !isLocked }
        /// Safe range for timer views (start is never after end).
        var range: ClosedRange<Date>? {
            guard let s = lockStart, let e = lockEnd else { return nil }
            return min(s, e)...e
        }
    }
}
