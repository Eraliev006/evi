import Foundation
import Testing
@testable import Evi

@Suite struct MCPConfigFileTests {
    @Test func readsTheCommonLayout() throws {
        let servers = try MCPConfigFile.parse("""
        {"mcpServers": {
          "fetch": {"command": "uvx", "args": ["mcp-server-fetch"]},
          "remote": {"url": "https://example.com/mcp", "headers": {"Authorization": "Bearer x"}}
        }}
        """)

        #expect(servers.map(\.name) == ["fetch", "remote"])
        #expect(servers[0].transport == .local(command: "uvx", args: ["mcp-server-fetch"], env: [:]))
        #expect(servers[1].transport == .remote(url: URL(string: "https://example.com/mcp")!, headers: ["Authorization": "Bearer x"]))
    }

    @Test func readsVSCodeLayout() throws {
        let servers = try MCPConfigFile.parse(#"{"servers": {"memory": {"command": "npx", "args": ["-y", "pkg"]}}}"#)
        #expect(servers.first?.name == "memory")
    }

    @Test func rejectsEmptyAndIncompleteConfigs() {
        #expect(throws: MCPConfigFile.ImportError.self) { try MCPConfigFile.parse(#"{"mcpServers": {}}"#) }
        #expect(throws: MCPConfigFile.ImportError.self) { try MCPConfigFile.parse(#"{"mcpServers": {"broken": {}}}"#) }
        #expect(throws: (any Error).self) { try MCPConfigFile.parse("not json") }
    }

    @Test func exportRoundTrips() throws {
        let original = [
            MCPServer(name: "github", transport: .local(command: "npx", args: ["-y", "x"], env: ["TOKEN": "1"])),
            MCPServer(name: "web", transport: .remote(url: URL(string: "https://a.b/mcp")!, headers: [:])),
        ]

        let text = MCPConfigFile.export(original)
        let parsed = try MCPConfigFile.parse(text)

        #expect(text.contains("\"mcpServers\""))
        #expect(text.contains("https://a.b/mcp"))
        #expect(parsed.map(\.transport) == original.map(\.transport))
    }
}

@Suite struct ConfigTextTests {
    @Test func linesDropBlanksAndSpaces() {
        #expect(ConfigText.lines("  -y \n\n @pkg/server  \n") == ["-y", "@pkg/server"])
    }

    @Test func pairsSplitOnTheFirstSeparatorOnly() {
        let env = ConfigText.pairs("TOKEN=a=b\nBROKEN\n =nokey\nPATH = /bin", separator: "=")
        #expect(env == ["TOKEN": "a=b", "PATH": "/bin"])

        let headers = ConfigText.pairs("Authorization: Bearer x:y", separator: ":")
        #expect(headers == ["Authorization": "Bearer x:y"])
    }

    @Test func formatIsSortedAndReadable() {
        #expect(ConfigText.format(["B": "2", "A": "1"], separator: "=") == "A=1\nB=2")
    }

    @Test func uniqueNameCountsUp() {
        #expect(ConfigText.uniqueName("fetch", taken: []) == "fetch")
        #expect(ConfigText.uniqueName("fetch", taken: ["fetch", "fetch 2"]) == "fetch 3")
    }
}

@Suite struct ConnectorStoreTests {
    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "connectors-\(UUID().uuidString).json")
    }

    @Test func addedServersSurviveRelaunch() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = ConnectorStore(fileURL: url)
        let fetch = try #require(CatalogEntry.all.first { $0.id == "fetch" })

        store.add(fetch.template)
        store.add(fetch.template)
        let reloaded = ConnectorStore(fileURL: url)

        #expect(reloaded.servers.map(\.name) == ["fetch", "fetch 2"])
        #expect(reloaded.isAdded(fetch))
        #expect(Set(reloaded.servers.map(\.id)).count == 2)
    }

    @Test func updateAndRemovePersist() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = ConnectorStore(fileURL: url)
        var server = store.add(MCPServer(name: "x", transport: .local(command: "node", args: [], env: [:])))

        server.isEnabled = false
        store.update(server)
        #expect(ConnectorStore(fileURL: url).servers.first?.isEnabled == false)

        store.remove(server.id)
        #expect(ConnectorStore(fileURL: url).servers.isEmpty)
    }

    @Test func importAddsEveryServer() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let store = ConnectorStore(fileURL: url)

        let added = try store.importConfig(#"{"mcpServers": {"a": {"command": "x"}, "b": {"command": "y"}}}"#)

        #expect(added.count == 2)
        #expect(store.servers.count == 2)
    }

    @Test func catalogToolsDefaultToAskForWrites() {
        let writes = CatalogEntry.all.flatMap(\.template.tools).filter { $0.name.hasPrefix("write") || $0.name.hasPrefix("create") || $0.name.hasPrefix("delete") || $0.name.hasPrefix("move") }
        #expect(!writes.isEmpty)
        #expect(writes.allSatisfy { $0.permission == .ask })
    }
}
