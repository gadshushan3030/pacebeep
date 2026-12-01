import HealthKit
import Observation
import WatchKit

/// The workout on the wrist: an `HKWorkoutSession` the phone started, measuring heart rate (and
/// distance outdoors) until the phone says it ended. The phone keeps the segments and the beeps,
/// and shows each segment here; at the end this sends it the heart-rate readings with their times,
/// and the phone works out each interval's average and max from its own segment times.
///
/// The session is mirrored to the phone (HealthKit's own link, which works with the phone locked),
/// and the two talk over it with small JSON dictionaries:
/// - to the phone: `stop` (Stop tapped here), `next` = segment index (Done, Skip or Ready tapped
///   here), `stats` (after the end, before the session closes)
/// - from the phone: `phase` (a WatchPhase: the segment to show), `end` = true to save the
///   workout, false to drop it (a run under 5 minutes)
@Observable
final class WatchSession: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    static let shared = WatchSession()

    private(set) var running = false
    private(set) var stopping = false
    private(set) var heartRate: Double?
    /// The segment the phone is in; nil until its first message (the screen then says so).
    private(set) var phase: WatchPhase?
    /// Meters so far (GPS outdoors, estimated indoors).
    private(set) var distance: Double?
    /// Set when a kept workout ends: its length, for the "Workout complete" screen.
    private(set) var finished: TimeInterval?
    /// Pause, Resume, Done, Ready or Skip was sent and the phone hasn't shown the result yet.
    private(set) var pending = false

    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var keep = true
    /// Heart-rate readings: seconds since 1970, and bpm.
    @ObservationIgnored private var times: [Int] = []
    @ObservationIgnored private var bpms: [Int] = []
    /// The one tap 3 s before a timed part ends.
    @ObservationIgnored private var warning: Task<Void, Never>?

    private static let bpm = HKUnit.count().unitDivided(by: .minute())
    private static let heartRateType = HKQuantityType(.heartRate)
    private static let distanceType = HKQuantityType(.distanceWalkingRunning)

    func elapsed(at date: Date) -> TimeInterval {
        #if DEBUG
        if let demoStart { return date.timeIntervalSince(demoStart) }
        #endif
        return builder?.elapsedTime(at: date) ?? 0
    }

    #if DEBUG
    /// App Store screenshots in the simulator, which has no heart rate: launch with
    /// `-demoRun <elapsed seconds> <bpm>` to show a run in progress, and add
    /// `-demoPhase work|rest|set|warmup` to show a segment as the phone would send it.
    @ObservationIgnored private var demoStart: Date?

    override init() {
        super.init()
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-demoRun"), i + 2 < args.count,
           let elapsed = Double(args[i + 1]), let bpm = Double(args[i + 2]) {
            demoStart = Date(timeIntervalSinceNow: -elapsed)
            heartRate = bpm
            running = true
        }
        if let i = args.firstIndex(of: "-demoPhase"), i + 1 < args.count {
            let parts = ([("warmup", 300)] + (0..<6).flatMap { _ in [("work", 120), ("rest", 60)] } + [("cooldown", 300)]).map { Strip.Part(kind: $0.0, seconds: $0.1) }
            let now = Date()
            distance = 3420
            phase = switch args[i + 1] {
            case "rest": WatchPhase(title: "Rest", name: "Rest", rep: "4/6", next: "run 5/6 · 2:00", detail: "Next: run 5 of 6 · 2:00", kind: "rest", index: 8, start: now - 18, end: now + 42, button: "Skip", parts: parts)
            case "set": WatchPhase(title: "Squat", name: "Squat", next: "rest · 1:30", detail: "Set 2 of 4 · 10 × 50 kg", kind: "set", index: 3, start: now - 31, button: "Done", parts: parts)
            case "warmup": WatchPhase(title: "Warm-up", name: "Warm-up", next: "run 1/6 · 2:00", detail: "Next: run 1 of 6 · 2:00", kind: "warmup", index: 0, start: now - 95, end: now + 205, parts: parts)
            case "paused": WatchPhase(title: "Run 4 of 6", name: "Run", rep: "4/6", next: "rest · 1:00", detail: "6:00 /km · 10 km/h", kind: "work", index: 7, start: now - 18, end: now + 102, pausedAt: now, parts: parts)
            case "ready": WatchPhase(title: "Ready", name: "Ready", next: "run · 20:00", detail: "Next: the run", kind: "ready", index: 9, start: now - 12, button: "Ready", parts: parts)
            case "waiting": nil
            default: WatchPhase(title: "Run 4 of 6", name: "Run", rep: "4/6", next: "rest · 1:00", detail: "6:00 /km · 10 km/h", kind: "work", index: 7, start: now - 18, end: now + 102, parts: parts)
            }
            if args[i + 1] == "done" { running = false; finished = 1931 }
        }
    }
    #endif

    /// Done, Skip or Ready for the segment on screen: the phone moves on, then shows the next one.
    /// The next segment's tap is the acknowledgement; a send that fails taps `retry` and stays.
    func next() {
        guard let phase, !pending else { return }
        request(["next": phase.index])
    }

    /// Pause or Resume the run on the phone.
    func pause(_ paused: Bool) {
        guard phase != nil, !pending else { return }
        request(["pause": paused])
    }

    private func request(_ message: [String: Any]) {
        pending = true
        Task { @MainActor in
            if await !send(message) {
                pending = false
                WKInterfaceDevice.current().play(.retry)
            }
        }
    }

    /// Each segment once (the phone resends every 10 s): up to run, down to rest, start for a part
    /// that waits, stop and start on pause and resume. One click 3 s before a timed part of 10 s or
    /// more ends.
    private func show(_ p: WatchPhase) {
        let old = phase
        pending = false
        phase = p
        if p.index != old?.index || p.kind != old?.kind {
            let tap: WKHapticType
            if old == nil { tap = .start } else {
                tap = switch p.kind {
                case "work": .directionUp
                case "rest", "cooldown": .directionDown
                default: .start
                }
            }
            WKInterfaceDevice.current().play(tap)
            AccessibilityNotification.Announcement([p.name, p.rep].compactMap { $0 }.joined(separator: " ")).post()
        } else if (p.pausedAt == nil) != (old?.pausedAt == nil) {
            WKInterfaceDevice.current().play(p.pausedAt == nil ? .start : .stop)
        }
        warning?.cancel()
        warning = nil
        if p.pausedAt == nil, let end = p.end, end.timeIntervalSince(p.start) >= 10 {
            let wait = end.timeIntervalSinceNow - 3
            if wait > 0 {
                warning = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(wait))
                    if !Task.isCancelled { WKInterfaceDevice.current().play(.click) }
                }
            }
        }
    }

    func start(_ configuration: HKWorkoutConfiguration) {
        guard session == nil else { return }
        Task { @MainActor in
            // Energy: without read access the builder leaves it off the saved workout (0 CAL in Fitness).
            try? await store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: [Self.heartRateType, Self.distanceType, HKQuantityType(.activeEnergyBurned), HKQuantityType(.basalEnergyBurned)])
            do {
                let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
                let builder = session.associatedWorkoutBuilder()
                builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: configuration)
                session.delegate = self
                builder.delegate = self
                self.session = session
                self.builder = builder
                times = []
                bpms = []
                heartRate = nil
                phase = nil
                distance = nil
                finished = nil
                pending = false
                keep = true
                stopping = false
                let now = Date()
                session.startActivity(with: now)
                try await builder.beginCollection(at: now)
                running = true
                try? await session.startMirroringToCompanionDevice()
            } catch {
                session = nil
                builder = nil
            }
        }
    }

    /// Stop on the wrist stops the run on the phone, which then ends this session like any other
    /// end. Without the phone in reach, it ends here and keeps the workout.
    func stopTapped() {
        stopping = true
        Task { @MainActor in
            if await !send(["stop": true]) { end(keep: true) }
        }
    }

    /// Stops measuring; the rest happens as the session changes state (below).
    @MainActor private func end(keep: Bool) {
        guard let session, session.state == .running || session.state == .paused else { return }
        self.keep = keep
        stopping = true
        session.stopActivity(with: Date())
    }

    // MARK: HKWorkoutSessionDelegate

    /// Stopped: collection ends and the stats go to the phone while the mirror is still up; then
    /// the session ends, and HealthKit saves the workout (it shows in Fitness once) or drops it.
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        Task { @MainActor in
            guard let builder, workoutSession === session else { return }
            switch toState {
            case .stopped:
                try? await builder.endCollection(at: date)
                if keep {
                    var stats: [String: Any] = ["t": times, "bpm": bpms]
                    let hr = builder.statistics(for: Self.heartRateType)
                    stats["avg"] = hr?.averageQuantity()?.doubleValue(for: Self.bpm)
                    stats["max"] = hr?.maximumQuantity()?.doubleValue(for: Self.bpm)
                    stats["distance"] = builder.statistics(for: Self.distanceType)?.sumQuantity()?.doubleValue(for: .meter())
                    await send(["stats": stats])
                }
                workoutSession.end()
            case .ended:
                // Ended straight from running (the phone ended the mirror): collection too.
                try? await builder.endCollection(at: date)
                if keep {
                    finished = builder.elapsedTime(at: date)
                    WKInterfaceDevice.current().play(.success)
                    _ = try? await builder.finishWorkout()
                } else {
                    builder.discardWorkout()
                }
                session = nil
                self.builder = nil
                running = false
                stopping = false
                phase = nil
                pending = false
                warning?.cancel()
            default:
                break
            }
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {}

    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        for d in data {
            if let p = try? JSONDecoder().decode(WatchPhase.Message.self, from: d).phase {
                Task { @MainActor in show(p) }
                continue
            }
            guard let message = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let keep = message["end"] as? Bool else { continue }
            Task { @MainActor in end(keep: keep) }
        }
    }

    // MARK: HKLiveWorkoutBuilderDelegate

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        if collectedTypes.contains(Self.distanceType), let m = workoutBuilder.statistics(for: Self.distanceType)?.sumQuantity()?.doubleValue(for: .meter()) {
            DispatchQueue.main.async { [self] in distance = m }
        }
        guard collectedTypes.contains(Self.heartRateType), let s = workoutBuilder.statistics(for: Self.heartRateType),
              let q = s.mostRecentQuantity(), let at = s.mostRecentQuantityDateInterval()?.start else { return }
        let value = q.doubleValue(for: Self.bpm)
        DispatchQueue.main.async { [self] in
            heartRate = value
            let t = Int(at.timeIntervalSince1970)
            if times.last != t {
                times.append(t)
                bpms.append(Int(value.rounded()))
            }
        }
    }

    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    /// To the phone over the mirrored session; false if it didn't get there.
    @MainActor @discardableResult private func send(_ message: [String: Any]) async -> Bool {
        guard let session, let data = try? JSONSerialization.data(withJSONObject: message) else { return false }
        do {
            try await session.sendToRemoteWorkoutSession(data: data)
            return true
        } catch {
            return false
        }
    }
}
