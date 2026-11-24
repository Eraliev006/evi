import Foundation
import Testing
@testable import Evi

@Suite struct ChatClientPingTests {
    @Test func closedLocalPortIsUnreachable() async throws {
        let url = try #require(URL(string: "http://127.0.0.1:1"))

        #expect(await ChatClient(baseURL: url).ping() == false)
    }

    @Test func unknownHostIsUnreachable() async throws {
        let url = try #require(URL(string: "http://evi-does-not-exist.invalid"))

        #expect(await ChatClient(baseURL: url).ping() == false)
    }

    @Test(arguments: [200, 404, 500])
    func anyHTTPAnswerCountsAsReachable(status: Int) async throws {
        let host = StubURLProtocol.serve { _ in (status, Data()) }
        let url = try #require(URL(string: "http://\(host):8080"))

        #expect(await ChatClient(baseURL: url).ping())

        let request = try #require(StubURLProtocol.requests(to: host).first)
        #expect(request.httpMethod == "GET")
        #expect(request.url == url)
        #expect(request.timeoutInterval == 3)
    }
}
