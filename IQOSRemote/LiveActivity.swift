//  LiveActivity.swift
//  Lock-screen + Dynamic Island countdown. One Live Activity is kept on screen:
//  "IQOS free" or a segment bar that empties until the IQOS is free again.
//  iOS only lets an app START a Live Activity while it is open; updating it
//  works from the background (Bluetooth), so it is started/refreshed whenever
//  the app comes to the foreground and only updated afterwards.

import ActivityKit
import Foundation

extension IQOSManager {
    private var currentActivity: Activity<LockActivityAttributes>? {
        Activity<LockActivityAttributes>.activities.first { $0.activityState == .active || $0.activityState == .stale }
    }

    private func activityState() -> LockActivityAttributes.ContentState {
        let today = sticks(on: Date())
        let saved = SavingsData.euro(savings.savedTotal(at: Date()))
        if let end = unlockAt {   // also after the time is up, until the unlock is confirmed
            let start = lastStickAt ?? end.addingTimeInterval(-Double(lockMinutesThisStick) * 60)
            let mins = max(1, Int((end.timeIntervalSince(start) / 60).rounded()))
            return .init(lockStart: start, lockEnd: end, minutes: mins, sticksToday: today.count, lastStick: lastStickAt, saved: saved)
        }
        return .init(lockStart: nil, lockEnd: nil, minutes: 0, sticksToday: today.count, lastStick: lastStickAt, saved: saved)
    }

    /// Update the countdown (works in the background). Starts one if none is running and iOS allows it.
    func updateLockActivity() {
        guard liveActivityEnabled else { endLockActivity(); return }
        let state = activityState()
        let content = ActivityContent(state: state, staleDate: state.lockEnd)
        if let a = currentActivity {
            Task { await a.update(content) }
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            info("Lock-screen countdown: Live Activities are switched off in iOS Settings")
            return
        }
        do {
            _ = try Activity.request(attributes: LockActivityAttributes(), content: content)
        } catch {
            // Normal when the app is in the background: it will be started next time the app is opened.
            info("Lock-screen countdown not started now (\(error.localizedDescription))")
        }
    }

    /// Called when the app comes to the foreground: make sure exactly one fresh countdown is shown.
    func syncLockActivity() {
        guard liveActivityEnabled else { endLockActivity(); return }
        let all = Activity<LockActivityAttributes>.activities
        // Live Activities end after ~8 hours; replace old/ended ones with a fresh one.
        let keep = all.first { $0.activityState == .active }
        for a in all where a.id != keep?.id {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
        updateLockActivity()
    }

    func endLockActivity() {
        for a in Activity<LockActivityAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
