import SwiftUI

struct RootView: View {
    let store: ChatStore
    let calendar: CalendarStore
    let connectors: ConnectorStore
    @State private var columns = NavigationSplitViewVisibility.all
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--auth-preview") || ProcessInfo.processInfo.environment["EVI_AUTH_PREVIEW"] != nil, let session = store.settings.authSession {
                SignInView(session: session, settings: store.settings,
                    previewCode: ProcessInfo.processInfo.arguments.contains("--auth-preview-code") || ProcessInfo.processInfo.environment["EVI_AUTH_PREVIEW"] == "code")
            } else { gatedContent }
            #else
            gatedContent
            #endif
        }
    }

    private var gatedContent: some View {
        Group {
            if let session = store.settings.authSession {
                SessionGate(session: session, settings: store.settings) { appContent }
            } else { appContent }
        }
    }

    @ViewBuilder private var appContent: some View {
        #if os(iOS)
        if Device.isPhone {
            PhoneRoot(store: store, calendar: calendar, connectors: connectors)
                .task(id: store.settings.serverURL) { await refreshModels() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { store.models.refresh() }
                }
        } else {
            splitView
        }
        #else
        splitView
        #endif
    }

    private var splitView: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar(store: store)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
        } detail: {
            Detail(store: store, calendar: calendar, connectors: connectors)
        }
        #if os(macOS)
        .frame(minWidth: 760, minHeight: 520)
        #endif
        .task(id: store.settings.serverURL) { await refreshModels() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.models.refresh() }
        }
    }

    // Also runs on launch. The pause lets someone finish typing a new server address.
    private func refreshModels() async {
        try? await Task.sleep(for: .milliseconds(400))
        if !Task.isCancelled { store.models.refresh() }
    }
}

private struct Sidebar: View {
    @Bindable var store: ChatStore
    @State private var query = ""
    @State private var isShowingSettings = false
    @FocusState private var isSearchFocused: Bool

    private var visibleChats: [ChatModel] {
        query.isEmpty ? store.chats : store.chats.filter { $0.contains(query) }
    }

    var body: some View {
        List(selection: $store.selection) {
            if query.isEmpty {
                Section {
                    Label("Agents", systemImage: "person.2").tag(SidebarItem.agents)
                    Label("Calendar", systemImage: "calendar").tag(SidebarItem.calendar)
                    #if os(macOS)
                    Label("Connectors", systemImage: "puzzlepiece.extension").tag(SidebarItem.connectors)
                    #endif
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
            #if os(iOS)
            ToolbarItem(placement: .topBarLeading) {
                Button("Settings", systemImage: "gearshape") { isShowingSettings = true }
            }
            #endif
            ToolbarItem {
                Button("New chat", systemImage: "square.and.pencil", action: store.newChat)
                    .help("New chat (⌘N)")
            }
        }
        #if os(iOS)
        .sheet(isPresented: $isShowingSettings) {
            NavigationStack {
                SettingsView(settings: store.settings)
                    .navigationTitle("Settings")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isShowingSettings = false }
                        }
                    }
            }
        }
        #endif
    }
}

private struct Detail: View {
    let store: ChatStore
    let calendar: CalendarStore
    let connectors: ConnectorStore

    var body: some View {
        switch store.selection {
        case .agents:
            ComingSoon(title: "Agents", systemImage: "person.2",
                       text: "Build your own agents with their own instructions, tools and model.")
        case .calendar:
            CalendarView(store: calendar)
        case .connectors:
            ConnectorsView(store: connectors)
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

struct ComingSoon: View {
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
    RootView(store: ChatStore(), calendar: CalendarStore(), connectors: ConnectorStore())
}
