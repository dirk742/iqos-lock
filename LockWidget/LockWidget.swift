//  LockWidget.swift
//  Widget extension: the IQOS Lock Live Activity (lock screen + Dynamic Island).
//  The segment bar empties by itself (system timer), also when the app is not running.

import ActivityKit
import SwiftUI
import WidgetKit

@main
struct LockWidgetBundle: WidgetBundle {
    var body: some Widget {
        LockLiveActivity()
        SavingsWidget()
    }
}

struct LockLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LockActivityAttributes.self) { context in
            LockScreenView(state: context.state)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .activityBackgroundTint(Color.black.opacity(0.8))
                .activitySystemActionForegroundColor(.teal)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: s.isLocked ? "lock.fill" : "lock.open.fill")
                        .foregroundStyle(.teal).font(.title2)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let r = s.range, s.isLocked {
                        Text(timerInterval: r, countsDown: true)
                            .monospacedDigit().font(.title2.weight(.semibold))
                            .multilineTextAlignment(.trailing).frame(maxWidth: 90)
                    } else {
                        Text(s.isUnlocking ? "open…" : "free").font(.title3.weight(.semibold)).foregroundStyle(.teal)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let r = s.range, s.isLocked {
                        SegmentBar(range: r, segments: s.minutes).frame(height: 12)
                    } else {
                        Text(freeLine(s)).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                Image(systemName: s.isLocked ? "lock.fill" : "lock.open.fill").foregroundStyle(.teal)
            } compactTrailing: {
                if let r = s.range, s.isLocked {
                    Text(timerInterval: r, countsDown: true)
                        .monospacedDigit().frame(maxWidth: 46)
                } else {
                    Text(s.isUnlocking ? "open…" : "free").foregroundStyle(.teal)
                }
            } minimal: {
                Image(systemName: s.isLocked ? "lock.fill" : "lock.open.fill").foregroundStyle(.teal)
            }
        }
    }
}

func freeLine(_ s: LockActivityAttributes.ContentState) -> String {
    if s.isUnlocking { return "Still locked? Open IQOS Lock." }
    var t = "Today: \(s.sticksToday) stick\(s.sticksToday == 1 ? "" : "s")"
    if let last = s.lastStick, Calendar.current.isDateInToday(last) {
        t += " · last at " + last.formatted(date: .omitted, time: .shortened)
    }
    if let saved = s.saved { t += " · saved " + saved }
    return t
}

struct LockScreenView: View {
    let state: LockActivityAttributes.ContentState
    var body: some View {
        if let r = state.range, state.isLocked {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "lock.fill").foregroundStyle(.teal)
                    Text("IQOS locked").font(.headline).foregroundStyle(.white)
                    Spacer()
                    Text(timerInterval: r, countsDown: true)
                        .monospacedDigit().font(.title2.weight(.semibold)).foregroundStyle(.white)
                        .multilineTextAlignment(.trailing).frame(maxWidth: 110)
                }
                SegmentBar(range: r, segments: state.minutes).frame(height: 14)
                Text("Free again at " + r.upperBound.formatted(date: .omitted, time: .shortened)
                     + " · today \(state.sticksToday) stick\(state.sticksToday == 1 ? "" : "s")"
                     + (state.saved.map { " · saved " + $0 } ?? ""))
                    .font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
        } else {
            HStack(spacing: 12) {
                Image(systemName: "lock.open.fill").font(.title2).foregroundStyle(.teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.isUnlocking ? "Time is up, unlocking…" : "IQOS free").font(.headline).foregroundStyle(.white)
                    Text(freeLine(state)).font(.footnote).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
            }
        }
    }
}

/// A row of segments (one per minute, max 60) that empties from right to left.
/// The system timer drives the bar; the mask cuts it into segments.
struct SegmentBar: View {
    let range: ClosedRange<Date>
    let segments: Int
    var body: some View {
        let n = min(max(segments, 1), 60)
        ProgressView(timerInterval: range, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
            .progressViewStyle(.linear)
            .tint(.teal)
            .scaleEffect(x: 1, y: 6, anchor: .center)
            .frame(maxHeight: .infinity)
            .clipped()
            .mask {
                HStack(spacing: n > 40 ? 1.5 : 2.5) {
                    ForEach(0..<n, id: \.self) { _ in RoundedRectangle(cornerRadius: 1.5) }
                }
            }
    }
}
