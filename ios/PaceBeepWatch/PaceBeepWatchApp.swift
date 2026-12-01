import HealthKit
import SwiftUI
import WatchKit

@main
struct PaceBeepWatchApp: App {
    @WKApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup { WatchView(session: .shared) }
    }
}

/// The phone starts a run with `startWatchApp(with:)`: watchOS launches this app and hands it the
/// configuration here.
final class AppDelegate: NSObject, WKApplicationDelegate {
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        WatchSession.shared.start(workoutConfiguration)
    }
}

struct WatchView: View {
    var session: WatchSession
    /// 0, a swipe to the right: Pause and End. 1: the segment. 2, a swipe to the left: details.
    @State private var page = Self.firstPage

    private static var firstPage: Int {
        #if DEBUG
        // Screenshots in the simulator, where nothing swipes: `-demoPage 0|2`.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-demoPage"), i + 1 < args.count, let n = Int(args[i + 1]) { return n }
        #endif
        return 1
    }

    var body: some View {
        if session.running {
            TabView(selection: $page) {
                Controls(session: session).tag(0)
                Main(session: session).tag(1)
                Details(session: session).tag(2)
            }
        } else if let finished = session.finished {
            Complete(seconds: finished)
        } else {
            Idle()
        }
    }
}

// MARK: The segment

/// Ink, a phase banner, and the time left as the one big thing; heart rate and what's next below.
/// Page-1 type has fixed sizes: Dynamic Type would push the clock off the screen.
struct Main: View {
    var session: WatchSession
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        Group {
            if let phase = session.phase {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    if phase.pausedAt == nil, let end = phase.end, context.date > end.addingTimeInterval(2) {
                        Notice(symbol: "arrow.triangle.2.circlepath", title: "Syncing…", line: "Waiting for iPhone")
                    } else if phase.end == nil {
                        untimed(phase)
                    } else {
                        timed(phase, at: context.date)
                    }
                }
            } else {
                Notice(symbol: "iphone.radiowaves.left.and.right", title: "Waiting for iPhone", line: "The workout shows here once it starts")
            }
        }
        .ink()
    }

    private func timed(_ phase: WatchPhase, at now: Date) -> some View {
        let paused = phase.pausedAt != nil
        return VStack(spacing: 0) {
            Banner(phase: phase)
            Spacer(minLength: 0)
            Countdown(phase: phase).font(.display(74, .compressed)).foregroundStyle(Theme.paper)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(paused ? "LEFT · PAUSED" : "LEFT").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.secondary)
            Spacer(minLength: 4)
            if paused {
                Big(label: "Resume", fill: Theme.paper, text: Theme.ink, busy: session.pending) { session.pause(false) }
            } else {
                Heart(bpm: session.heartRate).opacity(dim ? 0.6 : 1)
                Text("NEXT \(phase.next.uppercased())").font(.system(size: 16, weight: .semibold).width(.condensed))
                    .foregroundStyle(dim ? Ink.secondary : Theme.paper).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(phase, at: now))
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityRespondsToUserInteraction(true)
    }

    /// A set waiting for Done, or Ready before a run: no clock, the plan and one big button.
    private func untimed(_ phase: WatchPhase) -> some View {
        let lines = phase.detail.components(separatedBy: " · ")
        return VStack(spacing: 4) {
            Banner(phase: phase)
            Spacer(minLength: 0)
            if phase.kind == "set", lines.count > 1 {
                Text(lines[0].uppercased()).font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.secondary)
                Text(lines.dropFirst().joined(separator: " · ")).font(.display(34)).lineLimit(1).minimumScaleFactor(0.5)
            } else {
                Text(phase.detail).font(.display(24)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
            if let label = phase.button {
                Big(label: label, fill: Theme.signal, text: Theme.ink, busy: session.pending) { session.next() }
                    .accessibilityLabel(label == "Done" ? "Complete set" : label)
            }
        }
        .foregroundStyle(Theme.paper)
    }

    private func spoken(_ phase: WatchPhase, at now: Date) -> String {
        let left = Int(max(0, (phase.end ?? now).timeIntervalSince(phase.pausedAt ?? now)).rounded())
        let time = left >= 60 ? "\(left / 60) minutes \(left % 60) seconds left" : "\(left) seconds left"
        let heart = session.heartRate.map { ". Heart rate \(Int($0))" } ?? ""
        return [phase.name, phase.rep.map { "\($0.replacingOccurrences(of: "/", with: " of "))" }].compactMap { $0 }.joined(separator: " ")
            + (phase.pausedAt == nil ? ". " : ", paused. ") + time + heart
    }
}

/// Phase, filled: Signal with Ink to run or lift, Rest with Paper to rest. Outlined on Ink for
/// warm-up, cool-down, ready and paused, and for everything while the wrist is down.
struct Banner: View {
    let phase: WatchPhase
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        let paused = phase.pausedAt != nil
        let fill = dim || paused ? nil : Self.fill(phase.kind)
        let text = fill == Theme.signal ? Theme.ink : fill == nil ? outline : Theme.paper
        HStack(spacing: 6) {
            PhaseIcon(kind: phase.kind, color: text).scaleEffect(0.8).frame(width: 16, height: 16)
            Text((paused ? "Paused" : phase.name).uppercased()).font(.display(20)).lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 4)
            if let rep = phase.rep { Text(rep).font(.system(size: 17, weight: .bold)).monospacedDigit() }
        }
        .foregroundStyle(text)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 36, maxHeight: 36)
        .background {
            if let fill { RoundedRectangle(cornerRadius: 8).fill(fill) }
            else { RoundedRectangle(cornerRadius: 8).strokeBorder(text, lineWidth: 2) }
        }
        .accessibilityElement(children: .combine)
    }

    private static func fill(_ kind: String) -> Color? {
        switch kind {
        case "work", "set": Theme.signal
        case "rest": Theme.rest
        default: nil
        }
    }

    /// On Ink with the wrist down, the phase keeps its hue in a light enough tone.
    private var outline: Color {
        guard dim, phase.pausedAt == nil else { return Theme.paper }
        return switch phase.kind {
        case "work", "set": Theme.signalOnDark
        case "rest": Color(hex: 0x8FB0FF)
        default: Theme.paper
        }
    }
}

/// Ticks from the phone's dates by itself; frozen while paused.
struct Countdown: View {
    let phase: WatchPhase
    var body: some View {
        Group {
            if let end = phase.end {
                Text(timerInterval: phase.start...end, pauseTime: phase.pausedAt, countsDown: true, showsHours: false)
            } else {
                Text(timerInterval: phase.start...phase.start.addingTimeInterval(3599), countsDown: false, showsHours: false)
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.center)
    }
}

// MARK: Details and controls

/// The second questions, a swipe to the left: target, distance, time so far, what comes next.
/// Here Dynamic Type may grow the text: it scrolls.
struct Details: View {
    var session: WatchSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let phase = session.phase {
                    HStack {
                        Text(([phase.name] + [phase.rep].compactMap { $0 }).joined(separator: " ").uppercased())
                        Spacer()
                        Countdown(phase: phase)
                    }
                    .font(.headline.weight(.bold))
                    if phase.kind == "work", let target = phase.detail.components(separatedBy: " · ").first, target.contains("/km") {
                        Field(label: "Target pace", value: target)
                    }
                }
                Field(label: session.phase.map { $0.kind == "work" && !$0.detail.contains("/km") } == true ? "Distance (estimated indoors)" : "Distance",
                      value: session.distance.map { String(format: "%.2f km", $0 / 1000) } ?? "—")
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Field(label: "Workout time", value: clock(session.elapsed(at: context.date)))
                }
                if let phase = session.phase {
                    let coming = phase.parts.dropFirst(phase.index + 1).prefix(3)
                    if !coming.isEmpty {
                        Text("COMING UP").font(.caption2.weight(.semibold)).foregroundStyle(Ink.secondary)
                        ForEach(Array(coming.enumerated()), id: \.offset) { _, part in
                            HStack {
                                Circle().fill(Theme.planColor(part.kind, onDark: true)).frame(width: 8, height: 8)
                                Text(Self.name(part.kind))
                                Spacer()
                                Text(clock(TimeInterval(part.seconds))).monospacedDigit()
                            }
                            .font(.body.weight(.semibold))
                        }
                    }
                }
            }
            .foregroundStyle(Theme.paper)
            .padding(.horizontal, 4)
        }
        .ink()
    }

    private static func name(_ kind: String) -> String {
        switch kind {
        case "work": "Run"
        case "rest": "Rest"
        case "warmup": "Warm-up"
        case "cooldown": "Cool-down"
        case "set": "Set"
        default: "Ready"
        }
    }
}

struct Field: View {
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(Ink.secondary)
            Text(value).font(.title3.weight(.bold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// A swipe to the right: Pause or Resume, Skip when the phone offers it, End with a confirmation.
struct Controls: View {
    var session: WatchSession
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 8) {
            if let phase = session.phase {
                let paused = phase.pausedAt != nil
                Big(label: paused ? "Resume" : "Pause", fill: Theme.paper, text: Theme.ink, busy: session.pending) { session.pause(!paused) }
                if phase.button == "Skip" {
                    Big(label: "Skip", fill: Color(hex: 0x2A2C31), text: Theme.paper, busy: session.pending) { session.next() }
                }
            }
            Big(label: session.stopping ? "Ending…" : "End workout", fill: Theme.bad, text: .white, busy: session.stopping) { confirm = true }
        }
        .padding(.horizontal, 4)
        .ink()
        .confirmationDialog("End this workout?", isPresented: $confirm) {
            Button("End workout", role: .destructive) { session.stopTapped() }
            Button("Keep going", role: .cancel) {}
        }
    }
}

// MARK: Before and after

struct Notice: View {
    let symbol: String
    let title: String
    let line: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 30, weight: .semibold))
            Text(title.uppercased()).font(.display(19)).multilineTextAlignment(.center)
            Text(line).font(.footnote).multilineTextAlignment(.center).foregroundStyle(Ink.secondary)
        }
        .foregroundStyle(Theme.paper)
        .accessibilityElement(children: .combine)
    }
}

struct Complete: View {
    let seconds: TimeInterval
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 34)).foregroundStyle(Color(hex: 0x5DCAA5))
            Text("WORKOUT COMPLETE").font(.display(18))
            Text(clock(seconds)).font(.display(44, .compressed)).monospacedDigit()
            Text("Saved in Health").font(.footnote).foregroundStyle(Ink.secondary)
        }
        .foregroundStyle(Theme.paper)
        .ink()
        .accessibilityElement(children: .combine)
    }
}

struct Idle: View {
    var body: some View {
        VStack(spacing: 10) {
            BrandMark(size: 44)
            Text("PaceBeep").font(.display(22))
            Text("Start a workout on your iPhone. It shows here as you run.")
                .font(.system(size: 14)).multilineTextAlignment(.center).foregroundStyle(Ink.secondary)
        }
        .foregroundStyle(Theme.paper)
    }
}

// MARK: Pieces

struct Heart: View {
    var bpm: Double?
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "heart.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.signalOnDark)
            Text(bpm.map { "\(Int($0))" } ?? "--").font(.system(size: 28, weight: .bold)).monospacedDigit()
            Text("bpm").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.secondary)
        }
        .foregroundStyle(Theme.paper)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bpm.map { "Heart rate \(Int($0))" } ?? "Heart rate not yet measured")
    }
}

/// A 48 pt button; while the phone hasn't answered it says so and takes no second tap.
struct Big: View {
    let label: String
    let fill: Color
    let text: Color
    var busy = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(busy ? "Sending…" : label).font(.system(size: 17, weight: .heavy))
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(text).background(fill, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(label)
    }
}

enum Ink {
    /// Secondary text on Ink: 8:1, unlike Muted (2.9:1).
    static let secondary = Color(hex: 0xA6A8AD)
}

extension View {
    func ink() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.ink.ignoresSafeArea())
    }
}

private func clock(_ t: TimeInterval) -> String {
    let s = Int(t)
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}
