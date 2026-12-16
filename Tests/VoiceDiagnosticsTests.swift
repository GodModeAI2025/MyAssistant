import Foundation
import Testing
@testable import LumiTransport

/// Only state transitions, counters and timestamps. No media or device APIs.
struct VoiceDiagnosticsTests {
    @Test func flatInputIsDifferentFromMissingAndQuietInput() {
        var signal = VoiceSignal()
        #expect(!signal.flat && signal.peak == nil)
        for _ in 1...99 { signal.observe(power: -100, threshold: -48) }
        #expect(!signal.flat)
        signal.observe(power: -100, threshold: -48)
        #expect(signal.flat && signal.flatFromStart)
        signal.observe(power: -68, threshold: -48)
        #expect(!signal.flat && signal.above == 0)
        signal.observe(power: -30, threshold: -40)
        #expect(signal.above == 1 && signal.peak == -30)
        for _ in 1...100 { signal.observe(power: -100, threshold: -48) }
        #expect(signal.flat && !signal.flatFromStart)
    }

    @Test func tapCanOpenAndFinishWithoutAnAutomaticTrigger() {
        #expect(!LiveTrigger.automatic.starts(strong: 1, speaking: false))
        #expect(LiveTrigger.automatic.starts(strong: 2, speaking: false))
        #expect(!LiveTrigger.automatic.starts(strong: 3, speaking: true))
        #expect(LiveTrigger.automatic.starts(strong: 4, speaking: true))
        #expect(LiveTrigger.manual.starts(strong: 0, speaking: false))
        #expect(!LiveTrigger.manual.starts(strong: 0, speaking: true))
        #expect(!LiveTrigger.manual.ends(silence: 900, pause: 600))
        #expect(LiveTrigger.finish.ends(silence: 0, pause: 600))
        #expect(LiveTrigger.automatic.ends(silence: 600, pause: 600))
        #expect(LiveTrigger.manual.discardAtLimit(silence: 600))
        #expect(!LiveTrigger.automatic.discardAtLimit(silence: 600))
        #expect(LiveTrigger.automatic.discardAtLimit(silence: 40))
    }

    @MainActor @Test func pairedReportSurvivesRestartAndIgnoresStaleSnapshots() throws {
        let suite = "voice-log-test-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = VoiceHistory(defaults: defaults)
        let id = UUID()
        var watch = VoiceTrace(id: id, device: .watch, mode: .live)
        watch.mark(.listening)
        let early = watch
        for _ in 1...125 { watch.signal.observe(power: -100, threshold: -48) }
        watch.mark(.flat)
        let wire = try Wire.pack(watch)
        #expect(VoiceTrace.fromWatch(wire, id: UUID()) == nil)
        history.ingest(try #require(VoiceTrace.fromWatch(wire, id: id)))
        history.ingest(early)
        #expect(history.attempts.first?.hint.contains("Pegel") == true)
        var relay = VoiceTrace(id: id, device: .relay, mode: .live)
        relay.mark(.ready)
        #expect(try VoiceTrace.fromWatch(Wire.pack(relay), id: id) == nil)
        history.ingest(relay)
        let reloaded = VoiceHistory(defaults: defaults)
        #expect(reloaded.attempts.count == 1)
        let attempt = try #require(reloaded.attempts.first)
        #expect(attempt.traces.count == 2 && attempt.report.contains("125"))
        #expect(attempt.report.contains("Watch") && attempt.report.contains("iPhone"))
        #expect(!attempt.report.contains(id.uuidString))
        reloaded.clear()
        watch.mark(.ended)
        let cleared = VoiceHistory(defaults: defaults)
        cleared.ingest(watch)
        #expect(cleared.attempts.isEmpty)
    }

    @Test func onlyControlMessagesCanCarryDiagnostics() throws {
        let id = UUID()
        let bytes = try Wire.pack(VoiceTrace(id: id, device: .watch, mode: .live))
        for event in [LivePacket.Event.ping, .close, .ready, .check, .waiting] {
            var packet = LivePacket(id, event)
            #expect(packet.valid)
            packet.diagnostics = bytes
            #expect(packet.valid == (event == .ping || event == .close))
            packet.diagnostics = Data(count: 8193)
            #expect(!packet.valid)
        }
    }

    @MainActor @Test func boundedAndRedactedReports() throws {
        let history = VoiceHistory()
        for index in 1...8 {
            var trace = VoiceTrace(id: UUID(), device: .phone, mode: .translation,
                                   started: Date(timeIntervalSinceNow: Double(index - 9)))
            for _ in 1...60 { trace.mark(.listening); trace.mark(.onset) }
            trace.mark(.failure, code: 108)
            #expect(trace.events.count <= 32)
            #expect(try Wire.pack(trace).count < 8192)
            history.ingest(trace)
        }
        #expect(history.attempts.count == 4)
        #expect(history.attempts.first?.report.contains("108") == true)
        #expect(VoiceTrace.fromWatch(Data("private text".utf8)) == nil)
        #expect(VoiceTrace.fromWatch(Data(count: 8193)) == nil)
    }

    @MainActor @Test func lastTurnWinsOverOlderPlaybackAndNoise() throws {
        var trace = VoiceTrace(id: UUID(), device: .phone, mode: .live)
        trace.input = .init(kind: .bluetooth, frequency: 16_000, echo: true)
        for step in [VoiceStep.onset, .recognized, .speaking, .played, .listening, .onset, .commit, .empty, .listening] {
            trace.mark(step)
        }
        let history = VoiceHistory()
        history.ingest(trace)
        let attempt = try #require(history.attempts.first)
        #expect(attempt.hint.contains("kein Text"))
        #expect(attempt.report.contains("Bluetooth") && attempt.report.contains("16000 Hz"))
        trace.mark(.muted)
        trace.mark(.ended)
        history.ingest(trace)
        #expect(history.attempts.first?.hint.contains("stumm") == true)
    }

    @MainActor @Test func clearSurvivesClockSkewAndNewCallsStillWork() throws {
        let suite = "voice-log-test-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = VoiceHistory(defaults: defaults)
        var watch = VoiceTrace(id: UUID(), device: .watch, mode: .live, started: .now.addingTimeInterval(2))
        history.ingest(watch)
        history.clear()
        watch.mark(.ended)
        let afterLaunch = VoiceHistory(defaults: defaults)
        afterLaunch.ingest(watch)
        #expect(afterLaunch.attempts.isEmpty)
        let phone = VoiceTrace(id: UUID(), device: .phone, mode: .live, started: .now.addingTimeInterval(1))
        afterLaunch.ingest(phone)
        #expect(afterLaunch.attempts.map(\.id) == [phone.id])
    }

    @Test func discardAnythingOutsideTheTechnicalVocabulary() throws {
        let trace = VoiceTrace(id: UUID(), device: .watch, mode: .live)
        let data = try Wire.pack(trace)
        var object = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        object["transcript"] = "private content"
        let annotated = try PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
        let clean = try #require(VoiceTrace.fromWatch(annotated))
        let report = VoiceAttempt(id: clean.id, traces: [clean]).report
        #expect(!report.contains("private content"))
        #expect(!report.contains(clean.id.uuidString))
        object["packets"] = -1
        let corrupt = try PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
        #expect(VoiceTrace.fromWatch(corrupt) == nil)
    }

    @MainActor @Test func reportDistinguishesDeliveryAndRecognition() throws {
        let history = VoiceHistory()
        var watch = VoiceTrace(id: UUID(), device: .watch, mode: .live)
        watch.mark(.onset)
        watch.packets = 10
        watch.mark(.commit)
        history.ingest(watch)
        #expect(history.attempts.first?.hint.contains("Empfang") == true)
        var receiver = VoiceTrace(id: watch.id, device: .relay, mode: .live)
        receiver.packets = 10
        receiver.mark(.empty)
        history.ingest(receiver)
        #expect(history.attempts.first?.hint.contains("kein Text") == true)
        receiver.mark(.recognized)
        history.ingest(receiver)
        #expect(history.attempts.first?.hint.contains("erkannt") == true)
    }
}
