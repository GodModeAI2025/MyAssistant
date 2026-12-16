import Foundation

/// Prefer the requested region, then a common regional pack. Only a
/// recognizer that actually supports the language and offline mode may run.
enum OfflineLocale {
    static func candidates(for requested: String, installed: [String]) -> [String] {
        let target = Locale(identifier: requested).language
        guard let code = target.languageCode, ["de", "en", "es"].contains(code.identifier) else { return [] }
        let preferred = ["en": "US", "es": "MX", "de": "DE"][code.identifier]
        return Set(installed).compactMap { id -> (Int, String)? in
            let language = Locale(identifier: id).language
            guard language.languageCode == code else { return nil }
            let rank = language.region == target.region ? 0 : language.region?.identifier == preferred ? 1 : 2
            return (rank, id)
        }.sorted { $0 < $1 }.map(\.1)
    }

    static func best(for requested: String, installed: [String]) -> String? {
        candidates(for: requested, installed: installed).first
    }
}

/// A missing second input language need not block the working direction.
/// Unknown availability is resolved by the existing phone handshake.
enum InterpreterInput: Equatable, Sendable {
    case automatic, german, other, missing

    init(other: String, installed: [String]?) {
        guard ["en-GB", "es-ES"].contains(other) else { self = .missing; return }
        guard let installed else { self = .automatic; return }
        let german = OfflineLocale.best(for: "de-DE", installed: installed) != nil
        let foreign = OfflineLocale.best(for: other, installed: installed) != nil
        switch (german, foreign) {
        case (true, true): self = .automatic
        case (true, false): self = .german
        case (false, true): self = .other
        case (false, false): self = .missing
        }
    }

    func oneWayLocale(other: String) -> String? {
        switch self {
        case .german: "de-DE"
        case .other: other
        case .automatic, .missing: nil
        }
    }
}
