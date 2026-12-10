# IQOS Lock: one stick, then wait

An iPhone app that helps you smoke less with an **IQOS ILUMA**. When you finish a stick, the app **locks your IQOS over Bluetooth**. It stays locked for a set time, and **that time grows by 1 minute every day**.

No willpower needed: the device itself says "not yet".

> Fork of [IQOS Remote](https://github.com/Youkou970701/iqos-remote) by Youkou970701 (GPL-3.0). All the Bluetooth protocol work is theirs. This fork adds the auto-lock, the daily growth and the statistics.
> Original docs: [English](README.en.md) · [中文](README.zh.md) · [日本語](README.ja.md)

## How it works

1. The IQOS counts every finished stick. The app reads that counter.
2. When the counter goes up, the app locks the IQOS right away (you can set a delay of 0 to 10 min).
3. The lock lasts **30 minutes** on day 1, **31** on day 2, and so on, up to a maximum you choose (60 min by default).
4. When the time is up, you get a notification. Open the app and the IQOS unlocks.

Everything is adjustable in **Settings**: today's lock time, the daily +1 minute (on/off), the maximum, and the delay.

## Statistics

The **Stats** tab shows:

- sticks today and yesterday, and the 7-day average
- the average time between sticks
- your last stick and today's lock time
- a 14-day bar chart, plus the list of today's sticks

Every evening (21:00 by default) you get a notification with your day, e.g. "6 sticks · yesterday 8 · 7-day average 7.4".

All data stays on your phone. There is no account, no internet and no tracking.

## Also included (from IQOS Remote)

Battery levels, Find my IQOS (vibrate), manual lock/unlock, LED brightness, FlexBattery/FlexPuff, AutoStart, SmartGesture, vibration alerts, and a debug tab. The UI is in English.

## Install

The app isn't on the App Store, so you sign it yourself with a free Apple ID.

1. Download `IQOSLock.ipa` from [Releases](../../releases). You can also build it yourself: every push runs the GitHub Actions workflow, which produces an unsigned IPA.
2. Sideload the IPA with [iloader](https://github.com/nab138/iloader) or [Sideloadly](https://sideloadly.io) (Windows or Mac).
3. On the iPhone, turn on **Developer Mode** (Settings → Privacy & Security). Then trust or verify the app under Settings → General → VPN & Device Management.
4. Open the app, allow Bluetooth and notifications, open the IQOS charger lid, and connect on the Device tab.

A free Apple ID signature **expires after 7 days**, so you need to re-install it weekly. Your settings and statistics are kept.

Tested on an **ILUMA i PRIME** with iOS 17 or later. Other ILUMA models should work (see the original docs).

## Disclaimer

This is an unofficial project, not affiliated with Philip Morris International. IQOS and ILUMA are their trademarks. The protocol is community reverse-engineered, so **use at your own risk**. It is meant only for adult IQOS users who want to cut down. The best stick is still the one you don't smoke.

## Credits

Huge thanks to **[Youkou970701](https://github.com/Youkou970701)**, who reverse-engineered the IQOS ILUMA Bluetooth protocol and built [IQOS Remote](https://github.com/Youkou970701/iqos-remote), the first native iPhone app for it. Without that work, this app would not exist. If you like this app, go and star the original. 谢谢!

## License

GPL-3.0, the same as the original. See [LICENSE](LICENSE) and [CHANGES.md](CHANGES.md).
