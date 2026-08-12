import CryptoKit
import Foundation

/// Hashing helpers shared across modules that need file provenance (GuardKit's HashAnalyzer,
/// SigningKit's pre/post-signing hashes). Streams the file rather than loading it fully into
/// memory, since IPAs can be large.
public enum Hashing {
    public struct Failure: SideforgeError {
        public let userFacingMessage: String
        public let technicalDetail: String?
    }

    /// SHA-256 of a file's contents, as a lowercase hex string.
    public static func sha256(ofFileAt url: URL, chunkSize: Int = 1 << 20) throws -> String {
        guard let stream = InputStream(url: url) else {
            throw Failure(
                userFacingMessage: "Couldn't read the file to calculate its hash.",
                technicalDetail: "InputStream(url:) failed for \(url.path)"
            )
        }
        stream.open()
        defer { stream.close() }

        var hasher = SHA256()
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        while stream.hasBytesAvailable {
            let bytesRead = stream.read(&buffer, maxLength: chunkSize)
            if bytesRead < 0 {
                throw Failure(
                    userFacingMessage: "Reading the file failed while calculating its hash.",
                    technicalDetail: stream.streamError?.localizedDescription
                )
            }
            if bytesRead == 0 { break }
            hasher.update(data: Data(buffer[0..<bytesRead]))
        }

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// SHA-256 of in-memory data, as a lowercase hex string. Prefer the file-based overload for
    /// anything IPA-sized.
    public static func sha256(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
