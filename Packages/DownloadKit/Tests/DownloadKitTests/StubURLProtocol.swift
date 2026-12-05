import Foundation

/// Intercepts `URLSession` requests with fixed, per-URL responses — confirmed empirically (a
/// standalone script, not assumed) that this works transparently for `URLSessionDownloadTask`,
/// not just data tasks, so `URLSessionDownloadManagerTests` can exercise the real download code
/// path without touching the network.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    struct Response {
        let statusCode: Int
        let data: Data
        let contentType: String?
    }

    private static let lock = NSLock()
    // Manually guarded by `lock` on every access below — the compiler can't verify that itself,
    // hence `nonisolated(unsafe)` rather than a concurrency-safety error.
    private nonisolated(unsafe) static var responses: [URL: Response] = [:]

    static func stub(url: URL, statusCode: Int = 200, contentType: String? = nil, data: Data) {
        lock.lock()
        defer { lock.unlock() }
        responses[url] = Response(statusCode: statusCode, data: data, contentType: contentType)
    }

    static func reset() {
        lock.lock()
        defer { lock.unlock() }
        responses = [:]
    }

    private static func response(for url: URL) -> Response? {
        lock.lock()
        defer { lock.unlock() }
        return responses[url]
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let stubbed = Self.response(for: url) else {
            client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist))
            return
        }
        let httpResponse = HTTPURLResponse(
            url: url,
            statusCode: stubbed.statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: stubbed.contentType.map { ["Content-Type": $0] }
        )!
        client?.urlProtocol(self, didReceive: httpResponse, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stubbed.data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
