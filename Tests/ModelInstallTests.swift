import CryptoKit
import Foundation
import Testing
@testable import LumiTransport

struct ModelInstallTests {
    private let fixture = Data((0..<655_399).map { UInt8(truncatingIfNeeded: $0) })

    private var package: ModelPackage {
        let digest = SHA256.hash(data: fixture).map { String(format: "%02x", $0) }.joined()
        return ModelPackage(stem: "sample", bytes: fixture.count, digest: digest)
    }

    private func withFiles(_ test: (URL, URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("source")
        try fixture.write(to: source)
        try test(source, root.appendingPathComponent("models", isDirectory: true))
    }

    @Test func verifyBeforeOpeningAndPersist() throws {
        let model = package
        try withFiles { source, dir in
            let staging = try model.take(source, in: dir)
            #expect(!FileManager.default.fileExists(atPath: source.path))
            #expect(model.installed(in: dir) == nil)
            let final = try model.install(staging, in: dir)
            #expect(model.installed(in: dir) == final)
            #expect(!FileManager.default.fileExists(atPath: staging.path))
            let data = try Data(contentsOf: final)
            #expect(data == fixture)
        }
    }

    @Test func invalidLengthAndWrongHash() throws {
        let model = package
        try withFiles { source, dir in
            try Data(fixture.dropLast()).write(to: source)
            #expect(throws: RelayFailure.self) { try model.take(source, in: dir) }
            #expect(model.installed(in: dir) == nil)
            var broken = fixture
            broken[300_000] ^= 0x08
            try broken.write(to: source)
            let incoming = try model.take(source, in: dir)
            #expect(throws: RelayFailure.self) { try model.install(incoming, in: dir) }
            #expect(!FileManager.default.fileExists(atPath: incoming.path))
            #expect(model.installed(in: dir) == nil)
        }
    }

    @Test func failedReplacementDoesNotEraseGoodModel() throws {
        let model = package
        try withFiles { source, dir in
            let final = try model.install(model.take(source, in: dir), in: dir)
            let damaged = Data(repeating: 0, count: fixture.count)
            try damaged.write(to: source)
            let incoming = try model.take(source, in: dir)
            #expect(throws: RelayFailure.self) { try model.install(incoming, in: dir) }
            try model.verify(final)
            #expect(throws: RelayFailure.self) { try model.install(final, in: dir) }
            #expect(model.installed(in: dir) == final)
        }
    }

    @Test func setupIsDistinctFromChatAndDraft() throws {
        let request = ModelInstallRequest()
        let data = try Wire.pack(request)
        let received = try Wire.unpack(ModelInstallRequest.self, data)
        #expect(received.id == request.id)
        #expect(received.installModel == ModelPackage.current.digest)
        #expect(throws: (any Error).self) { try Wire.unpack(RelayRequest.self, data) }
        #expect(throws: (any Error).self) { try Wire.unpack(WatchDraft.self, data) }
    }
}
