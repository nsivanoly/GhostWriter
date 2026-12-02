import Foundation

// MARK: - Transcription Engine & Timeline
//
// Which service turned the audio into text — Groq's Whisper or Apple's on-device
// engine — and when that changed. A meeting can start on Groq, run into its daily
// quota, finish on-device, and (as the allowance refills) go back; the note should
// say so, where it happened, rather than leave a reader to guess why the wording
// changes. This is the pure record-keeping behind the markers, the "Transcription
// Sources" section and the front-matter fields; the app feeds it one entry per
// transcribed segment.
//
// Segments finish out of order (two channels, network latency), so a switch is judged
// by *capture time*, not arrival: an old-engine segment that lands after the first
// new-engine one is a straggler and is folded back into its own period instead of
// flipping the timeline back and forth.

/// Why transcription ran on-device instead of on Groq.
enum OnDeviceReason: Equatable, Sendable {
    case localOnly       // Local-only mode — never uses Groq
    case quotaLow        // Groq's daily request allowance is nearly spent
    case coolingDown     // Groq answered 429 and asked us to wait
    case groqFailed      // Groq errored or couldn't be reached

    var text: String {
        switch self {
        case .localOnly:   return "Local-only mode"
        case .quotaLow:    return "Groq's daily limit is nearly spent"
        case .coolingDown: return "Groq asked GhostWriter to wait"
        case .groqFailed:  return "Groq was unavailable"
        }
    }
}

enum TranscriptionEngine: Equatable, Sendable {
    case groq(model: String)
    case onDevice(why: OnDeviceReason)

    var isOnDevice: Bool { if case .onDevice = self { return true }; return false }

    /// Same service (Groq model or on-device), ignoring *why* it is on-device.
    func sameService(as other: TranscriptionEngine) -> Bool {
        switch (self, other) {
        case let (.groq(a), .groq(b)): return a == b
        case (.onDevice, .onDevice):   return true
        default:                       return false
        }
    }

    /// "Groq Whisper (whisper-large-v3)" / "On-device (Apple speech)".
    var label: String {
        switch self {
        case .groq(let model): return "Groq Whisper (\(model))"
        case .onDevice:        return "On-device (Apple speech)"
        }
    }

    /// Short form for the menu and overlay.
    var shortLabel: String { isOnDevice ? "On-device" : "Groq Whisper" }

    /// Label plus the reason, when there is one worth stating.
    var detailedLabel: String {
        if case .onDevice(let why) = self { return "\(label) — \(why.text)" }
        return label
    }
}

struct EngineTimeline {

    /// A stretch of the meeting transcribed by one service.
    struct Interval: Equatable {
        var engine: TranscriptionEngine
        var start: Date
        var end: Date
        var segments: Int
        var audioSeconds: Double
    }

    enum Event: Equatable {
        case started(TranscriptionEngine, at: Date)
        case switched(to: TranscriptionEngine, at: Date)
    }

    private(set) var intervals: [Interval] = []

    var isEmpty: Bool { intervals.isEmpty }
    var usedOnDevice: Bool { intervals.contains { $0.engine.isOnDevice } }

    // MARK: Recording

    /// Record one transcribed segment. Returns an event when it begins a new period.
    mutating func record(_ engine: TranscriptionEngine, capturedAt: Date, audioSeconds: Double) -> Event? {
        let end = capturedAt.addingTimeInterval(audioSeconds)
        guard let last = intervals.last else {
            intervals = [Interval(engine: engine, start: capturedAt, end: end, segments: 1, audioSeconds: audioSeconds)]
            return .started(engine, at: capturedAt)
        }
        if engine.sameService(as: last.engine) {
            add(&intervals[intervals.count - 1], capturedAt, end, audioSeconds)
            return nil
        }
        if capturedAt < last.start {
            // A straggler: captured before the current period began, finished after it.
            if let i = intervals.lastIndex(where: { $0.engine.sameService(as: engine) }) {
                add(&intervals[i], capturedAt, end, audioSeconds)
            }
            return nil
        }
        intervals.append(Interval(engine: engine, start: capturedAt, end: end, segments: 1, audioSeconds: audioSeconds))
        return .switched(to: engine, at: capturedAt)
    }

    private func add(_ interval: inout Interval, _ start: Date, _ end: Date, _ seconds: Double) {
        interval.start = min(interval.start, start)
        interval.end = max(interval.end, end)
        interval.segments += 1
        interval.audioSeconds += seconds
    }

    // MARK: Presentation

    /// The inline marker for an event, or nil when nothing needs saying (a meeting that
    /// simply starts on Groq, or runs wholly in Local-only mode, has no turning point).
    static func markerText(for event: Event) -> String? {
        switch event {
        case .started(.groq, _), .started(.onDevice(.localOnly), _):
            return nil
        case .started(.onDevice(let why), _):
            return "Transcribing on-device — \(why.text)"
        case .switched(.onDevice(let why), _):
            return "Switched to on-device transcription — \(why.text)"
        case .switched(.groq(let model), _):
            return "Back on Groq Whisper (\(model))"
        }
    }

    /// "pure Groq" → "groq", "pure on-device" → "on-device", otherwise "mixed".
    var mode: String {
        switch (intervals.contains { !$0.engine.isOnDevice }, usedOnDevice) {
        case (true, false): return "groq"
        case (false, true): return "on-device"
        case (true, true):  return "mixed"
        default:            return "none"
        }
    }

    /// Share of transcribed audio per service, e.g. "Groq Whisper 82% · On-device 18%".
    var shareText: String {
        let total = intervals.reduce(0) { $0 + $1.audioSeconds }
        guard total > 0 else { return "" }
        var groq = 0.0, local = 0.0
        for i in intervals { if i.engine.isOnDevice { local += i.audioSeconds } else { groq += i.audioSeconds } }
        var parts: [String] = []
        if groq > 0 { parts.append("Groq Whisper \(Int((groq / total * 100).rounded()))%") }
        if local > 0 { parts.append("On-device \(Int((local / total * 100).rounded()))%") }
        return parts.joined(separator: " · ")
    }

    /// Machine-readable provenance for the note's front-matter (keys are `gw_`-prefixed on write).
    var frontMatterFields: [(key: String, value: String)] {
        guard !isEmpty else { return [] }
        return [("transcription", mode), ("transcription_detail", shareText)]
    }

    /// The body of the note's "Transcription Sources" section — one line per period, in
    /// time order — or nil when the whole meeting ran on Groq (the front-matter says so,
    /// and a section would be noise).
    func sourcesSection(timeFormat: (Date) -> String) -> String? {
        guard usedOnDevice else { return nil }
        return intervals.sorted { $0.start < $1.start }.map { i in
            let minutes = max(1, Int((i.audioSeconds / 60).rounded()))
            let reason: String
            if case .onDevice(let why) = i.engine, why != .localOnly { reason = " — \(why.text)" } else { reason = "" }
            return "- \(timeFormat(i.start))–\(timeFormat(i.end)) · \(i.engine.label)\(reason) · \(i.segments) segment\(i.segments == 1 ? "" : "s") · \(minutes) min of speech"
        }.joined(separator: "\n")
    }
}

/// A thread-safe holder for the running meeting's timeline (segments report from many tasks).
final class EngineTimelineRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var timeline = EngineTimeline()

    func reset() { lock.lock(); timeline = EngineTimeline(); lock.unlock() }

    func record(_ engine: TranscriptionEngine, capturedAt: Date, audioSeconds: Double) -> EngineTimeline.Event? {
        lock.lock(); defer { lock.unlock() }
        return timeline.record(engine, capturedAt: capturedAt, audioSeconds: audioSeconds)
    }

    var snapshot: EngineTimeline { lock.lock(); defer { lock.unlock() }; return timeline }
}
