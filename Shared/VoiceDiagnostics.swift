import Foundation
import Observation

/// Only scalar metadata from the existing 40 ms meter. Never store samples.
struct VoiceSignal: Codable, Sendable {
    private(set) var count = 0
    private(set) var above = 0
    private(set) var peak: Int?
    private(set) var threshold: Int?
    private var consecutiveFloor = 0

    var flat: Bool { consecutiveFloor >= 100 }
    var flatFromStart: Bool { flat && count == consecutiveFloor }

    mutating func observe(power: Double, threshold: Double?) {
        guard power.isFinite else { return }
        count += 1
        consecutiveFloor = power <= -100 ? consecutiveFloor + 1 : 0
        peak = max(peak ?? -100, Int(min(0, max(-100, power)).rounded()))
        if let threshold, threshold.isFinite {
            self.threshold = Int(min(0, max(-100, threshold)).rounded())
            if power > threshold { above += 1 }
        }
    }

    var valid: Bool {
        (0...200_000).contains(count) && (0...count).contains(above)
            && (0...count).contains(consecutiveFloor)
            && (-100...0).contains(peak ?? 0) && (-100...0).contains(threshold ?? 0)
    }
}

/// This is the entire diagnostic vocabulary. No arbitrary strings, speech,
/// model output, accessory names or localized errors can enter the report.
enum VoiceStep: String, Codable, Sendable {
    case start = "Start"
    case blocked = "Start gesperrt"
    case permission = "Freigabe prüfen"
    case denied = "Freigabe fehlt"
    case connecting = "Verbindung"
    case ready = "iPhone bereit"
    case echo = "Mikrofon mit Echofilter"
    case plain = "Mikrofon ohne Echofilter"
    case input = "Erste Mikrofondaten"
    case listening = "Zuhören"
    case flat = "Durchgehend kein Pegel"
    case noInput = "Keine Mikrofondaten"
    case routeChange = "Tonweg geändert"
    case retry = "Neustart ohne Echofilter"
    case manual = "Manuell gestartet"
    case submit = "Manuell gesendet"
    case onset = "Satzbeginn"
    case received = "Eingang am iPhone"
    case partial = "Zwischenergebnis"
    case commit = "Satzende"
    case empty = "Kein Text erkannt"
    case recognized = "Satz erkannt"
    case thinking = "Antwort vorbereiten"
    case voiceRequest = "KI-Stimme angefordert"
    case voiceReady = "KI-Stimme erzeugt"
    case voiceFailed = "KI-Stimme nicht verfügbar"
    case voiceCancelled = "KI-Stimme abgebrochen"
    case voiceFallback = "Wechsel zur Apple-Stimme"
    case outputError = "Fehler bei der Sprachausgabe"
    case speaking = "Wiedergabe"
    case played = "Wiedergabe beendet"
    case interrupt = "Unterbrochen"
    case muted = "Stumm"
    case resumed = "Mikrofon wieder an"
    case discarded = "Satz verworfen"
    case idle = "Pausenlimit"
    case timeout = "Zeitüberschreitung"
    case connectionLost = "Verbindung unterbrochen"
    case background = "App im Hintergrund"
    case lowered = "Arm gesenkt"
    case captureError = "Mikrofonfehler"
    case recognitionError = "Erkennungsfehler"
    case speechCode = "Systemcode Spracherkennung"
    case retrySpeech = "Vollständigen Satz erneut prüfen"
    case dictation = "Lokales Diktat"
    case failure = "Fehler"
    case ended = "Beendet"
}

typealias RecognitionDiagnostic = @MainActor (VoiceStep, Int?) -> Void

struct VoiceTrace: Codable, Sendable {
    enum Device: String, Codable, Sendable { case watch = "Watch", relay = "iPhone · Empfang", phone = "iPhone" }
    enum Mode: String, Codable, Sendable { case live = "Lumi Live", translation = "Übersetzen", cloud = "OpenAI Live" }
    struct Input: Codable, Sendable {
        enum Kind: String, Codable, Sendable {
            case builtIn = "Intern", bluetooth = "Bluetooth", external = "Extern", unknown = "Unbekannt"
        }
        let kind: Kind
        let frequency: Int
        let echo: Bool
    }

    struct Entry: Codable, Sendable {
        let ms: Int
        let step: VoiceStep
        let code: Int?
    }

    let id: UUID
    let device: Device
    let mode: Mode
    let started: Date
    let build: Int
    let major: Int
    let minor: Int
    let patch: Int
    private(set) var events: [Entry] = []
    private(set) var revision = 0
    var packets = 0
    var input: Input?
    var signal = VoiceSignal()

    init(id: UUID, device: Device, mode: Mode, started: Date = .now) {
        self.id = id
        self.device = device
        self.mode = mode
        self.started = started
        build = Int(LiveProbe.installedBuild) ?? 0
        let os = ProcessInfo.processInfo.operatingSystemVersion
        major = os.majorVersion
        minor = os.minorVersion
        patch = os.patchVersion
        mark(.start, at: started)
    }

    mutating func mark(_ step: VoiceStep, code: Int? = nil, at date: Date = .now) {
        guard events.last?.step != step || events.last?.code != code else { return }
        let ms = max(events.last?.ms ?? 0, Int(date.timeIntervalSince(started) * 1000))
        events.append(Entry(ms: ms, step: step, code: code))
        if events.count > 32 { events.removeFirst() }
        revision += 1
    }

    mutating func snapshot() -> Self {
        revision += 1
        return self
    }

    static func fromWatch(_ data: Data, id: UUID? = nil) -> Self? {
        guard data.count <= 8192, let trace = try? Wire.unpack(Self.self, data),
              trace.device == .watch, id == nil || trace.id == id,
              trace.started.timeIntervalSince1970.isFinite, trace.started <= Date.now.addingTimeInterval(60),
              trace.signal.valid, (1...32).contains(trace.events.count), (0...100_000).contains(trace.packets),
              (1...1_000_000).contains(trace.revision),
              trace.events.allSatisfy({ (0...86_400_000).contains($0.ms) }) else { return nil }
        return trace
    }
}
#if !os(watchOS)
extension VoiceTrace {
    @MainActor mutating func save(_ step: VoiceStep? = nil, code: Int? = nil) {
        if let step {
            guard events.last?.step != step || events.last?.code != code else { return }
            mark(step, code: code)
        }
        VoiceHistory.shared.ingest(snapshot())
    }
}

struct VoiceAttempt: Codable, Identifiable {
    let id: UUID
    var traces: [VoiceTrace]
    var primary: VoiceTrace { traces.first(where: { $0.device != .relay }) ?? traces[0] }
    var started: Date { primary.started }

    var hint: String {
        let local = primary
        let relay = traces.first { $0.device == .relay }
        let steps = local.events.map(\.step)
        let last = steps.last { ![.ended, .idle, .failure, .listening].contains($0) }
        let remote = relay?.events.last { ![.ended, .failure].contains($0.step) }?.step
        // A periodic snapshot may be the last thing we have after the watch
        // disappeared. The phone's eventual timeout then supersedes it.
        if local.device == .watch, steps.last != .ended, remote == .connectionLost {
            if last == .thinking || last == .voiceRequest || last == .voiceFallback {
                return "Satz erkannt. Danach ist die Verbindung zur Watch abgerissen. Der Start der Wiedergabe ist unbestätigt."
            }
            return "Die Verbindung zur Watch ist abgerissen. Letzter Watch-Schritt: „\(steps.last?.rawValue ?? "Start")“."
        }
        switch last {
        case .denied: return "Die Freigabe fehlt. Prüfe Mikrofon und Spracherkennung in den Einstellungen."
        case .blocked: return "Der Start war gesperrt. Prüfe die Hinweise in Lumi Live."
        case .connectionLost, .connecting: return "Prüfe die Verbindung. Öffne Lumi auf der Watch und auf dem iPhone."
        case .noInput, .captureError: return "Das Mikrofon hat keine nutzbaren Daten geliefert. Prüfe den Tonweg."
        case .muted: return "Das Mikrofon war stummgeschaltet."
        case .timeout: return "Eine Zeitgrenze wurde erreicht. Der Verlauf zeigt den letzten Schritt."
        case .discarded: return "Der Satz wurde verworfen."
        case .thinking: return "Satz erkannt. Die Vorbereitung der Antwort hat begonnen."
        case .voiceRequest, .voiceReady: return "KI-Stimme angefordert. Der Start der Wiedergabe ist noch unbestätigt."
        case .voiceFailed: return "Das iPhone konnte die KI-Stimme nicht bereitstellen."
        case .voiceCancelled: return "Die Anfrage für die KI-Stimme wurde abgebrochen."
        case .voiceFallback: return "Lumi hat auf die Apple-Stimme umgeschaltet."
        case .outputError: return "Die Sprachausgabe ist fehlgeschlagen. Prüfe den Ausgabeweg."
        case .background: return "Lumi ist in den Hintergrund gewechselt und hat das Gespräch beendet."
        case .lowered: return "Die Watch hat beim Senken des Arms das Gespräch beendet."
        case .interrupt: return "Die Antwort wurde unterbrochen."
        case .speaking: return "Die Sprachausgabe hat begonnen."
        case .flat: return "Mikrofondaten kommen an, aber über vier Sekunden war kein Pegel messbar."
        default: break
        }
        if local.device == .watch, local.packets > 0, (relay?.packets ?? 0) == 0 {
            return "Die Watch hat Daten gesendet. Der Empfang am iPhone ist noch unbestätigt."
        }
        if last == .empty || (last == .commit && remote == .empty) {
            return "Daten angekommen, aber kein Text erkannt. Versuche einen kurzen Satz."
        }
        if last == .recognized || (last == .commit && remote == .recognized) {
            return "Das iPhone hat den Satz erkannt."
        }
        if last == .recognitionError || remote == .recognitionError {
            return "Die Erkennung auf dem iPhone ist fehlgeschlagen."
        }
        if last == .commit { return "Satz beendet. Das Ergebnis der Spracherkennung steht noch aus." }
        if last == .onset || last == .partial || last == .received {
            return "Satzbeginn erkannt. Ein Satzende wurde noch nicht gemeldet."
        }
        if local.device == .relay { return "Das iPhone hat die Sitzung registriert. Die Watch-Diagnose steht noch aus." }
        if local.signal.flat { return "Mikrofondaten kommen an, aber seit vier Sekunden fehlt der Pegel." }
        if last == .played { return "Die Wiedergabe ist beendet. Lumi ist zum Zuhören zurückgekehrt." }
        if local.signal.count > 0, local.signal.threshold != nil {
            if local.signal.above == 0 {
                return local.device == .watch
                    ? "Der Pegel blieb unter der Startschwelle. Tippe auf die Figur, sprich und tippe zum Senden erneut."
                    : "Der Pegel blieb unter der Startschwelle. Prüfe den Mikrofonabstand."
            }
            return "Pegel vorhanden. Noch kein anhaltender Satzbeginn erkannt."
        }
        if local.mode == .cloud, local.packets > 0 { return "Die Watch hat Daten für OpenAI Live übertragen." }
        return "Der letzte bestätigte Schritt ist „\(last?.rawValue ?? "Start")“."
    }

    var report: String {
        var lines = ["Lumi · Sprachdiagnose · \(primary.mode.rawValue)", started.ISO8601Format(), hint]
        for trace in traces.sorted(by: { $0.device == .watch && $1.device != .watch }) {
            let os = trace.device == .watch ? "watchOS" : "iOS"
            lines.append("\n\(trace.device.rawValue) · Build \(trace.build) · \(os) \(trace.major).\(trace.minor).\(trace.patch)")
            lines.append(trace.started.ISO8601Format())
            let signal = trace.signal
            if let input = trace.input {
                lines.append("Eingang · \(input.kind.rawValue) · \(input.frequency) Hz · Echofilter \(input.echo ? "an" : "aus")")
            }
            if trace.device != .relay {
                lines.append("Mikrofon · \(signal.count) Fenster à 40 ms")
                if let peak = signal.peak { lines.append("Spitze \(peak) dBFS") }
                if let threshold = signal.threshold {
                    lines.append("Letzte Schwelle \(threshold) dBFS · \(signal.above) Fenster darüber")
                }
            }
            if trace.device != .phone {
                lines.append("Pakete \(trace.device == .watch ? "gesendet" : "empfangen") · \(trace.packets)")
            }
            for entry in trace.events {
                let code = entry.code.map { " (\($0))" } ?? ""
                lines.append("+\(entry.ms) ms · \(entry.step.rawValue)\(code)")
            }
        }
        return lines.joined(separator: "\n")
    }
}

@MainActor @Observable
final class VoiceHistory {
    #if os(iOS)
    static let shared = VoiceHistory(defaults: .standard)
    #else
    static let shared = VoiceHistory()
    #endif

    private static let key = "speech.diagnostics"
    private let defaults: UserDefaults?
    private var cleared: Date
    private var watchCleared: Date
    private(set) var attempts: [VoiceAttempt]

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        cleared = defaults?.object(forKey: Self.key + ".cleared") as? Date ?? .distantPast
        watchCleared = defaults?.object(forKey: Self.key + ".watchCleared") as? Date ?? .distantPast
        let saved = defaults?.data(forKey: Self.key)
        let decoded = saved.flatMap { try? PropertyListDecoder().decode([VoiceAttempt].self, from: $0) } ?? []
        attempts = Array(decoded.filter { !$0.traces.isEmpty }.prefix(4))
    }

    func ingest(_ trace: VoiceTrace) {
        guard trace.started > (trace.device == .watch ? watchCleared : cleared) else { return }
        if let index = attempts.firstIndex(where: { $0.id == trace.id }) {
            if let device = attempts[index].traces.firstIndex(where: { $0.device == trace.device }) {
                guard attempts[index].traces[device].revision < trace.revision else { return }
                attempts[index].traces[device] = trace
            } else {
                attempts[index].traces.append(trace)
            }
        } else {
            attempts.append(VoiceAttempt(id: trace.id, traces: [trace]))
        }
        attempts.sort { $0.started > $1.started }
        if attempts.count > 4 { attempts.removeLast() }
        defaults?.set(try? PropertyListEncoder().encode(attempts), forKey: Self.key)
    }

    func clear() {
        // Keep only time cutoffs. The Watch clock can be slightly ahead.
        cleared = .now
        watchCleared = max(watchCleared, cleared, attempts.flatMap(\.traces)
            .filter { $0.device == .watch }.map(\.started).max() ?? cleared)
        attempts.removeAll()
        defaults?.set(watchCleared, forKey: Self.key + ".watchCleared")
        defaults?.set(cleared, forKey: Self.key + ".cleared")
        defaults?.removeObject(forKey: Self.key)
    }
}
#endif
