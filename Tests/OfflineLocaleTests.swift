import Testing
@testable import LumiTransport

struct OfflineLocaleTests {
    @Test func preferTheRequestedRegion() {
        #expect(OfflineLocale.best(for: "de-DE", installed: ["de-AT", "de_DE", "de-CH"]) == "de_DE")
        #expect(OfflineLocale.best(for: "en-GB", installed: ["en-US", "en_GB"]) == "en_GB")
    }

    @Test func otherRegionsCanServeTheSameLanguage() {
        #expect(OfflineLocale.best(for: "en-GB", installed: ["fr-FR", "en_US"]) == "en_US")
        #expect(OfflineLocale.best(for: "de-DE", installed: ["de-AT"]) == "de-AT")
        #expect(OfflineLocale.best(for: "es-ES", installed: ["es-MX"]) == "es-MX")
    }

    @Test func neverSubstituteAnotherLanguage() {
        #expect(OfflineLocale.best(for: "de-DE", installed: ["es-ES", "en-GB"]) == nil)
        #expect(OfflineLocale.best(for: "en-GB", installed: []) == nil)
        #expect(OfflineLocale.best(for: "xx", installed: ["xx-YY"]) == nil)
    }
}
