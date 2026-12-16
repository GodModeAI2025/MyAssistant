#if os(macOS)
import Foundation
import os

// Compile the shipping session controller with only Foundation and these
// control messages. No device frameworks, permissions, samples or playback.
let AVAudioSessionInterruptionTypeKey = "event"
let AVAudioSessionRouteChangeReasonKey = "route"

enum TestFailure: Error { case unavailable }

final class AVAudioSession: Sendable {
    enum Category: Sendable { case record, playAndRecord, playback }
    enum Mode: Sendable { case `default`, voiceChat }
    struct CategoryOptions: OptionSet, Sendable { let rawValue: Int }
    enum SetActiveOptions: Sendable { case notifyOthersOnDeactivation }
    enum InterruptionType: UInt { case began = 1 }
    enum RouteChangeReason: UInt { case oldDeviceUnavailable = 2 }
    static let interruptionNotification = Notification.Name("interruption")
    static let routeChangeNotification = Notification.Name("changed")
    static let mediaServicesWereLostNotification = Notification.Name("lost")
    static let mediaServicesWereResetNotification = Notification.Name("reset")
    typealias Reply = @Sendable (Bool, Error?) -> Void

    struct State {
        var waiting: [Reply] = []
        var holdNext = false
        var checkOpen = false
        var checkClose = false
        var blocked = Set<String>()
        var opens = 0
        var closes = 0
    }

    private static let instance = AVAudioSession()
    static func sharedInstance() -> AVAudioSession { instance }
    let state = OSAllocatedUnfairLock(initialState: State())

    // The dependency can return as soon as the UI handles a posted event.
    // If the caller monopolises that executor, bound the wait and record it.
    private func requireResponsiveUI(_ stage: String) {
        let signal = DispatchSemaphore(value: 0)
        Task { @MainActor in signal.signal() }
        if signal.wait(timeout: .now() + .milliseconds(500)) == .timedOut {
            _ = state.withLock { $0.blocked.insert(stage) }
        }
    }

    func setCategory(_ category: Category, mode: Mode, options: CategoryOptions) throws {
        if state.withLock({ $0.checkOpen }) { requireResponsiveUI("open") }
    }

    func setActive(_ active: Bool, options: SetActiveOptions) throws {
        precondition(!active)
        if state.withLock({ $0.checkClose }) { requireResponsiveUI("close") }
        state.withLock { $0.closes += 1 }
    }

    func activate(options: [Int], completionHandler: @escaping Reply) {
        let hold = state.withLock { s in
            s.opens += 1
            if !s.holdNext { return false }
            s.holdNext = false
            s.waiting.append(completionHandler)
            return true
        }
        if !hold { completionHandler(true, nil) }
    }
}

@main
struct CheckWatchStart {
    @MainActor static func wait(_ test: () -> Bool) async -> Bool {
        let until = ContinuousClock.now.advanced(by: .seconds(1))
        while !test() && ContinuousClock.now < until { try? await Task.sleep(for: .milliseconds(3)) }
        return test()
    }

    @MainActor static func main() async throws {
        let driver = AVAudioSession.sharedInstance()
        let state = driver.state
        let control = WatchTurnAudio()
        var failures: [String] = []
        func check(_ ok: Bool, _ label: String) {
            print(ok ? "PASS" : "FAIL", label)
            if !ok { failures.append(label) }
        }
        state.withLock { $0.checkOpen = true; $0.checkClose = true }
        try await control.begin(.record) { _ in }
        control.end()
        let closed = await wait { state.withLock { $0.closes == 1 } }
        check(!state.withLock { $0.blocked.contains("open") }, "main actor responsive during setup")
        check(closed && !state.withLock { $0.blocked.contains("close") }, "main actor responsive during cleanup")

        state.withLock { $0.checkOpen = false; $0.checkClose = false; $0.holdNext = true }
        var discarded = false
        var revived = false
        let first = Task { @MainActor in
            do {
                try await control.begin(.record) { _ in }
                revived = true
            } catch { discarded = true }
        }
        guard await wait({ state.withLock { !$0.waiting.isEmpty } }) else { throw TestFailure.unavailable }
        control.end()
        var ready = false
        let second = Task { @MainActor in
            try await control.begin(.playAndRecord) { _ in }
            ready = true
        }
        let reopened = await wait { ready && discarded }
        check(reopened, "cancel and reopen without an earlier callback")
        let closeCount = state.withLock { $0.closes }
        let previous = state.withLock { $0.waiting.removeFirst() }
        previous(true, nil)
        await first.value
        try await second.value
        check(!revived && ready, "a late result cannot revive an earlier attempt")
        await Task.yield()
        await withCheckedContinuation { back in DeviceLane.queue.async { back.resume() } }
        if reopened {
            check(state.withLock { $0.closes } == closeCount, "a late result leaves the current session active")
        }
        control.end()
        state.withLock { $0.holdNext = true }
        var expired = false
        do {
            try await control.begin(.record) { _ in }
        } catch is StartupTimeout {
            expired = true
        }
        check(expired, "missing response expires without UI input")
        let delayed = state.withLock { $0.waiting.removeFirst() }
        delayed(true, nil)
        try await control.begin(.record) { _ in }
        var interrupted = false
        try await control.begin(.playAndRecord) { reason in
            if case .interrupted = reason { interrupted = true }
        }
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil,
                                        userInfo: [AVAudioSessionInterruptionTypeKey: UInt(1)])
        check(await wait { interrupted }, "the replacement session receives its own interruption")
        control.end()

        // Queue an interruption on an old generation, then replace it before
        // the main actor can handle it. Neither controller should receive it.
        var obsoleteEvents = 0
        try await control.begin(.playAndRecord) { _ in obsoleteEvents += 1 }
        NotificationCenter.default.post(name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
        control.end()
        let next = WatchTurnAudio()
        var lost = 0
        try await next.begin(.record) { reason in
            if case .routeLost = reason { lost += 1 }
        }
        NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: nil,
                                         userInfo: [AVAudioSessionRouteChangeReasonKey: UInt(2)])
        check(await wait { lost == 1 }, "only the current session receives a route loss")
        check(obsoleteEvents == 0, "queued interruptions are ignored after stop")
        next.end()

        let persisted = await WatchTurnAudio.waitForForeground { true }
        check(persisted, "permission returns to a visible screen")
        let hidden = Task { @MainActor in await WatchTurnAudio.waitForForeground { false } }
        hidden.cancel()
        check(!(await hidden.value), "no start after leaving the screen")
        if !failures.isEmpty { exit(1) }
        print("Watch startup control checks passed. No device or media framework loaded.")
    }
}
#endif
