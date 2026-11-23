import SwiftUI

struct RootView: View {
    let store: ChatStore

    var body: some View {
        NavigationSplitView {
            Sidebar(store: store)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
        } detail: {
            Detail(store: store)
        }
        .frame(minWidth: 760, minHeight: 520)
    }
}

private struct Sidebar: View {
    @Bindable var store: ChatStore
    @State private var query = ""
    @FocusState private var isSearchFocused: Bool

    private var visibleChats: [ChatModel] {
        query.isEmpty ? store.chats : store.chats.filter { $0.contains(query) }
    }

    var body: some View {
        List(selection: $store.selection) {
            if query.isEmpty {
                Section {
                    Label("Agents", systemImage: "person.2").tag(SidebarItem.agents)
                    Label("Schedule", systemImage: "clock").tag(SidebarItem.schedule)
                    Label("Knowledge", systemImage: "books.vertical").tag(SidebarItem.knowledge)
                }
            }
            Section("Chats") {
                ForEach(visibleChats) { chat in
                    Text(chat.title)
                        .lineLimit(1)
                        .tag(SidebarItem.chat(chat.id))
                        .contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                store.delete(chat)
                            }
                        }
                }
            }
        }
        .searchable(text: $query, placement: .sidebar, prompt: "Search chats  ⌘K")
        .searchFocused($isSearchFocused)
        .background {
            Button("Search chats") { isSearchFocused = true }
                .keyboardShortcut("k", modifiers: .command)
                .hidden()
        }
        .toolbar {
            ToolbarItem {
                Button("New chat", systemImage: "square.and.pencil", action: store.newChat)
                    .help("New chat (⌘N)")
            }
        }
    }
}

private struct Detail: View {
    let store: ChatStore

    var body: some View {
        switch store.selection {
        case .agents:
            ComingSoon(title: "Agents", systemImage: "person.2",
                       text: "Build your own agents with their own instructions, tools and model.")
        case .schedule:
            ComingSoon(title: "Schedule", systemImage: "clock",
                       text: "Run agents on a schedule, like a morning digest.")
        case .knowledge:
            ComingSoon(title: "Knowledge", systemImage: "books.vertical",
                       text: "Notes, articles and screenshots Evi can search and cite.")
        case .chat(let id):
            if let chat = store.chat(id: id) {
                ChatView(model: chat).id(chat.id)
            }
        case nil:
            ComingSoon(title: "Pick a chat", systemImage: "bubble.left.and.bubble.right",
                       text: "Or start a new one with ⌘N.")
        }
    }
}

private struct ComingSoon: View {
    let title: String
    let systemImage: String
    let text: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(text)
            Text("Coming soon").foregroundStyle(.tertiary)
        }
    }
}

struct ChatCommands: Commands {
    let store: ChatStore

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Chat") { store.newChat() }
                .keyboardShortcut("n", modifiers: .command)
        }
    }
}

#Preview {
    RootView(store: ChatStore())
}
