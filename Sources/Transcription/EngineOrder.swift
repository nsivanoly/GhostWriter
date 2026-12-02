import Foundation

// MARK: - Engine Order
//
// Which transcription engines GhostWriter tries, and in what order. The user arranges the
// three tiers in Settings; this turns that arrangement plus what's switched on into the
// list the app walks for each segment — the first that works wins. Pure, so the rules are
// testable without the app.

enum EngineTier: String, CaseIterable, Identifiable, Sendable {
    case groq, whisperKit = "whisperkit", apple

    var id: String { rawValue }

    var title: String {
        switch self {
        case .groq:       return "Groq Whisper (cloud)"
        case .whisperKit: return "Whisper on this Mac (WhisperKit)"
        case .apple:      return "Apple on-device recognizer"
        }
    }
}

enum EngineOrder {
    static let defaultRaw = "groq,whisperkit,apple"

    /// The stored order as tiers — unknown names dropped, duplicates ignored, and any tier
    /// the string leaves out appended in the default order, so the result is always all three.
    static func parse(_ raw: String) -> [EngineTier] {
        var out: [EngineTier] = []
        for part in raw.split(separator: ",") {
            if let tier = EngineTier(rawValue: part.trimmingCharacters(in: .whitespaces).lowercased()), !out.contains(tier) {
                out.append(tier)
            }
        }
        for tier in EngineTier.allCases where !out.contains(tier) { out.append(tier) }
        return out
    }

    static func raw(_ tiers: [EngineTier]) -> String { tiers.map(\.rawValue).joined(separator: ",") }

    /// The tiers to try for one segment, in order. Groq is dropped in Local-only mode;
    /// WhisperKit needs its switch on; Apple's recognizer is the "offline fallback" (always
    /// available in Local-only mode). Never empty — with everything off it's Groq alone
    /// (or Apple alone in Local-only), matching the app's behaviour before tiers existed.
    static func candidates(order raw: String, localOnly: Bool, whisperKitEnabled: Bool, appleEnabled: Bool) -> [EngineTier] {
        let list = parse(raw).filter { tier in
            switch tier {
            case .groq:       return !localOnly
            case .whisperKit: return whisperKitEnabled
            case .apple:      return appleEnabled || localOnly
            }
        }
        if !list.isEmpty { return list }
        return [localOnly ? .apple : .groq]
    }
}
