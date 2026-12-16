import Foundation
import os
import Testing
@testable import LumiTransport

/// Exercises scheduling with integers only. No inputs, devices or audio frameworks.
@Suite(.serialized) @MainActor
struct DeviceStartupTests {
    private func drain() async {
        await withCheckedContinuation { back in DeviceLane.queue.async { back.resume() } }
        await Task.yield()
        await withCheckedContinuation { back in DeviceLane.queue.async { back.resume() } }
    }

    @Test func aMissingCallbackDoesNotKeepTheStartPending() async {
        let start = DeviceStartup<Int>()
        await #expect(throws: StartupTimeout.self) {
            _ = try await start.run(timeout: .milliseconds(90)) { _ in }
        }
        #expect(start.cancelled)
    }

    @Test func cancellingTheCallerEndsTheWait() async {
        let job = DeviceStartup<Int>()
        let (began, signal) = AsyncStream<Void>.makeStream()
        let task = Task {
            try await job.run(timeout: .seconds(2)) { _ in
                signal.yield()
                signal.finish()
            }
        }
        for await _ in began { break }
        task.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(job.cancelled)
    }

    @Test func neverOpenAnInputAfterStop() async {
        let start = DeviceStartup<Int>()
        start.cancel()
        let opened = OSAllocatedUnfairLock(initialState: false)
        await #expect(throws: CancellationError.self) {
            _ = try await start.run(timeout: .seconds(1)) { done in
                opened.withLock { $0 = true }
                done(.success(33))
            }
        }
        await drain()
        #expect(!opened.withLock { $0 })
    }

    @Test func stopDoesNotWaitForSynchronousWorkAndDisposesItsLateResult() async throws {
        let start = DeviceStartup<Int>()
        let (began, entered) = AsyncStream<Void>.makeStream()
        let (disposed, end) = AsyncStream<Int>.makeStream()
        let finish = DispatchSemaphore(value: 0)
        let task = Task {
            try await start.run(timeout: .seconds(2), discard: { value in
                end.yield(value)
                end.finish()
            }) { done in
                entered.yield()
                entered.finish()
                let result = finish.wait(timeout: .now() + .seconds(2))
                done(.success(result == .success ? 42 : -1))
            }
        }
        for await _ in began { break }
        start.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        finish.signal()
        let deadline = Task { try? await Task.sleep(for: .seconds(2)); end.finish() }
        var values: [Int] = []
        for await value in disposed { values.append(value) }
        deadline.cancel()
        #expect(values == [42])
        let retry = try await DeviceStartup<Int>().run(timeout: .seconds(1)) { $0(.success(7)) }
        #expect(retry == 7)
    }

    @Test func anIndependentPermissionCanFinishWhileHardwareIsBlocked() async {
        let signal = DispatchSemaphore(value: 0)
        let (began, entered) = AsyncStream<Void>.makeStream()
        DeviceLane.queue.async {
            entered.yield()
            entered.finish()
            _ = signal.wait(timeout: .now() + .seconds(2))
        }
        defer { signal.signal() }
        for await _ in began { break }
        let value = try? await DeviceStartup<Int>().requestAccess(timeout: .milliseconds(350)) { $0(.success(19)) }
        #expect(value == 19)
    }

    @Test func aQueuedStartCannotRunAfterItsDeadline() async {
        let queue = DispatchQueue(label: "lumi.test.blocked")
        let release = DispatchSemaphore(value: 0)
        let opened = OSAllocatedUnfairLock(initialState: false)
        queue.async { _ = release.wait(timeout: .now() + .seconds(2)) }
        let attempt = DeviceStartup<Int>()
        await #expect(throws: StartupTimeout.self) {
            _ = try await attempt.run(timeout: .milliseconds(90), on: queue) { done in
                opened.withLock { $0 = true }
                done(.success(12))
            }
        }
        release.signal()
        await withCheckedContinuation { back in queue.async { back.resume() } }
        #expect(!opened.withLock { $0 })
    }

    @Test func errorsReachTheCallerWithoutWaitingForExpiry() async {
        enum Problem: Error { case busy }
        await #expect(throws: Problem.self) {
            _ = try await DeviceStartup<Int>().run(timeout: .seconds(1)) { _ in throw Problem.busy }
        }
    }
}
