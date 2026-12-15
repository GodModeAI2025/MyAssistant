import Testing
@testable import LumiTransport

struct RouteTests {
    private let ready = PhoneAvailability(connected: true, allowed: true, modelReady: true)

    @Test func explicitChoiceAlwaysWins() {
        let session = AnswerRouting()
        #expect(session.resolve(.watch, phone: ready) == .watch)
        #expect(session.resolve(.phone, phone: .offline) == .phone)
        #expect(session.resolve(.automatic, phone: ready) == .phone)
    }

    @Test(arguments: [
        PhoneAvailability(connected: false, allowed: true, modelReady: true),
        PhoneAvailability(connected: true, allowed: false, modelReady: true),
        PhoneAvailability(connected: true, allowed: nil, modelReady: true),
        PhoneAvailability(connected: true, allowed: true, modelReady: false),
        PhoneAvailability(connected: true, allowed: true, modelReady: nil)
    ])
    func automaticRequiresReadyPhone(_ phone: PhoneAvailability) {
        #expect(AnswerRouting().resolve(.automatic, phone: phone) == .watch)
    }

    @Test func localConversationStaysPrivateWhenPhoneAppears() {
        var session = AnswerRouting()
        #expect(session.begin(.automatic, phone: .offline) == .watch)
        #expect(session.resolve(.automatic, phone: ready) == .watch)
        #expect(session.begin(.automatic, phone: ready) == .watch)
        session.reset()
        #expect(session.begin(.automatic, phone: ready) == .phone)
    }

    @Test func noSilentResendOnDisconnect() {
        var session = AnswerRouting()
        #expect(session.begin(.automatic, phone: ready) == .phone)
        #expect(session.resolve(.automatic, phone: .offline) == .phone)
        session.reset()
        #expect(session.resolve(.automatic, phone: .offline) == .watch)
    }

    @Test func interactiveTransfersRequireConsent() {
        #expect(!PhoneAvailability.offline.maySend)
        #expect(!PhoneAvailability(connected: true, allowed: nil, modelReady: true).maySend)
        #expect(!PhoneAvailability(connected: true, allowed: false, modelReady: true).maySend)
        // Translation and transcription have their own capabilities.
        #expect(PhoneAvailability(connected: true, allowed: true, modelReady: false).maySend)
    }
}
