import SwiftUI

struct AddServerSheet: View {
    enum Mode: String, Identifiable {
        case catalog, custom, importJSON
        var id: Self { self }
    }

    let store: ConnectorStore
    let onAdded: (MCPServer) -> Void
    @State var mode: Mode
    @Environment(\.dismiss) private var dismiss

    init(store: ConnectorStore, mode: Mode, onAdded: @escaping (MCPServer) -> Void) {
        self.store = store
        self.onAdded = onAdded
        _mode = State(initialValue: mode)
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Add from", selection: $mode) {
                Text("Catalog").tag(Mode.catalog)
                Text("Custom").tag(Mode.custom)
                Text("mcp.json").tag(Mode.importJSON)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(.top, 20)
            .padding(.bottom, 12)

            switch mode {
            case .catalog: CatalogGrid(store: store, onAdd: finish)
            case .custom: CustomServerForm(store: store, onAdd: finish)
            case .importJSON: ImportForm(store: store, onAdd: finish)
            }

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(16)
        }
        .frame(width: 600, height: 520)
    }

    private func finish(_ server: MCPServer) {
        onAdded(server)
        dismiss()
    }
}

private struct CatalogGrid: View {
    let store: ConnectorStore
    let onAdd: (MCPServer) -> Void

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(CatalogEntry.all) { entry in
                    CatalogCard(entry: entry, isAdded: store.isAdded(entry)) {
                        onAdd(store.add(entry.template))
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }
}

private struct CatalogCard: View {
    let entry: CatalogEntry
    let isAdded: Bool
    let onAdd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: entry.symbol)
                    .font(.system(size: 16, weight: .medium))
                    .frame(width: 34, height: 34)
                    .background(.quaternary.opacity(0.7), in: .rect(cornerRadius: 9))
                Spacer()
                if entry.isComingSoon {
                    Text("Soon")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .overlay(Capsule().strokeBorder(.separator))
                } else if isAdded {
                    Label("Added", systemImage: "checkmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Button("Add", action: onAdd)
                        .buttonStyle(.invertedCapsule)
                        .font(.callout.weight(.medium))
                }
            }
            Text(entry.title).fontWeight(.semibold)
            Text(entry.summary)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
        .background(.surface, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator))
        .opacity(entry.isComingSoon ? 0.6 : 1)
    }
}

private struct CustomServerForm: View {
    enum Kind: String, CaseIterable, Identifiable {
        case local = "Local command"
        case remote = "Remote URL"
        var id: Self { self }
    }

    let store: ConnectorStore
    let onAdd: (MCPServer) -> Void
    @State private var name = ""
    @State private var kind = Kind.local
    @State private var command = ""
    @State private var args = ""
    @State private var url = ""
    @State private var pairs = ""

    private var server: MCPServer? {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        switch kind {
        case .local:
            let command = command.trimmingCharacters(in: .whitespaces)
            guard !command.isEmpty else { return nil }
            return MCPServer(name: name, transport: .local(command: command, args: ConfigText.lines(args),
                                                           env: ConfigText.pairs(pairs, separator: "=")))
        case .remote:
            guard let url = URL(string: url.trimmingCharacters(in: .whitespaces)), url.scheme != nil else { return nil }
            return MCPServer(name: name, transport: .remote(url: url, headers: ConfigText.pairs(pairs, separator: ":")))
        }
    }

    var body: some View {
        Form {
            TextField("Name", text: $name, prompt: Text("my-server"))
            Picker("Type", selection: $kind) {
                ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            if kind == .local {
                CodeField(title: "Command", prompt: "npx", text: $command)
                CodeField(title: "Arguments", prompt: "One per line", text: $args, multiline: true)
                CodeField(title: "Environment", prompt: "KEY=value, one per line", text: $pairs, multiline: true)
            } else {
                CodeField(title: "URL", prompt: "https://example.com/mcp", text: $url)
                CodeField(title: "Headers", prompt: "Authorization: Bearer …", text: $pairs, multiline: true)
            }
            HStack {
                Spacer()
                Button("Add server") {
                    if let server { onAdd(store.add(server)) }
                }
                .buttonStyle(.invertedCapsule)
                .keyboardShortcut(.defaultAction)
                .disabled(server == nil)
            }
        }
        .formStyle(.grouped)
    }
}

private struct ImportForm: View {
    let store: ConnectorStore
    let onAdd: (MCPServer) -> Void
    @State private var text = ""
    @State private var errorText: String?

    private let example = """
    {
      "mcpServers": {
        "fetch": { "command": "uvx", "args": ["mcp-server-fetch"] }
      }
    }
    """

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Paste the contents of an mcp.json. Both the \"mcpServers\" and VS Code's \"servers\" layouts work.")
                .font(.callout)
                .foregroundStyle(.secondary)
            TextEditor(text: $text)
                .font(.system(.callout, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(.surface, in: .rect(cornerRadius: 10))
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(example)
                            .font(.system(.callout, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(13)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
            HStack {
                if let errorText {
                    Label(errorText, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                Spacer()
                Button("Import") {
                    do {
                        let added = try store.importConfig(text)
                        if let first = added.first { onAdd(first) }
                    } catch {
                        errorText = (error as? LocalizedError)?.errorDescription ?? "That isn't valid JSON."
                    }
                }
                .buttonStyle(.invertedCapsule)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 20)
        .onChange(of: text) { errorText = nil }
    }
}
