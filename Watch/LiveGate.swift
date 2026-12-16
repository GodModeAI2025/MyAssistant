import Foundation

/// Consumes 40 ms windows from the watch. The leading 240 ms stay in memory
/// so waiting for a real onset doesn't remove the first consonant.
struct LiveGate {
    struct Update {
        var starts = false
        var send: Data?
        var ends = false
        var cutShort = false
        var trailing = 0
    }

    private var noise = -58.0
    private var strong = 0
    private var leading: [Data] = []
    private var pending = Data()
    private var duration = 0
    private var silence = 0
    private(set) var listening = false

    mutating func clear() {
        strong = 0
        leading.removeAll(keepingCapacity: true)
        pending.removeAll(keepingCapacity: true)
        duration = 0
        silence = 0
        listening = false
    }

    var threshold: Double { min(-29, max(-48, noise + 11)) }

    mutating func update(_ frame: Data, power: Double, speaking: Bool, pause: Int,
                         trigger: LiveTrigger = .automatic) -> Update {
        var event = Update()
        if !listening {
            leading.append(frame)
            if leading.count > 6 { leading.removeFirst() }
            if power > (speaking ? min(-23, threshold + 8) : threshold) {
                strong += 1
            } else {
                strong = 0
                if !speaking { noise += (max(-74, power) - noise) * 0.1 }
            }
            guard trigger.starts(strong: strong, speaking: speaking) else { return event }
            listening = true
            event.starts = true
            for slice in leading { pending.append(slice) }
            duration = leading.count * 40
            leading.removeAll(keepingCapacity: true)
        } else {
            pending.append(frame)
            duration += 40
            silence = power >= threshold - 5 ? 0 : silence + 40
        }
        if duration >= 24_000 && trigger.discardAtLimit(silence: silence) {
            // Do not commit half of a sentence as a list-changing command.
            event.cutShort = true
            clear()
            return event
        }
        event.ends = trigger.ends(silence: silence, pause: pause) || duration >= 24_000
        event.trailing = silence
        if pending.count >= frame.count * 3 || event.ends {
            event.send = pending
            pending = Data()
        }
        if event.ends { clear() }
        return event
    }
}
