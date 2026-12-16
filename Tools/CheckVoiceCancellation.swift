#if os(macOS)
import Foundation
import os

// Compile with the shipping WatchVoice and DeviceStartup. Match WCSession's
// unannotated Objective-C reply blocks and invoke them off the main queue.
final class WCSession: NSObject, WatchVoiceTransport, Sendable {
    enum Scenario: CaseIterable { case rejected, transportError, interrupted, expired, inactive }
    struct State {
        var scenario: Scenario
        var pages = [Int]()
        var responseDelivered = false
        var lateReply: DispatchWorkItem?
    }
    static var `default`: any WatchVoiceTransport { instance }
    static let instance = WCSession()
    let state = OSAllocatedUnfairLock(uncheckedState: State(scenario: .rejected))
    var activationState: TestActivation {
        state.withLockUnchecked { $0.scenario == .inactive ? .inactive : .activated }
    }
    var isReachable: Bool { true }

    func sendMessageData(_ data: Data, replyHandler: ((Data) -> Void)?, errorHandler: ((Error) -> Void)?) {
        let request = try! Wire.unpack(VoiceRequest.self, data)
        precondition(request.valid && activationState == .activated)
        let scenario = state.withLockUnchecked {
            $0.pages.append(request.page)
            return $0.scenario
        }
        let callback = DispatchWorkItem {
            dispatchPrecondition(condition: .notOnQueue(.main))
            if scenario == .transportError { errorHandler?(CancellationError()) }
            else { replyHandler?(Data()) }
            if request.page == -1 {
                self.state.withLockUnchecked { $0.responseDelivered = true }
            }
        }
        if request.page == 0 && (scenario == .interrupted || scenario == .expired) {
            state.withLockUnchecked { $0.lateReply = callback }
            return
        }
        DispatchQueue.global().async(execute: callback)
    }
}

extension WatchVoice {
    nonisolated static func decode(_ encoded: Data) throws -> Data {
        fatalError("A cancellation must not start a decoder")
    }
}

@main
struct CheckVoiceCancellation {
    @MainActor static func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<500 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        fatalError("Missing control message")
    }

    @MainActor static func main() async throws {
        let link = WCSession.instance
        for scenario in WCSession.Scenario.allCases {
            link.state.withLockUnchecked { $0 = .init(scenario: scenario) }
            let request = VoiceRequest(session: UUID(), style: "F1", text: "Test", language: "de-DE", tempo: 0)
            let task = Task { try await WatchVoice.render(request) }
            if scenario == .interrupted {
                try await wait { link.state.withLockUnchecked { $0.lateReply != nil } }
                task.cancel()
            }
            guard case .failure(let error) = await task.result else { fatalError("Unexpected success") }
            if scenario == .expired { precondition(error is StartupTimeout) }
            if scenario == .interrupted { precondition(error is CancellationError) }
            if scenario != .inactive {
                try await wait { link.state.withLockUnchecked { $0.responseDelivered } }
            }
            let late = link.state.withLockUnchecked { state in
                precondition(state.pages == (scenario == .inactive ? [] : [0, -1]))
                return state.lateReply
            }
            if let late {
                await withCheckedContinuation { pending in
                    late.notify(queue: .global()) { @Sendable in pending.resume() }
                    DispatchQueue.global().async(execute: late)
                }
            }
        }
        print("5 Watch cancellation paths passed. No device, decoder, microphone or playback.")
    }
}
#endif
