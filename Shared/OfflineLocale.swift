import Foundation

/// A locale installed for a regional variant can recognize the same language.
/// Keep the requested output accent separate and never cross language pairs.
enum OfflineLocale {
    static func best(for requested: String, installed: [String]) -> String? {
        let target = Locale(identifier: requested).language
        guard let code = target.languageCode, ["de", "en", "es"].contains(code.identifier) else { return nil }
        let matches = installed.sorted().filter { Locale(identifier: $0).language.languageCode == code }
        return matches.first(where: { Locale(identifier: $0).language.region == target.region }) ?? matches.first
    }
}
