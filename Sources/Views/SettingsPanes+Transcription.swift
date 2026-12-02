import SwiftUI

// MARK: - Transcription
//
// Everything about turning speech into text, in one place: which engines run and in what
// order, the on-device Whisper model, the spoken language, and how the note records which
// engine did what. Groups are ordered the way a user thinks about it — engines first, then
// the detail of each — and anything that doesn't apply (Local-only mode, WhisperKit off, no
// local fallback) is hidden rather than shown disabled.

struct TranscriptionPane: View {
    @ObservedObject private var settings = AppSettings.shared

    private static let groqModels = [
        "whisper-large-v3",
        "whisper-large-v3-turbo",
        "distil-whisper-large-v3-en",
    ]

    /// Common Whisper-supported languages for the picker. Empty code = auto-detect
    /// (no `language` param sent, so Whisper identifies it per recording).
    private static let languages: [(code: String, name: String)] = [
        ("",   "Auto-detect"),
        ("en", "English"),   ("es", "Spanish"),    ("fr", "French"),
        ("de", "German"),    ("it", "Italian"),    ("pt", "Portuguese"),
        ("nl", "Dutch"),     ("ru", "Russian"),    ("zh", "Chinese"),
        ("ja", "Japanese"),  ("ko", "Korean"),     ("hi", "Hindi"),
        ("ar", "Arabic"),    ("ta", "Tamil"),      ("si", "Sinhala"),
        ("bn", "Bengali"),   ("tr", "Turkish"),    ("pl", "Polish"),
        ("uk", "Ukrainian"), ("id", "Indonesian"), ("vi", "Vietnamese"),
    ]

    /// The language options, ensuring the currently-stored code is always present
    /// (an unrecognized custom ISO code shows as "<code> (custom)").
    private static func languageOptions(including current: String) -> [(code: String, name: String)] {
        var opts = languages
        if !current.isEmpty && !opts.contains(where: { $0.code == current }) {
            opts.append((current, "\(current) (custom)"))
        }
        return opts
    }

    private var groqActive: Bool { !settings.localOnlyMode }
    private var hasLocalEngine: Bool { settings.offlineFallback || settings.whisperKitEnabled || settings.localOnlyMode }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if settings.localOnlyMode {
                Label("Local-only mode is on — Groq is skipped and everything runs on this Mac. Change it in Privacy.",
                      systemImage: "lock.shield.fill")
                    .font(.callout).foregroundColor(.secondary)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.10)))
            }

            engines
            whisperKit
            language
            if groqActive { groq }
            notes
        }
    }

    // MARK: Engines

    private var engines: some View {
        SettingsGroup("Engines") {
            EngineOrderView()

            Divider()

            Toggle("Offline fallback — Apple's recognizer", isOn: $settings.offlineFallback)
            hint("Apple's built-in recognizer keeps transcription going with no network and no limits. Lower accuracy than Whisper, mostly on names and jargon.")

            // Only meaningful when Groq is in play and something local can take over.
            if groqActive && hasLocalEngine {
                Toggle("Switch before Groq's daily limit runs out", isOn: $settings.transcriptionQuotaRouting)
                hint("A meeting sends one request per speech segment and Groq's free tier caps them per day. GhostWriter reads what's left and moves to a local engine when only a few remain, then returns as the allowance refills.")
            }
        }
    }

    // MARK: Whisper on this Mac

    private var whisperKit: some View {
        SettingsGroup("Whisper on this Mac") {
            WhisperKitSettingsView()
        }
    }

    // MARK: Language

    private var language: some View {
        SettingsGroup("Language") {
            HStack {
                Text("Spoken language")
                Spacer()
                Picker("", selection: $settings.transcriptionLanguage) {
                    ForEach(Self.languageOptions(including: settings.transcriptionLanguage), id: \.code) { opt in
                        Text(opt.name).tag(opt.code)
                    }
                }
                .labelsHidden()
                .frame(width: 200)
                DefaultResetButton(isDefault: settings.transcriptionLanguage == AppSettings.Default.transcriptionLanguage) {
                    settings.transcriptionLanguage = AppSettings.Default.transcriptionLanguage
                }
            }
            hint("Sent to Groq and used by Apple's recognizer. Auto-detect lets Whisper pick per segment, but it can misjudge short or music-heavy audio — choose a language if you always speak one.")

            if settings.whisperKitEnabled {
                Toggle("Always write English (Whisper on this Mac)", isOn: $settings.translateToEnglish)
                hint("Decodes as English whatever is spoken — what Groq does with the language set to English — so Tamil, Korean or mixed speech becomes English text instead of gaps. Off = follows the language above.")
            }
        }
    }

    // MARK: Groq

    private var groq: some View {
        SettingsGroup("Groq transcription") {
            ModelField(
                title: "Transcription model",
                role: .transcription,
                presets: Self.groqModels,
                defaultValue: AppSettings.Default.transcriptionModel,
                value: $settings.transcriptionModel
            )
        }
    }

    // MARK: Notes

    private var notes: some View {
        SettingsGroup("In your notes") {
            Toggle("Record which engine transcribed each part", isOn: $settings.transcriptionProvenance)
            hint("When a meeting changes engine, the note gets a marker at that point, a “Transcription Sources” section, and `gw_transcription` fields in the front-matter. A meeting that stays on one engine gets only the front-matter field.")
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.caption).foregroundColor(.secondary)
    }
}
