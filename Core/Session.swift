import Foundation

struct Cards: Codable, Equatable {
    private(set) var packing: [String] = []
    private(set) var checked: Set<String> = []
    private(set) var saved: [Phrase] = []

    // Keep the original display name as the stored key for existing cards and checks.
    private static func key(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    mutating func append(_ items: [String]) {
        var known = Set(packing.map(Self.key))
        for item in items {
            let name = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty, known.insert(Self.key(name)).inserted {
                packing.append(name)
            }
        }
    }

    @discardableResult
    mutating func add(_ input: String) -> [String] {
        let start = packing.count
        let names = input
            .replacingOccurrences(of: #"(?i)(?<!\S)und(?!\S)"#, with: ",", options: .regularExpression)
            .split { $0 == "," || $0.isNewline }
            .map { part in
                part.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!?")))
                    .replacingOccurrences(
                        of: #"(?i)^(?:(?:und|bitte|auch|noch|den|die|das|der|ein|eine|einen)(?:\s+|$))+"#,
                        with: "", options: .regularExpression
                    )
            }
        append(names)
        return Array(packing.dropFirst(start))
    }

    @discardableResult
    mutating func rename(_ item: String, to newName: String) -> Bool {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = Self.key(name)
        guard let index = packing.firstIndex(of: item), !key.isEmpty, name != item,
              !packing.indices.contains(where: { $0 != index && Self.key(packing[$0]) == key })
        else { return false }
        packing[index] = name
        if checked.remove(item) != nil { checked.insert(name) }
        return true
    }

    mutating func remove(_ item: String) {
        packing.removeAll { $0 == item }
        checked.remove(item)
    }

    mutating func check(_ item: String) {
        guard packing.contains(item) else { return }
        if !checked.insert(item).inserted { checked.remove(item) }
    }
    mutating func toggle(_ pair: Phrase) {
        if saved.contains(where: { $0.id == pair.id }) { saved.removeAll { $0.id == pair.id } }
        else { saved.append(pair) }
    }
    mutating func clearList() { packing.removeAll(); checked.removeAll() }
}

struct Session {
    enum Status: Equatable { case home, running, paused, finished, failed }
    private(set) var status: Status = .home
    private(set) var example: Example = .london
    private(set) var generation = 0
    private(set) var index = 0
    private var cues: [Cue] = []
    var current: Cue? { cues.indices.contains(index) ? cues[index] : nil }
    var canContinue: Bool { index + 1 < cues.count }
    var progress: Double { Double(index+1) / Double(max(1, cues.count)) }

    mutating func start(_ example: Example, from source: any DialogueSource) {
        generation &+= 1
        self.example = example
        cues = source.cues(for: example)
        index = 0
        status = cues.isEmpty ? .failed : .running
    }

    /// The audio delegate and timer may race. Only one can consume this generation.
    @discardableResult
    mutating func advance(_ token: Int, success: Bool = true) -> Bool {
        guard generation == token, status == .running else { return false }
        generation &+= 1
        if !success { status = .failed }
        else if canContinue { index += 1 }
        else { status = .finished }
        return true
    }

    mutating func pause() {
        guard status == .running else { return }
        generation &+= 1
        status = .paused
    }
    mutating func replay() {
        guard current != nil else { return }
        generation &+= 1
        status = .running
    }
    mutating func reset() {
        generation &+= 1
        status = .home
        index = 0
        cues.removeAll()
    }
}

/// One impact is not a shake. Require a short sequence of reversals with a quiet period.
struct ShakeDetector {
    private var previous: (time: Double, x: Double, y: Double, z: Double)?
    private var hits = 0
    private var blockedUntil = 0.0

    mutating func sample(at time: Double, x: Double, y: Double, z: Double) -> Bool {
        guard time >= blockedUntil, x*x + y*y + z*z > 2.15 * 2.15 else { return false }
        if let p = previous, time - p.time < 0.33 {
            guard time - p.time >= 0.055, x*p.x + y*p.y + z*p.z < -1.6 else { return false }
            hits += 1
        } else { hits = 1 }
        previous = (time, x, y, z)
        guard hits >= 3 else { return false }
        hits = 0
        previous = nil
        blockedUntil = time + 3.0
        return true
    }
}
