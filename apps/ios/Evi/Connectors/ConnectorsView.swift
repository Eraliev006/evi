import SwiftUI

struct ConnectorsView: View {
    let store: ConnectorStore
    @State private var selection: MCPServer.ID?
    @State private var sheet: AddServerSheet.Mode?
    @State private var copied = false

    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Group {
            if sizeClass == .compact { compactLayout } else { splitLayout }
        }
        .background(.canvas)
        .navigationTitle("Connectors")
        .sheet(item: $sheet) { mode in
            AddServerSheet(store: store, mode: mode) { selection = $0.id }
        }
    }

    // A narrow screen has no room for two columns: the list comes first and a server opens on its own page.
    private var compactLayout: some View {
        List(store.servers) { server in
            NavigationLink(value: server.id) { ServerRow(server: server) }
        }
        .navigationDestination(for: MCPServer.ID.self) { id in
            if let server = store.server(id: id) {
                CompactServerDetail(store: store, server: server)
            }
        }
        .overlay {
            if store.servers.isEmpty {
                NoSelection(isEmpty: true) { sheet = $0 }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu("Add", systemImage: "plus") {
                    Button("From catalog…") { sheet = .catalog }
                    Button("Custom server…") { sheet = .custom }
                    Divider()
                    Button("Import mcp.json…") { sheet = .importJSON }
                }
            }
        }
    }

    private var splitLayout: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(store.servers) { server in
                        ServerRow(server: server).tag(server.id)
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .overlay {
                    if store.servers.isEmpty {
                        Text("No servers yet")
                            .font(.callout)
                            .foregroundStyle(.tertiary)
                    }
                }
                Divider()
                HStack(spacing: 4) {
                    Menu {
                        Button("From catalog…") { sheet = .catalog }
                        Button("Custom server…") { sheet = .custom }
                        Divider()
                        Button("Import mcp.json…") { sheet = .importJSON }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .menuStyle(.button)
                    .buttonStyle(.borderless)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Add a server")
                    Spacer()
                    Button(copied ? "Copied" : "Copy as mcp.json") {
                        Clipboard.copy(store.exportConfig())
                        copied = true
                        Task {
                            try? await Task.sleep(for: .seconds(1.5))
                            copied = false
                        }
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .disabled(store.servers.isEmpty)
                }
                .padding(8)
            }
            .frame(width: 200)

            Divider()

            Group {
                if let id = selection, let server = store.server(id: id) {
                    ServerDetail(store: store, server: server) { selection = nil }
                        .id(id)
                } else {
                    NoSelection(isEmpty: store.servers.isEmpty) { sheet = $0 }
                }
            }
            .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { selection = selection ?? store.servers.first?.id }
    }
}

private struct CompactServerDetail: View {
    let store: ConnectorStore
    let server: MCPServer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ServerDetail(store: store, server: server) { dismiss() }
            .navigationTitle(server.name)
    }
}

struct ServerIcon: View {
    let server: MCPServer
    var size: CGFloat = 28

    private var symbol: String {
        if let id = server.catalogID, let entry = CatalogEntry.all.first(where: { $0.id == id }) { return entry.symbol }
        if case .remote = server.transport { return "network" }
        return "terminal"
    }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .medium))
            .frame(width: size, height: size)
            .background(.quaternary.opacity(0.7), in: .rect(cornerRadius: size * 0.28))
    }
}

private struct ServerRow: View {
    let server: MCPServer

    var body: some View {
        HStack(spacing: 10) {
            ServerIcon(server: server)
            VStack(alignment: .leading, spacing: 1) {
                Text(server.name).lineLimit(1)
                Text(server.isEnabled ? server.transport.title : "Off")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .opacity(server.isEnabled ? 1 : 0.55)
        .padding(.vertical, 2)
    }
}

private struct NoSelection: View {
    let isEmpty: Bool
    let onAdd: (AddServerSheet.Mode) -> Void

    var body: some View {
        ContentUnavailableView {
            Label(isEmpty ? "Connect tools to Evi" : "Pick a server", systemImage: "puzzlepiece.extension")
        } description: {
            Text("MCP servers give Evi new tools: files, the web, GitHub, your channels. Paste an mcp.json from VS Code or any MCP client to bring your setup over.")
        } actions: {
            if isEmpty {
                HStack(spacing: 8) {
                    Button("Browse catalog") { onAdd(.catalog) }
                        .buttonStyle(.invertedCapsule)
                    Button("Import mcp.json") { onAdd(.importJSON) }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                }
            }
        }
    }
}

private struct ServerDetail: View {
    let store: ConnectorStore
    let onRemove: () -> Void
    @State private var server: MCPServer
    @State private var argsText: String
    @State private var pairsText: String
    @State private var urlText: String
    @State private var isConfirmingRemove = false

    init(store: ConnectorStore, server: MCPServer, onRemove: @escaping () -> Void) {
        self.store = store
        self.onRemove = onRemove
        _server = State(initialValue: server)
        switch server.transport {
        case .local(_, let args, let env):
            _argsText = State(initialValue: args.joined(separator: "\n"))
            _pairsText = State(initialValue: ConfigText.format(env, separator: "="))
            _urlText = State(initialValue: "")
        case .remote(let url, let headers):
            _argsText = State(initialValue: "")
            _pairsText = State(initialValue: ConfigText.format(headers, separator: ": "))
            _urlText = State(initialValue: url.absoluteString)
        }
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    ServerIcon(server: server, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        TextField("Name", text: $server.name)
                            .labelsHidden()
                            .textFieldStyle(.plain)
                            .font(.title3.weight(.semibold))
                        Text(server.transport.title)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Enabled", isOn: $server.isEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                Label("Waiting for server support. Evi's server can't run MCP yet (task 6.1); this setup is saved and will connect once it can.",
                      systemImage: "clock")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Connection") {
                switch server.transport {
                case .local(let command, _, _):
                    CodeField(title: "Command", prompt: "npx", text: Binding(
                        get: { command },
                        set: { setLocal(command: $0) }
                    ))
                    CodeField(title: "Arguments", prompt: "One per line", text: $argsText, multiline: true)
                        .onChange(of: argsText) { setLocal(command: command) }
                    CodeField(title: "Environment", prompt: "KEY=value, one per line", text: $pairsText, multiline: true)
                        .onChange(of: pairsText) { setLocal(command: command) }
                case .remote:
                    CodeField(title: "URL", prompt: "https://example.com/mcp", text: $urlText)
                        .onChange(of: urlText) { setRemote() }
                    CodeField(title: "Headers", prompt: "Name: value, one per line", text: $pairsText, multiline: true)
                        .onChange(of: pairsText) { setRemote() }
                }
            }

            Section {
                if server.tools.isEmpty {
                    Text("Tools show up here once Evi connects to this server.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach($server.tools) { $tool in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tool.name).font(.system(.body, design: .monospaced))
                                Text(tool.summary).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Picker(tool.name, selection: $tool.permission) {
                                ForEach(ToolPermission.allCases) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                }
            } header: {
                Text("Tools")
            } footer: {
                if !server.tools.isEmpty {
                    Text("“Ask first” shows an approval in the notch before Evi uses the tool.")
                }
            }

            Section {
                Button("Remove server", role: .destructive) { isConfirmingRemove = true }
            }
        }
        .formStyle(.grouped)
        .onChange(of: server) { store.update(server) }
        .confirmationDialog("Remove “\(server.name)”?", isPresented: $isConfirmingRemove) {
            Button("Remove", role: .destructive) {
                store.remove(server.id)
                onRemove()
            }
        }
    }

    private func setLocal(command: String) {
        server.transport = .local(command: command, args: ConfigText.lines(argsText),
                                  env: ConfigText.pairs(pairsText, separator: "="))
    }

    private func setRemote() {
        guard let url = URL(string: urlText.trimmingCharacters(in: .whitespaces)), url.scheme != nil else { return }
        server.transport = .remote(url: url, headers: ConfigText.pairs(pairsText, separator: ":"))
    }
}

struct CodeField: View {
    let title: String
    let prompt: String
    @Binding var text: String
    var multiline = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
            TextField(title, text: $text, prompt: Text(prompt), axis: multiline ? .vertical : .horizontal)
                .labelsHidden()
                .textFieldStyle(.plain)
                .font(.system(.body, design: .monospaced))
                .lineLimit(multiline ? 1...8 : 1...1)
                .autocorrectionDisabled()
        }
        .padding(.vertical, 2)
    }
}
