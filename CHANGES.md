# IQOS Lock (modified version of IQOS Remote)

Based on https://github.com/Youkou970701/iqos-remote (GPL-3.0). Changes in this fork:

- Auto-lock: when the stick counter (0x8E) goes up, the device is locked after a
  short delay and unlocked again when the lock time (default 30 min) has passed.
  A local notification announces the end of the lock time.
- Background Bluetooth (bluetooth-central) and state restoration.
- English user interface; app name "IQOS Lock".
- Lock right after the stick (delay 0 by default, adjustable 0-10 min).
- Daily growth: the lock time grows by 1 minute per day, from the first launch, up to a maximum (default 60 min).
- Statistics: Stats tab (today, yesterday, 7-day average, average gap, 14-day chart) and a daily summary notification.
- Lock-screen countdown (Live Activity + Dynamic Island): a bar of segments, one per minute, that empties until the IQOS is free (v0.5).
- Reliable unlock: after unlocking, the app reads the lock state back; if the IQOS still reports locked (or gives no answer) it does lock + unlock again, up to 2 times (v0.6).
- Unlock always does unlock + lock + unlock (the lock-state answer turned out unreliable); answer only logged (v0.7).
- Money saved compared with the old habit (sticks per day and pack price adjustable), in the Stats tab, on the lock screen and in a home-screen widget (v0.8).
- Jokers: a day below the 7-day average earns one joker, which halves one lock time (max 2 saved) (v0.8).
- Statistics backup: automatic copy in the keychain, plus save to / restore from a file (v0.8).
- The lock only ends when the IQOS confirms it is unlocked; otherwise the app keeps trying, also when the holder
  goes back in the charger or the IQOS reconnects. Background time for the unlock, small reads that keep the app
  awake during a lock, "unlocking" shown until confirmed, event log kept across restarts (v0.9).
- GitHub Actions workflow that builds an unsigned IPA.
- New README.md for this fork; the original Chinese README moved to README.zh.md.

License: GPL-3.0, same as the original (see LICENSE).
