import Foundation
import Testing
@testable import LumiTransport

@MainActor
struct TemporaryInputTests {
    private let words = Data("Über den Dächern".utf8)

    @Test func readableByBothReadersUntilReturn() async throws {
        let path = try await TemporaryInput.withFile(words, extension: "txt") { url async throws -> String in
            #expect(try Data(contentsOf: url) == words)
            await Task.yield()
            #expect(try Data(contentsOf: url) == words)
            return url.path
        }
        #expect(!FileManager.default.fileExists(atPath: path))
    }

    @Test func failureCleansUpAndPreservesTheCause() async throws {
        var path: String?
        do {
            try await TemporaryInput.withFile(words, extension: "txt") { url in
                path = url.path
                #expect(try Data(contentsOf: url) == words)
                throw RelayFailure("Lesefehler")
            }
            Issue.record("Expected reader error")
        } catch let error as RelayFailure {
            #expect(error.message == "Lesefehler")
        }
        let name = try #require(path)
        #expect(!FileManager.default.fileExists(atPath: name))
    }

    @Test func cancelledReadCannotReturnStaleData() async throws {
        var path: String?
        let task = Task { @MainActor in
            try await TemporaryInput.withFile(words, extension: "txt") { url in
                path = url.path
                withUnsafeCurrentTask { $0?.cancel() }
                return try Data(contentsOf: url)
            }
        }
        do {
            _ = try await task.value
            Issue.record("Expected cancellation")
        } catch is CancellationError {}
        let name = try #require(path)
        #expect(!FileManager.default.fileExists(atPath: name))
    }
}
