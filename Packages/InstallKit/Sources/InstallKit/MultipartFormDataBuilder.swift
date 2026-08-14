import Foundation

/// A minimal, hand-rolled RFC 7578 multipart/form-data body builder — Apple ships no multipart
/// API, and this project has no third-party HTTP client dependency to lean on (same "hand-roll a
/// focused, tested implementation against a real spec" pattern as the ZIP reader/writer and
/// DER/X.509 encoder). Scoped to exactly what `RelayInstaller` needs — one file field — not a
/// general-purpose multipart library.
public enum MultipartFormDataBuilder {
    public struct Result: Sendable {
        public let contentType: String
        public let body: Data
    }

    /// `boundary` defaults to a fresh random value per call — exposed as a parameter only so
    /// tests can assert against a fixed value.
    public static func build(
        fieldName: String,
        fileName: String,
        fileData: Data,
        mimeType: String = "application/octet-stream",
        boundary: String = "Sideforge-\(UUID().uuidString)"
    ) -> Result {
        var body = Data()
        func append(_ string: String) {
            body.append(Data(string.utf8))
        }

        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"\(fieldName)\"; filename=\"\(fileName)\"\r\n")
        append("Content-Type: \(mimeType)\r\n\r\n")
        body.append(fileData)
        append("\r\n--\(boundary)--\r\n")

        return Result(contentType: "multipart/form-data; boundary=\(boundary)", body: body)
    }
}
