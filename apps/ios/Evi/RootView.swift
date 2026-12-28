import SwiftUI

struct RootView: View {
    let store: ChatStore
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
        .task(id: "\(store.settings.authSession?.revision.uuidString ?? "")-\(String(describing: store.settings.authSession?.phase))") { await store.refreshChats() }
        .task(id: store.selection) {
            await store.selectedChat?.loadHistory()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.refreshChats() } }
        }
        .overlay(alignment: .top) {
            if store.isLoadingChats { ProgressView("Loading chats…") }
            if let error = store.chatsError {
                HStack {
                    Text("Couldn't load chats: \(error)").font(.caption)
                    Button("Retry") { Task { await store.refreshChats() } }
                }.padding().background(.regularMaterial)
            }
            if let chat = store.selectedChat {
                if chat.isLoadingHistory { ProgressView("Loading messages…") }
                if let error = chat.historyError {
                    HStack {
                        Text("Couldn't load messages: \(error)").font(.caption)
                        Button("Retry") { Task { await chat.loadHistory() } }
                    }.padding().background(.regularMaterial)
                }
            }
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
            PhoneRoot(store: store)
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
            if let chat = store.selectedChat {
                ChatView(model: chat).id(chat.id)
            } else {
                ContentUnavailableView("Pick a chat", systemImage: "bubble.left.and.bubble.right",
                                       description: Text("Choose a conversation or start a new chat."))
            }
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
            Section("Chats") {
                ForEach(visibleChats) { chat in
                    Text(chat.title)
                        .lineLimit(1)
                        .tag(chat.id)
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
    let store = ChatStore()
    RootView(store: store).environment(store.models).environment(store)
}
