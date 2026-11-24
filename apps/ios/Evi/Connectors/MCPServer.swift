import Foundation

enum ToolPermission: String, Codable, CaseIterable, Identifiable {
    case ask, allow, off

    var id: Self { self }

    var title: String {
        switch self {
        case .ask: "Ask first"
        case .allow: "Always allow"
        case .off: "Off"
        }
    }
}

struct MCPTool: Codable, Equatable, Identifiable {
    var name: String
    var summary: String
    var permission: ToolPermission

    var id: String { name }
}

enum MCPTransport: Codable, Equatable {
    case local(command: String, args: [String], env: [String: String])
    case remote(url: URL, headers: [String: String])

    var title: String {
        switch self {
        case .local: "Local command"
        case .remote: "Remote server"
        }
    }
}

struct MCPServer: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var transport: MCPTransport
    var isEnabled = true
    var tools: [MCPTool] = []
    var catalogID: String?
}

// The `mcp.json` format VS Code and most MCP clients share, so a setup can move between them.
enum MCPConfigFile {
    enum ImportError: LocalizedError {
        case noServers
        case incomplete(String)

        var errorDescription: String? {
            switch self {
            case .noServers: "No servers found. Paste JSON with an \"mcpServers\" or \"servers\" object."
            case .incomplete(let name): "“\(name)” needs either a command or a url."
            }
        }
    }

    private struct Entry: Codable {
        var command: String?
        var args: [String]?
        var env: [String: String]?
        var url: String?
        var headers: [String: String]?
    }

    private struct Root: Codable {
        var mcpServers: [String: Entry]?
        var servers: [String: Entry]?
    }

    static func parse(_ text: String) throws -> [MCPServer] {
        let root = try JSONDecoder().decode(Root.self, from: Data(text.utf8))
        guard let entries = root.mcpServers ?? root.servers, !entries.isEmpty else { throw ImportError.noServers }
        return try entries.keys.sorted().map { name in
            let entry = entries[name]!
            if let command = entry.command, !command.isEmpty {
                return MCPServer(name: name, transport: .local(command: command, args: entry.args ?? [], env: entry.env ?? [:]))
            }
            if let text = entry.url, let url = URL(string: text), url.scheme != nil {
                return MCPServer(name: name, transport: .remote(url: url, headers: entry.headers ?? [:]))
            }
            throw ImportError.incomplete(name)
        }
    }

    static func export(_ servers: [MCPServer]) -> String {
        var entries: [String: Entry] = [:]
        for server in servers {
            switch server.transport {
            case .local(let command, let args, let env):
                entries[server.name] = Entry(command: command, args: args, env: env.isEmpty ? nil : env)
            case .remote(let url, let headers):
                entries[server.name] = Entry(url: url.absoluteString, headers: headers.isEmpty ? nil : headers)
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = (try? encoder.encode(Root(mcpServers: entries))) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}

// The editor shows arguments one per line and pairs as `KEY=value`, which avoids shell-quoting rules.
enum ConfigText {
    static func lines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    static func pairs(_ text: String, separator: Character) -> [String: String] {
        var pairs: [String: String] = [:]
        for line in lines(text) {
            guard let index = line.firstIndex(of: separator) else { continue }
            let key = line[..<index].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: index)...].trimmingCharacters(in: .whitespaces)
            if !key.isEmpty { pairs[key] = value }
        }
        return pairs
    }

    static func format(_ pairs: [String: String], separator: String) -> String {
        pairs.keys.sorted().map { "\($0)\(separator)\(pairs[$0]!)" }.joined(separator: "\n")
    }

    static func uniqueName(_ name: String, taken: [String]) -> String {
        guard taken.contains(name) else { return name }
        var number = 2
        while taken.contains("\(name) \(number)") { number += 1 }
        return "\(name) \(number)"
    }
}

struct CatalogEntry: Identifiable {
    let id: String
    let title: String
    let summary: String
    let symbol: String
    let isComingSoon: Bool
    let template: MCPServer

    static let all: [CatalogEntry] = [
        CatalogEntry(
            id: "filesystem", title: "Filesystem", summary: "Read and edit files in folders you choose.",
            symbol: "folder", isComingSoon: false,
            template: MCPServer(
                name: "filesystem",
                transport: .local(command: "npx", args: ["-y", "@modelcontextprotocol/server-filesystem", "~/Desktop"], env: [:]),
                tools: [
                    MCPTool(name: "read_file", summary: "Read a file", permission: .allow),
                    MCPTool(name: "list_directory", summary: "List a folder", permission: .allow),
                    MCPTool(name: "search_files", summary: "Find files by name", permission: .allow),
                    MCPTool(name: "write_file", summary: "Create or overwrite a file", permission: .ask),
                    MCPTool(name: "move_file", summary: "Move or rename a file", permission: .ask),
                ],
                catalogID: "filesystem"
            )
        ),
        CatalogEntry(
            id: "fetch", title: "Fetch", summary: "Open web pages and read them as text.",
            symbol: "globe", isComingSoon: false,
            template: MCPServer(
                name: "fetch",
                transport: .local(command: "uvx", args: ["mcp-server-fetch"], env: [:]),
                tools: [MCPTool(name: "fetch", summary: "Fetch a URL as markdown", permission: .allow)],
                catalogID: "fetch"
            )
        ),
        CatalogEntry(
            id: "memory", title: "Memory", summary: "A small knowledge graph Evi keeps between chats.",
            symbol: "brain", isComingSoon: false,
            template: MCPServer(
                name: "memory",
                transport: .local(command: "npx", args: ["-y", "@modelcontextprotocol/server-memory"], env: [:]),
                tools: [
                    MCPTool(name: "search_nodes", summary: "Search what Evi remembers", permission: .allow),
                    MCPTool(name: "create_entities", summary: "Remember new facts", permission: .ask),
                    MCPTool(name: "delete_entities", summary: "Forget facts", permission: .ask),
                ],
                catalogID: "memory"
            )
        ),
        CatalogEntry(
            id: "github", title: "GitHub", summary: "Issues, pull requests and code in your repositories.",
            symbol: "chevron.left.forwardslash.chevron.right", isComingSoon: false,
            template: MCPServer(
                name: "github",
                transport: .local(command: "npx", args: ["-y", "@modelcontextprotocol/server-github"],
                                  env: ["GITHUB_PERSONAL_ACCESS_TOKEN": ""]),
                tools: [
                    MCPTool(name: "search_repositories", summary: "Search repositories", permission: .allow),
                    MCPTool(name: "get_file_contents", summary: "Read a file from a repo", permission: .allow),
                    MCPTool(name: "list_issues", summary: "List issues", permission: .allow),
                    MCPTool(name: "create_issue", summary: "Open an issue", permission: .ask),
                    MCPTool(name: "create_pull_request", summary: "Open a pull request", permission: .ask),
                ],
                catalogID: "github"
            )
        ),
        CatalogEntry(
            id: "telegram", title: "Telegram", summary: "Posts from your channels. Evi's own server, task 6.2.",
            symbol: "paperplane", isComingSoon: true,
            template: MCPServer(name: "telegram", transport: .local(command: "node", args: [], env: [:]), catalogID: "telegram")
        ),
        CatalogEntry(
            id: "gmail", title: "Gmail", summary: "Read, sort and clean up mail. Task 6.3.",
            symbol: "envelope", isComingSoon: true,
            template: MCPServer(name: "gmail", transport: .local(command: "node", args: [], env: [:]), catalogID: "gmail")
        ),
    ]
}
