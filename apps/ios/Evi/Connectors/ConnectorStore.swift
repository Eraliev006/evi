import Foundation
import Observation

// Lives in the app until Evi's server can run MCP (task 6.1); then this config moves there.
@Observable
final class ConnectorStore {
    private(set) var servers: [MCPServer] = []
    @ObservationIgnored private let fileURL: URL

    init(fileURL: URL = ConnectorStore.defaultURL) {
        self.fileURL = fileURL
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([MCPServer].self, from: data) {
            servers = saved
        }
    }

    static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "Evi/connectors.json")
    }

    func server(id: MCPServer.ID) -> MCPServer? {
        servers.first { $0.id == id }
    }

    func isAdded(_ entry: CatalogEntry) -> Bool {
        servers.contains { $0.catalogID == entry.id }
    }

    @discardableResult
    func add(_ server: MCPServer) -> MCPServer {
        var server = server
        server.id = UUID()
        server.name = ConfigText.uniqueName(server.name, taken: servers.map(\.name))
        servers.append(server)
        save()
        return server
    }

    func update(_ server: MCPServer) {
        guard let index = servers.firstIndex(where: { $0.id == server.id }), servers[index] != server else { return }
        servers[index] = server
        save()
    }

    func remove(_ id: MCPServer.ID) {
        servers.removeAll { $0.id == id }
        save()
    }

    func importConfig(_ text: String) throws -> [MCPServer] {
        try MCPConfigFile.parse(text).map { add($0) }
    }

    func exportConfig() -> String {
        MCPConfigFile.export(servers)
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(servers).write(to: fileURL, options: .atomic)
        } catch {
            assertionFailure("Couldn't save connectors: \(error)")
        }
    }
}
