import Foundation

/// What the Watch shows during a run: the Live Activity's state (WorkoutActivity.ContentState) and
/// the workout's parts. The phone sends it over the mirrored workout session at each segment, on
/// pause and resume, and every 10 s; the Watch ticks the clock from the dates by itself.
struct WatchPhase: Codable, Equatable {
    var title: String
    /// The banner: "Run", "Rest", "Warm-up", an exercise; `rep` is "4/6" for runs and the rests
    /// between them.
    var name: String
    var rep: String?
    /// What comes after this part, short: "rest · 1:00", "run 5/6 · 2:00", "finish".
    var next: String
    var detail: String
    /// warmup, work, rest, cooldown, set or ready: picks the colors and the tap on the wrist.
    var kind: String
    var index: Int
    var start: Date
    /// Counts down to `end`; nil counts up from `start` (a part that waits for a tap).
    var end: Date?
    var pausedAt: Date?
    /// "Done", "Skip" or "Ready": the Watch sends `next` with `index` back to the phone.
    var button: String?
    var parts: [Strip.Part]

    /// The message on the wire: `{"phase": …}`, next to the dictionaries in WatchSession.swift.
    struct Message: Codable { var phase: WatchPhase }
}
