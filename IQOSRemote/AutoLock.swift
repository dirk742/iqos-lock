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
        unlockAttempts = 0
        rechecks = 0
        unlockAt = now.addingTimeInterval(Double(lockMinutesThisStick) * 60)
        scheduleUnlockNotification()
        updateLockActivity()
        startKeepAlive()
    }

    /// Applies a pending lock or a due unlock. Safe to call often.
    /// The lock window only ends when the IQOS confirms it is unlocked; until then every
    /// poll, battery message or reconnect tries again.
    func autoLockTick(enforce: Bool = false, event: Bool = false) async {
        guard state == .ready, !ticking else { return }
        ticking = true
        defer { ticking = false }
        guard let until = unlockAt else {
            // Just unlocked, and something changed (holder back in the charger, reconnect): check again.
            guard event, rechecks > 0 else { return }
            rechecks -= 1
            if await readLocked() != false, unlockAt == nil {
                info("Auto-lock: IQOS not free after the lock time, unlocking again")
                _ = try? await unlockDevice()
            }
            return
        }
        let now = Date()
        if now >= until {
            do {
                unlockAttempts += 1
                // Full cycle the first time; afterwards only if the IQOS says it is locked.
                let confirmed = try await unlockDevice(cycle: unlockAttempts == 1)
                guard unlockAt == until else { return }   // a new stick or a manual change came in between
                guard confirmed == true else {
                    info("Auto-lock: unlock not confirmed (attempt \(unlockAttempts)), will try again")
                    updateLockActivity()
                    return
                }
                unlockAt = nil
                pendingLockAt = nil
                unlockAttempts = 0
                rechecks = 3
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
    func poll(force: Bool = false, event: Bool = false) async {
        guard state == .ready else { return }
        if !force, Date().timeIntervalSince(lastPoll) < 15 {
            if event { await autoLockTick(event: true) }
            return
        }
        lastPoll = Date()
        if let f = try? await request(Cmd.telemetry) {
            let t = Parse.telemetry(f)
            if let c = t.count {
                puffCount = c
                checkStick(c)
                awardJokers()
            }
        }
        await autoLockTick(event: event)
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

    /// While a lock is running: a small read every 8 s. Its answer keeps waking the app in the
    /// background (iOS gives about 10 s each time), so the unlock can happen on time.
    /// Stops when the unlock is confirmed, or after 10 failed attempts (then only on events).
    func startKeepAlive() {
        keepAliveTask?.cancel()
        guard unlockAt != nil else { return }
        keepAliveTask = Task { [weak self] in
            while !Task.isCancelled, let m = self, m.unlockAt != nil, m.unlockAttempts < 10 {
                m.keepAliveRead()
                try? await Task.sleep(for: .seconds(8))
            }
        }
    }

    /// Emergency / manual: end the lock window and unlock now.
    func unlockNow() {
        unlockAt = nil
        pendingLockAt = nil
        unlockAttempts = 0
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
        content.body = "\(lockMinutesThisStick) minutes have passed. Still locked? Open IQOS Lock."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, until.timeIntervalSinceNow), repeats: false)
        let request = UNNotificationRequest(identifier: Self.unlockNotificationID, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    func cancelUnlockNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.unlockNotificationID])
    }
}
