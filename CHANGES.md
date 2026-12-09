# IQOS Lock (modified version of IQOS Remote)

Based on https://github.com/Youkou970701/iqos-remote (GPL-3.0). Changes in this fork:

- Auto-lock: when the stick counter (0x8E) goes up, the device is locked after a
  short delay and unlocked again when the lock time (default 30 min) has passed.
  A local notification announces the end of the lock time.
- Background Bluetooth (bluetooth-central) and state restoration.
- English user interface; app name "IQOS Lock".
- GitHub Actions workflow that builds an unsigned IPA.

License: GPL-3.0, same as the original (see LICENSE).
