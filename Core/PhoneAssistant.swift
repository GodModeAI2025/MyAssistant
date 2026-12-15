import Foundation

/// Both typed and spoken local turns support the same follow-up calculations.
/// Only the Watch owns the user's packing list.
struct PhoneAssistant {
    private var assistant = WatchAssistant()

    mutating func answer(_ text: String, animal: Companion) -> LocalAnswer? {
        var temporary = Cards()
        guard let answer = assistant.answer(text, cards: &temporary, animal: animal, host: .phone) else { return nil }
        guard !answer.packing else {
            assistant = WatchAssistant()
            return LocalAnswer(text: "Die Packliste liegt auf deiner Uhr. Nutze dafür „Frage an die Watch“.", pose: .idle)
        }
        return answer
    }
}
