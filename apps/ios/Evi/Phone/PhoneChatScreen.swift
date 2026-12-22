#if os(iOS)
import SwiftUI

enum PhoneMenu: String {
    case model, attach, permissions
}

// The phone's chat: wordmark on top and the composer at the bottom, menus that float above the composer.
struct PhoneChatScreen: View {
    let model: ChatModel
    @Environment(PhoneUIState.self) private var ui
    @Environment(ModelCatalog.self) private var catalog
    @Environment(ConnectorStore.self) private var connectors
    @Environment(ChatStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var menu: PhoneMenu? = Self.initialMenu
    @State private var isShowingConnectors = false

    // A request without a chat id waits in whichever chat is open.
    private var pendingApprovals: [Approval] {
        store.approvals.filter { $0.chatID == nil || $0.chatID == model.id }
    }

    private static var initialMenu: PhoneMenu? {
        #if DEBUG
        // `-EviPhoneMenu model|attach|permissions` opens that menu on launch, for screenshots.
        UserDefaults.standard.string(forKey: "EviPhoneMenu").flatMap(PhoneMenu.init(rawValue:))
        #else
        nil
        #endif
    }

    var body: some View {
        ChatKeyboardDock(
            content: chatContent.environment(ui).environment(catalog).environment(connectors).environment(store),
            composer: composerContent.environment(catalog)
        )
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onChange(of: ui.isDrawerOpen) { _, isOpen in
            if isOpen { menu = nil }
        }
        .sheet(isPresented: $isShowingConnectors) {
            NavigationStack {
                ConnectorsView(store: connectors)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isShowingConnectors = false }
                        }
                    }
            }
        }
    }

    private var chatContent: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                VStack(spacing: 0) {
                    PhoneHeader(model: model)
                    if model.isEmpty {
                        PhoneEmptyState()
                    } else {
                        MessageFeed(model: model)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                if menu != nil {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .ignoresSafeArea()
                        .onTapGesture { menu = nil }
                        .accessibilityLabel("Close menu")
                        .accessibilityAddTraits(.isButton)
                        .transition(.opacity)
                }
                menuCard
                    .padding(.leading, 12)
                    .padding(.bottom, 10)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: menu)
            }
        }
    }

    private var composerContent: some View {
        VStack(spacing: 0) {
            if let approval = pendingApprovals.first {
                PhoneApprovalCard(approval: approval, waiting: pendingApprovals.count - 1) { decision in
                    store.resolve(approval, with: decision)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
            PhoneComposer(model: model, menu: $menu, onVoice: { ui.notify("Voice is coming soon") })
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
        }
    }

    @ViewBuilder
    private var menuCard: some View {
        if let open = menu {
            FloatingMenu(sections: sections(for: open), iconsInCircles: open == .attach) { menu = nil }
                .transition(reduceMotion ? .opacity : .scale(scale: 0.92, anchor: .bottomLeading).combined(with: .opacity))
        }
    }

    private func sections(for menu: PhoneMenu) -> [MenuSection] {
        switch menu {
        case .attach:
            [
                MenuSection(id: "media", rows: [
                    MenuRow(id: "camera", title: "Camera", systemImage: "camera") { ui.notify("Camera is coming soon") },
                    MenuRow(id: "photos", title: "Photo or Video", systemImage: "photo.on.rectangle") { ui.notify("Photos are coming soon") },
                    MenuRow(id: "files", title: "Files", systemImage: "doc") { ui.notify("Files are coming soon") },
                ]),
                MenuSection(id: "tools", rows: [
                    MenuRow(id: "connectors", title: "Connectors", systemImage: "puzzlepiece.extension") { isShowingConnectors = true },
                ]),
            ]
        case .model:
            [MenuSection(id: "models", rows: modelRows)]
        case .permissions:
            [MenuSection(id: "modes", rows: PermissionMode.allCases.map { mode in
                MenuRow(id: mode.rawValue, title: mode.rawValue, subtitle: mode.summary,
                        systemImage: mode.systemImage, isSelected: model.mode == mode) { model.mode = mode }
            })]
        }
    }

    private var modelRows: [MenuRow] {
        var rows = [
            MenuRow(id: "default", title: "Server default", subtitle: catalog.serverDefault.map(catalog.name(of:)),
                    systemImage: "sparkles", isSelected: model.model == nil) { model.model = nil },
        ]
        rows += catalog.models.map { server in
            MenuRow(id: server.id, title: server.name, subtitle: "\(server.contextLength / 1000)K context",
                    systemImage: "cpu", isSelected: model.model == server.id) { model.model = server.id }
        }
        if let chosen = model.model, catalog.isMissing(chosen) {
            rows.append(MenuRow(id: "missing", title: chosen, subtitle: "Not on the server",
                                systemImage: "exclamationmark.triangle", isSelected: true) {})
        }
        if catalog.models.isEmpty {
            switch catalog.state {
            case .failed:
                rows.append(MenuRow(id: "retry", title: "Couldn't load models", subtitle: catalog.errorMessage ?? "Tap to try again",
                                    systemImage: "arrow.clockwise", dismissOnTap: false) { catalog.refresh() })
            case .loading:
                rows.append(MenuRow(id: "loading", title: "Loading models…", systemImage: "hourglass", dismissOnTap: false, isEnabled: false, isLoading: true) {})
            default:
                break
            }
        }
        return rows
    }
}

extension PermissionMode {
    var summary: String {
        switch self {
        case .ask: "Evi asks before every action"
        case .acceptEdits: "Evi edits files without asking"
        case .readOnly: "Evi can only read"
        }
    }

    var systemImage: String {
        switch self {
        case .ask: "hand.raised"
        case .acceptEdits: "pencil"
        case .readOnly: "eye"
        }
    }
}

private struct PhoneHeader: View {
    let model: ChatModel
    @Environment(PhoneUIState.self) private var ui
    @Environment(ChatStore.self) private var store

    var body: some View {
        HStack {
            Button {
                ui.isDrawerOpen = true
            } label: {
                EviWordmark()
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open menu")
            Spacer()
            if !model.isEmpty {
                Button("New chat", systemImage: "square.and.pencil", action: store.newChat)
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .foregroundStyle(.primary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
                Menu {
                    Button("Share conversation", systemImage: "square.and.arrow.up") {
                        ui.notify("Sharing is coming soon")
                    }
                    Button("Delete conversation", systemImage: "trash", role: .destructive) {
                        store.delete(model)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.title3)
                        .foregroundStyle(.primary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Conversation options")
            }
        }
        .padding(.horizontal, 20)
    }
}

private struct PhoneEmptyState: View {
    var body: some View {
        ScrollView {
            Color.clear.frame(height: 1).frame(maxWidth: .infinity)
        }
        .contentShape(Rectangle())
        .onTapGesture { Device.dismissKeyboard() }
        .scrollBounceBehavior(.always)
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
        .overlay {
            Text("e")
                .font(.system(size: 120, weight: .heavy, design: .rounded))
                .foregroundStyle(.quaternary)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }
}
#endif
