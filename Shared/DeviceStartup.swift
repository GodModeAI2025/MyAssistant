import Foundation
import os

/// Device configuration, I/O startup and teardown can block. Use a serial GCD
/// queue so a synchronous framework call cannot take over the UI or a Swift
/// cooperative executor. In particular, never wait on this queue from a view.
enum DeviceLane {
    static let queue = DispatchQueue(label: "lumi.device.io", qos: .userInitiated)
}

struct StartupTimeout: LocalizedError {
    var errorDescription: String? { "Der Start dauert zu lange. Bitte versuche es erneut." }
}

/// A single use, cancellable bridge to an external operation. Do not retain a
/// checked continuation in the system callback. A callback may never arrive.
/// Cancellation and expiry complete the caller immediately on the main actor.
@MainActor
final class DeviceStartup<Value: Sendable> {
    typealias Completion = @Sendable (Result<Value, Error>) -> Void
    private let invalid = OSAllocatedUnfairLock(initialState: false)
    private var waiting: CheckedContinuation<Value, Error>?
    private var timer: Task<Void, Never>?
    private var began = false

    nonisolated var cancelled: Bool { invalid.withLock { $0 } }

    /// A permission prompt is independent of route teardown. A stalled I/O
    /// queue must never hold up a response to a system permission dialog.
    func requestAccess(timeout: Duration = .seconds(45),
                       start: @escaping @Sendable (@escaping Completion) -> Void) async throws -> Value {
        try await run(timeout: timeout, on: .global(qos: .userInitiated), start: start)
    }

    func run(timeout: Duration, on queue: DispatchQueue = DeviceLane.queue,
             discard: @escaping @Sendable (Value) -> Void = { _ in },
             start: @escaping @Sendable (@escaping Completion) throws -> Void) async throws -> Value {
        try Task.checkCancellation()
        guard !began, !cancelled else { throw CancellationError() }
        began = true
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { pending in
                waiting = pending
                timer = Task { [weak self] in
                    do { try await Task.sleep(for: timeout) } catch { return }
                    self?.cancel(StartupTimeout())
                }
                let complete: Completion = { [weak self] result in
                    Task { @MainActor in
                        if let self, self.accept(result) { return }
                        // A resource may have finished opening after Stop.
                        if case let .success(value) = result {
                            DeviceLane.queue.async { discard(value) }
                        }
                    }
                }
                queue.async { [weak self] in
                    guard let self, !self.cancelled else { return }
                    do { try start(complete) }
                    catch { complete(.failure(error)) }
                }
                if cancelled || Task.isCancelled { cancel() }
            }
        } onCancel: {
            self.invalid.withLock { $0 = true }
            Task { @MainActor in self.cancel() }
        }
    }

    private func accept(_ result: Result<Value, Error>) -> Bool {
        guard let waiting, !cancelled else { return false }
        self.waiting = nil
        timer?.cancel()
        timer = nil
        waiting.resume(with: result)
        return true
    }

    func cancel(_ reason: Error = CancellationError()) {
        invalid.withLock { $0 = true }
        timer?.cancel()
        timer = nil
        let pending = waiting
        waiting = nil
        pending?.resume(throwing: reason)
    }
}
