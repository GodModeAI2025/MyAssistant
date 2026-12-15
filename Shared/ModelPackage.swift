import CryptoKit
import Foundation

/// Only immutable model data travels between devices. The inference code is part of the signed app.
struct ModelPackage: Sendable {
    let stem: String
    let bytes: Int
    let digest: String
    static let current = ModelPackage(
        stem: "LFM2.5-350M-QAD-Q4_0",
        bytes: 219_312_832,
        digest: "3d10b6ab8fc91a919534b9558e266255aca0bbc7f6d015963599aa9e74e05b1d"
    )

    var fileName: String { stem + ".gguf" }
    var folder: URL {
        URL.applicationSupportDirectory.appendingPathComponent("WatchModels", isDirectory: true)
    }
    var bundled: URL? {
        guard let url = Bundle.main.url(forResource: stem, withExtension: "gguf", subdirectory: "WatchModel"),
              matchesSize(url) else { return nil }
        return url
    }
    var source: URL {
        URL(string: "https://huggingface.co/LiquidAI/LFM2.5-350M-GGUF/resolve/657e078c94084481950a2d555a941481f715536b/" + fileName)!
    }

    private func matchesSize(_ url: URL) -> Bool {
        // A system download may reuse a temporary URL. Do not retain an earlier size.
        var current = url
        current.removeAllCachedResourceValues()
        guard let values = try? current.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        else { return false }
        return values.isRegularFile == true && values.isSymbolicLink != true && values.fileSize == bytes
    }

    func installed(in folder: URL) -> URL? {
        let url = folder.appendingPathComponent(digest + ".gguf")
        return matchesSize(url) ? url : nil
    }

    /// WCSession and URLSession own their temporary URLs only until the delegate returns.
    /// The caller must take ownership synchronously. A staged file is never used for inference.
    func take(_ temporary: URL, in folder: URL) throws -> URL {
        guard matchesSize(temporary) else {
            throw RelayFailure("Die Modelldatei ist unvollständig. Bitte noch einmal übertragen.")
        }
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(watchOS)
        var directory = folder
        var policy = URLResourceValues()
        policy.isExcludedFromBackup = true
        try directory.setResourceValues(policy)
        #endif
        let staging = folder.appendingPathComponent(UUID().uuidString + ".incoming")
        try manager.moveItem(at: temporary, to: staging)
        return staging
    }

    /// Bound working memory independently of the size of the weights.
    func verify(_ file: URL) throws {
        guard matchesSize(file) else { throw RelayFailure("Die Modelldatei ist unvollständig.") }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 256 * 1024), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk)
        }
        let actual = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard actual == digest else {
            throw RelayFailure("Die Prüfsumme stimmt nicht. Bitte das Modell erneut laden.")
        }
    }

    /// Commit only after verification, in the same directory, so an interruption never
    /// leaves an incomplete .gguf at the path passed to the native model.
    @discardableResult
    func install(_ staging: URL, in folder: URL) throws -> URL {
        let manager = FileManager.default
        guard staging.pathExtension == "incoming",
              staging.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL else {
            throw RelayFailure("Ungültige Übertragungsdatei.")
        }
        defer { try? manager.removeItem(at: staging) }
        try verify(staging)
        try Task.checkCancellation()
        let final = folder.appendingPathComponent(digest + ".gguf")
        if manager.fileExists(atPath: final.path) {
            _ = try manager.replaceItemAt(final, withItemAt: staging)
        } else {
            try manager.moveItem(at: staging, to: final)
        }
        return final
    }
}

/// A distinct envelope avoids interpreting a model request as text or as a draft.
struct ModelInstallRequest: Codable, Sendable {
    let id: UUID
    let installModel: String
    init() {
        id = UUID()
        installModel = ModelPackage.current.digest
    }
}
