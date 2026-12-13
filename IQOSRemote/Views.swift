//  Views.swift

import SwiftUI

@main
struct IQOSRemoteApp: App {
    @State private var manager = IQOSManager()
    var body: some Scene {
        WindowGroup {
            RootView().environment(manager)
        }
    }
}

struct RootView: View {
    @Environment(IQOSManager.self) private var m
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        TabView {
            DeviceView().tabItem { Label("Device", systemImage: "dot.radiowaves.left.and.right") }
            StatsView().tabItem { Label("Stats", systemImage: "chart.bar") }
            SettingsView().tabItem { Label("Settings", systemImage: "slider.horizontal.3") }
            DebugView().tabItem { Label("Debug", systemImage: "terminal") }
        }
        .tint(.teal)
        .task { m.requestNotificationPermission() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                m.persistStats()
                m.syncLockActivity()
                Task { await m.poll(force: true) }
            }
        }
    }
}

// MARK: - Auto-lock card

struct AutoLockCard: View {
    @Environment(IQOSManager.self) private var m

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let now = ctx.date
            VStack(alignment: .leading, spacing: 8) {
                if !m.autoLockEnabled {
                    Label("Auto-lock is off", systemImage: "lock.open").font(.headline)
                    Text("Turn it on in Settings.").foregroundStyle(.secondary)
                } else if let until = m.unlockAt, until > now {
                    if let lockAt = m.pendingLockAt, lockAt > now {
                        Label("Stick detected", systemImage: "flame").font(.headline)
                        Text("Enjoy it. The IQOS locks at \(lockAt.formatted(date: .omitted, time: .shortened)).")
                            .foregroundStyle(.secondary)
                    } else {
                        Label("Locked", systemImage: "lock.fill").font(.headline).foregroundStyle(.orange)
                    }
                    Text("Free again in \(Self.mmss(until.timeIntervalSince(now)))")
                        .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                    Text("at \(until.formatted(date: .omitted, time: .shortened))").foregroundStyle(.secondary)
                } else if m.unlockAt != nil {
                    Label("Time is up", systemImage: "lock.open.fill").font(.headline).foregroundStyle(.green)
                    Text(m.state == .ready ? "Unlocking…" : "Open the IQOS lid so the app can unlock it.")
                        .foregroundStyle(.secondary)
                } else {
                    Label("Ready", systemImage: "checkmark.circle").font(.headline).foregroundStyle(.green)
                    Text("After your next stick the IQOS locks for \(m.lockMinutesOn(now)) minutes.")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    static func mmss(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded(.up)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Device tab

struct DeviceView: View {
    @Environment(IQOSManager.self) private var m

    var body: some View {
        NavigationStack {
            List {
                Section { StatusHeader() }
                Section("Auto-lock") {
                    AutoLockCard()
                    JokerRow()
                }

                if m.state == .ready {
                    Section("Battery & stats") {
                        StatRow(icon: "battery.75percent", title: "Charger battery", value: m.chargerBattery.map { "\($0)%" })
                        if m.model.hasHolder {
                            StatRow(icon: "battery.100percent", title: "Holder battery", value: m.holderBattery.map { "\($0)%" })
                        }
                        StatRow(icon: "bolt", title: "Charger voltage", value: m.chargerVoltage.map { String(format: "%.3f V", $0) })
                        StatRow(icon: "number", title: "Total sticks", value: m.puffCount.map { "\($0)" })
                    }

                    Section {
                        ForEach(Array(m.counters.enumerated()), id: \.offset) { _, c in
                            StatRow(icon: "tag", title: String(format: "Counter 0x%02X", c.tag), value: "\(c.value)")
                        }
                    } header: { Text("Raw counters (experimental)") }
                      footer: { Text("0x8E = total sticks (+1 per heated stick, also unfinished ones). Others unknown. Pull down to refresh.") }

                    Section("Quick actions") {
                        Button {
                            m.vibrating ? m.stopFind() : m.findDevice()
                        } label: {
                            Label(m.vibrating ? "Stop vibrating" : "Find my IQOS (vibrate 10 s)",
                                  systemImage: m.vibrating ? "stop.circle.fill" : "iphone.radiowaves.left.and.right")
                        }
                        HStack {
                            Button { m.setLocked(true) } label: { Label("Lock", systemImage: "lock.fill") }
                                .buttonStyle(.bordered)
                            Button { m.unlockNow() } label: { Label("Unlock", systemImage: "lock.open.fill") }
                                .buttonStyle(.bordered)
                            Spacer()
                            Text(m.locked.map { $0 ? "Locked" : "Unlocked" } ?? "")
                                .foregroundStyle(.secondary).font(.footnote)
                        }
                    }

                    Section("Device info") {
                        InfoRow("Model", m.model.rawValue)
                        InfoRow("Model No.", m.modelNumber)
                        InfoRow("Serial number", m.serialNumber)
                        InfoRow("Stick firmware", m.stickFirmware)
                        InfoRow("Stick product", m.stickProduct)
                        if m.model.hasHolder {
                            InfoRow("Charger firmware", m.holderFirmware)
                            InfoRow("Charger product", m.holderProduct)
                        }
                        InfoRow("Software version", m.softwareRevision)
                    }
                }

                if m.state == .scanning || !m.found.isEmpty, m.state != .ready {
                    Section("Nearby devices") {
                        if m.found.isEmpty {
                            HStack { ProgressView(); Text("Searching… open the lid (pairing: hold button 4 s)").foregroundStyle(.secondary) }
                        }
                        ForEach(m.found) { d in
                            Button { m.connect(d.peripheral) } label: {
                                HStack {
                                    Text(d.name)
                                    Spacer()
                                    Text("\(d.rssi) dBm").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("IQOS Lock")
            .refreshable { if m.state == .ready { await m.refreshAll() } }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if m.busy { ProgressView() }
                }
            }
        }
    }
}

struct StatusHeader: View {
    @Environment(IQOSManager.self) private var m

    var statusText: String {
        switch m.state {
        case .bluetoothOff: "Bluetooth is off"
        case .idle: m.savedID != nil && m.autoReconnect ? "Waiting for your IQOS… (open the lid)" : "Not connected"
        case .scanning: "Searching…"
        case .connecting: "Connecting to \(m.deviceName ?? "")…"
        case .discovering: "Reading device…"
        case .ready: "Connected"
        }
    }

    var color: Color {
        switch m.state {
        case .ready: .green
        case .connecting, .discovering, .scanning: .orange
        default: .gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Circle().fill(color).frame(width: 10, height: 10)
                VStack(alignment: .leading) {
                    Text(m.deviceName ?? "IQOS").font(.headline)
                    Text(statusText).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if let b = m.chargerBattery, m.state == .ready {
                    Text("\(b)%").font(.title2.monospacedDigit().bold())
                }
            }
            HStack {
                switch m.state {
                case .ready, .connecting, .discovering:
                    Button("Disconnect", role: .destructive) { m.disconnect() }.buttonStyle(.bordered)
                    if m.state == .ready {
                        Button("Refresh") { Task { await m.refreshAll() } }.buttonStyle(.bordered)
                    }
                case .scanning:
                    Button("Stop search") { m.stopScan() }.buttonStyle(.bordered)
                default:
                    Button("Search IQOS") { m.startScan() }.buttonStyle(.borderedProminent)
                        .disabled(m.state == .bluetoothOff)
                }
                Spacer()
                if m.savedID != nil, m.state != .ready {
                    Button("Forget device") { m.forget() }.font(.footnote)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct StatRow: View {
    let icon: String, title: String, value: String?
    var body: some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            Text(value ?? "--").monospacedDigit().foregroundStyle(.secondary)
        }
    }
}

struct InfoRow: View {
    let title: String, value: String?
    init(_ t: String, _ v: String?) { title = t; value = v }
    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value?.isEmpty == false ? value! : "--").foregroundStyle(.secondary).textSelection(.enabled)
        }
    }
}

// MARK: - Settings tab

struct SettingsView: View {
    @Environment(IQOSManager.self) private var m

    private func binding(_ get: @escaping () -> Bool?, _ set: @escaping (Bool) -> Void) -> Binding<Bool> {
        Binding(get: { get() ?? false }, set: set)
    }

    var body: some View {
        @Bindable var mb = m
        NavigationStack {
            Form {
                Section {
                    Toggle("Auto-lock after each stick", isOn: $mb.autoLockEnabled)
                    Stepper("Lock time today: \(m.lockMinutesOn(Date())) min",
                            value: Binding(get: { m.lockMinutesOn(Date()) }, set: { m.setTodayLockMinutes($0) }),
                            in: 1...180)
                    Toggle("Add 1 minute every day", isOn: $mb.growDaily)
                    if m.growDaily {
                        Stepper("Up to: \(m.growMax) min", value: $mb.growMax, in: 5...180, step: 5)
                    }
                    Stepper("Lock starts: \(m.lockDelayMinutes) min after the stick", value: $mb.lockDelayMinutes, in: 0...10)
                    Toggle("Countdown on lock screen", isOn: $mb.liveActivityEnabled)
                    if m.unlockAt != nil {
                        Button("Unlock now (end this lock)", role: .destructive) { m.unlockNow() }
                    }
                } header: { Text("Auto-lock") }
                  footer: { Text("The stick is counted when you finish it; the lock time counts from then. With \"Add 1 minute every day\" the lock time grows by 1 minute each day until the maximum. When the time is up you get a notification; open the app to unlock. \"Countdown on lock screen\" shows a bar of segments (one per minute) that empties until the IQOS is free; it appears after you open the app once.") }

                Section {
                    Stepper("Before: \(m.baseline) sticks a day", value: $mb.baseline, in: 1...60)
                    Stepper("Pack of 20: \(SavingsData.euro(m.packPrice))", value: $mb.packPrice, in: 0.5...20, step: 0.1)
                    Toggle("Jokers", isOn: $mb.jokersEnabled)
                } header: { Text("Savings and jokers") }
                  footer: { Text("A day below your 7-day average earns 1 joker for the next day (2 at most). A joker halves one lock time. Jokers start after 3 full days of counting.") }

                BackupSection()

                if m.state != .ready {
                    Section { Text("Connect your IQOS on the Device tab first").foregroundStyle(.secondary) }
                } else {
                    Section {
                        Picker("LED brightness", selection: binding({ m.brightnessHigh }) { m.setBrightness(high: $0) }) {
                            Text("High").tag(true)
                            Text("Soft").tag(false)
                        }
                        .pickerStyle(.segmented)
                    } header: { Text("LED brightness") }

                    if m.model.supportsFlex {
                        Section {
                            Picker("FlexBattery", selection: binding({ m.flexBatteryEco }) { m.setFlexBattery(eco: $0) }) {
                                Text("Performance").tag(false)
                                Text("ECO").tag(true)
                            }
                            .pickerStyle(.segmented)
                            Toggle("Pause Mode", isOn: binding({ m.pauseMode }) { m.setPauseMode($0) })
                            Toggle("FlexPuff (extra puffs)", isOn: binding({ m.flexPuff }) { m.setFlexPuff($0) })
                        } header: { Text("FlexBattery / FlexPuff") }
                          footer: { Text("Performance: back-to-back use. ECO: longer battery life.") }
                    }

                    Section {
                        if m.model.supportsAutoStart {
                            Toggle("AutoStart (heat when stick inserted)", isOn: binding({ m.autoStart }) { m.setAutoStart($0) })
                        }
                        if m.model.supportsSmartGesture {
                            Toggle("SmartGesture (wake by lifting)", isOn: binding({ m.smartGesture }) { m.setSmartGesture($0) })
                        }
                    } header: { Text("Features") }
                      footer: { Text("SmartGesture cannot be read back; the switch shows the last value this app wrote.") }

                    VibrationSection()
                }

                Section("Connection") {
                    Toggle("Auto-connect / reconnect", isOn: $mb.autoReconnect)
                }
            }
            .navigationTitle("Settings")
        }
    }
}

struct VibrationSection: View {
    @Environment(IQOSManager.self) private var m

    private func toggle(_ title: String, _ kp: WritableKeyPath<VibrationSettings, Bool>) -> some View {
        Toggle(title, isOn: Binding(
            get: { m.vibration?[keyPath: kp] ?? false },
            set: { new in
                var v = m.vibration ?? VibrationSettings()
                v[keyPath: kp] = new
                m.setVibration(v)
            }))
    }

    var body: some View {
        Section {
            if m.vibration == nil {
                Text("Vibration settings not read").foregroundStyle(.secondary)
            }
            toggle("Heating starts", \.heatingStart)
            toggle("Ready to use", \.startingToUse)
            toggle("Almost finished", \.puffEnd)
            toggle("Stopped by hand", \.manuallyTerminated)
            if m.model.supportsChargeStartVibration {
                Toggle("Charging starts", isOn: Binding(
                    get: { m.vibration?.chargeStart ?? false },
                    set: { new in
                        var v = m.vibration ?? VibrationSettings()
                        v.chargeStart = new
                        m.setVibration(v)
                    }))
            }
        } header: { Text("Vibration alerts") }
          footer: { Text("Read back from the device after each change.") }
    }
}

// MARK: - Debug tab

struct DebugView: View {
    @Environment(IQOSManager.self) private var m
    @State private var hex = ""

    var body: some View {
        @Bindable var mb = m
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    List(m.log) { l in
                        Text(l.text)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(color(l.kind))
                            .listRowInsets(EdgeInsets(top: 2, leading: 12, bottom: 2, trailing: 12))
                            .id(l.id)
                    }
                    .listStyle(.plain)
                    .onChange(of: m.log.count) {
                        if let last = m.log.last { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
                Divider()
                HStack {
                    TextField("Hex, e.g. 00 C0 02 23 C3", text: $hex)
                        .font(.system(.body, design: .monospaced))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    Button("Send") { m.sendRaw(hex) }
                        .buttonStyle(.borderedProminent)
                        .disabled(m.state != .ready || hex.isEmpty)
                }
                .padding()
            }
            .navigationTitle("Debug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Toggle("All devices", isOn: $mb.showAllDevices).toggleStyle(.button).font(.footnote)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    ShareLink(item: m.logText) { Image(systemName: "square.and.arrow.up") }
                    Button { m.log.removeAll() } label: { Image(systemName: "trash") }
                }
            }
        }
    }

    func color(_ k: LogLine.Kind) -> Color {
        switch k {
        case .tx: .blue
        case .rx: .green
        case .info: .secondary
        case .error: .red
        }
    }
}
