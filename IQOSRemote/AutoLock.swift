//  AutoLock.swift
//  "One stick, then wait": when the device's stick counter goes up, lock the
//  IQOS (after a short delay so the current stick is not cut off) and unlock it
//  again once the lock time has passed. A local notification tells the user when
//  the lock time is over; opening the app then unlocks the device.

import Foundation
import UserNotifications

extension IQOSManager {
    static let unlockNotificationID = "iqoslock.unlock"

    /// Lock time that applies on the given day (daily growth included).
    func lockMinutesOn(_ date: Date = Date()) -> Int {
        guard growDaily else { return lockMinutes }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: growStart), to: cal.startOfDay(for: date)).day ?? 0
        return min(max(lockMinutes, growMax), lockMinutes + max(0, days))
    }

    /// Sets today's lock time; daily growth continues from here.
    func setTodayLockMinutes(_ minutes: Int) {
        lockMinutes = minutes
        growStart = Calendar.current.startOfDay(for: Date())
    }

    /// Called whenever a fresh stick counter has been read from the device.
    func checkStick(_ count: Int) {
        guard let last = lastStickCount else {
            lastStickCount = count
            info("Auto-lock: starting count \(count) sticks")
            return
        }
        if count < last {          // counter reset or another device
            lastStickCount = count
            return
        }
        guard count > last else { return }
        lastStickCount = count
        let now = Date()
        lastStickAt = now
        logSticks(count - last, at: now)
        info("Auto-lock: new stick detected (total \(count))")
        guard autoLockEnabled else { updateLockActivity(); return }
        pendingLockAt = now.addingTimeInterval(Double(lockDelayMinutes) * 60)
        lockMinutesThisStick = lockMinutesOn(now)
        unlockAt = now.addingTimeInterval(Double(lockMinutesThisStick) * 60)
        scheduleUnlockNotification()
        updateLockActivity()
    }

    /// Applies a pending lock or a due unlock. Safe to call often.
    func autoLockTick(enforce: Bool = false) async {
        guard state == .ready, let until = unlockAt else { return }
        let now = Date()
        if now >= until {
            do {
                try await send(Cmd.unlock)
                locked = false
                unlockAt = nil
                pendingLockAt = nil
                updateLockActivity()
                info("Auto-lock: time is up, IQOS unlocked")
            } catch {
                log(.error, "Auto-unlock failed: \(error.localizedDescription)")
            }
            return
        }
        if let lockAt = pendingLockAt {
            guard now >= lockAt else { return }
            do {
                try await send(Cmd.lock)
                locked = true
                pendingLockAt = nil
                info("Auto-lock: IQOS locked until \(until.formatted(date: .omitted, time: .shortened))")
            } catch {
                log(.error, "Auto-lock failed: \(error.localizedDescription)")
            }
        } else if enforce {
            // Inside the lock window after a reconnect: make sure it is still locked.
            try? await send(Cmd.lock)
            locked = true
        }
    }

    /// Re-reads the stick counter and applies the lock rules (throttled).
    func poll(force: Bool = false) async {
        guard state == .ready else { return }
        if !force, Date().timeIntervalSince(lastPoll) < 15 { return }
        lastPoll = Date()
        if let f = try? await request(Cmd.telemetry) {
            let t = Parse.telemetry(f)
            if let c = t.count {
                puffCount = c
                checkStick(c)
            }
        }
        await autoLockTick()
    }

    func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                await self?.poll()
            }
        }
    }

    /// Emergency / manual: end the lock window and unlock now.
    func unlockNow() {
        unlockAt = nil
        pendingLockAt = nil
        cancelUnlockNotification()
        setLocked(false)
        updateLockActivity()
    }

    // MARK: Notifications

    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func scheduleUnlockNotification() {
        cancelUnlockNotification()
        guard let until = unlockAt else { return }
        let content = UNMutableNotificationContent()
        content.title = "IQOS free again"
        content.body = "\(lockMinutesThisStick) minutes have passed. Open IQOS Lock to unlock your IQOS."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, until.timeIntervalSinceNow), repeats: false)
        let request = UNNotificationRequest(identifier: Self.unlockNotificationID, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    func cancelUnlockNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.unlockNotificationID])
    }
}
