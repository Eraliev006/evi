import Foundation
import Synchronization

nonisolated final class StubURLProtocol: URLProtocol {
    typealias Handler = @Sendable (URLRequest) throws -> (status: Int, body: Data)

    private static let handlers = Mutex<[String: Handler]>([:])
    private static let captured = Mutex<[String: [URLRequest]]>([:])
    private static let registration: Void = { URLProtocol.registerClass(StubURLProtocol.self) }()

    static func serve(_ handler: @escaping Handler) -> String {
        _ = registration
        let host = "\(UUID().uuidString.lowercased()).stub.test"
        handlers.withLock { $0[host] = handler }
        return host
    }

    // The chat API: POST /c creates a chat, everything below /c/... is a message request.
    static func serveChat(
        id: String = UUID().uuidString.lowercased(),
        create: Handler? = nil,
        reply: @escaping Handler
    ) -> String {
        serve { request in
            if request.url?.path() == "/c" {
                return try create?(request) ?? (201, Data(#"{"id":"\#(id)"}"#.utf8))
            }
            return try reply(request)
        }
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
        let reply: (status: Int, body: Data)
        do {
            reply = try handler(request)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
            return
        }
        if let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: nil) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: reply.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
