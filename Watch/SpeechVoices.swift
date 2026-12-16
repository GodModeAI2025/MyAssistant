import AVFoundation
import Foundation

@MainActor
enum SpeechVoices {
    static func voiceName(language: String) -> String? {
        voice(for: language)?.name
    }

    struct Option: Identifiable {
        let id: String
        let name: String
        let detail: String
    }

    static func choices(_ language: String) -> [Option] {
        voices(language).map { voice in
            let quality = switch voice.quality {
            case .premium: "Premium"
            case .enhanced: "Erweitert"
            default: "Standard"
            }
            return Option(id: voice.identifier, name: voice.name, detail: "\(voice.language) · \(quality)")
        }
    }

    static func voice(for language: String) -> AVSpeechSynthesisVoice? {
        let available = voices(language)
        if let identifier = UserDefaults.standard.string(forKey: "speech.voice." + language),
           let selected = available.first(where: { $0.identifier == identifier }) { return selected }
        return available.first
    }

    private static func voices(_ language: String) -> [AVSpeechSynthesisVoice] {
        let tag = language.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
        let target = tag.lowercased()
        guard let base = target.split(separator: "-").first else { return [] }
        let preferred = AVSpeechSynthesisVoice(language: tag)
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.lowercased().split(separator: "-").first == base &&
                !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice)
        }
        // An explicit selection wins above. For Automatic, prefer the best installed
        // quality in the same language, then the requested accent.
        return candidates.sorted { lhs, rhs in
            let leftMatches = lhs.language.lowercased() == target
            let rightMatches = rhs.language.lowercased() == target
            if lhs.quality != rhs.quality { return lhs.quality.rawValue > rhs.quality.rawValue }
            if leftMatches != rightMatches { return leftMatches }
            if lhs.identifier == preferred?.identifier { return rhs.identifier != lhs.identifier }
            if rhs.identifier == preferred?.identifier { return false }
            return lhs.identifier < rhs.identifier
        }
    }
}
