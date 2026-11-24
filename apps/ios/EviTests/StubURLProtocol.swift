import Foundation
import Synchronization

nonisolated final class StubURLProtocol: URLProtocol {
    typealias Handler = @Sendable (URLRequest) -> (status: Int, body: Data)

    private static let handlers = Mutex<[String: Handler]>([:])
    private static let captured = Mutex<[String: [URLRequest]]>([:])
    private static let registration: Void = { URLProtocol.registerClass(StubURLProtocol.self) }()

    static func serve(_ handler: @escaping Handler) -> String {
        _ = registration
        let host = "\(UUID().uuidString.lowercased()).stub.test"
        handlers.withLock { $0[host] = handler }
        return host
    }

    static func requests(to host: String) -> [URLRequest] {
        captured.withLock { $0[host] ?? [] }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host()?.hasSuffix(".stub.test") == true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let host = url.host(),
              let handler = Self.handlers.withLock({ $0[host] }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }
        Self.captured.withLock { $0[host, default: []].append(request) }
        let reply = handler(request)
        if let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: nil) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: reply.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
