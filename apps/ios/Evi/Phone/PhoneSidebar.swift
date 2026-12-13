#if os(iOS)
import SwiftUI

// The menu under the screen: search, the app's sections, chat history as plain lines, account and new chat at the bottom.
struct PhoneSidebar: View {
    let store: ChatStore
    @Environment(PhoneUIState.self) private var ui
    @State private var query = ""
    private var isSearching: Bool {
        get { ui.isSearching }
        nonmutating set { ui.isSearching = newValue }
    }
    @State private var isShowingAccount = false
    @State private var isShowingSettings = false
    @FocusState private var isSearchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var visibleChats: [ChatModel] {
        query.isEmpty ? store.chats : store.chats.filter { $0.contains(query) }
    }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                searchBar
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        if !isSearching {
                            sectionRow("Calendar", systemImage: "calendar", item: .calendar)
                            sectionRow("Agents", systemImage: "person.2", item: .agents)
                            sectionRow("Knowledge", systemImage: "books.vertical", item: .knowledge)
                            Spacer().frame(height: 20)
                        }
                        ForEach(visibleChats) { chat in
                            chatRow(chat)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                if !isSearching {
                    footer
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                }
            }
            if isShowingAccount {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { isShowingAccount = false }
                    .accessibilityLabel("Close account menu")
                    .accessibilityAddTraits(.isButton)
            }
        }
        .overlay(alignment: .bottomLeading) { accountMenu }
        .animation(.smooth(duration: 0.2), value: isShowingAccount)
        .animation(.smooth(duration: 0.2), value: isSearching)
        .onChange(of: ui.isDrawerOpen) { _, isOpen in
            if !isOpen {
                query = ""
                isSearching = false
                isSearchFocused = false
                isShowingAccount = false
            }
        }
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
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            if isSearching {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search", text: $query)
                        .focused($isSearchFocused)
                        .submitLabel(.search)
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Color.phoneScreen, in: .capsule)
                Button("Close search", systemImage: "xmark") {
                    query = ""
                    isSearchFocused = false
                    isSearching = false
                }
                .labelStyle(.iconOnly)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .background(Color.phoneScreen, in: .circle)
            } else {
                Button("Search", systemImage: "magnifyingglass") {
                    isSearching = true
                    Task {
                        try? await Task.sleep(for: .milliseconds(300))
                        isSearchFocused = true
                    }
                }
                .labelStyle(.iconOnly)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .background(Color.phoneScreen, in: .circle)
            }
            Spacer(minLength: 0)
        }
    }

    private func sectionRow(_ title: LocalizedStringKey, systemImage: String, item: SidebarItem) -> some View {
        Button {
            store.selection = item
            ui.isDrawerOpen = false
        } label: {
            Label(title, systemImage: systemImage)
                .labelStyle(SidebarLabelStyle())
                .font(.title3.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(store.selection == item ? AnyShapeStyle(Color.phoneScreen) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 16))
                .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func chatRow(_ chat: ChatModel) -> some View {
        let item = SidebarItem.chat(chat.id)
        return Button {
            store.selection = item
            ui.isDrawerOpen = false
        } label: {
            Text(chat.title)
                .font(.body)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(store.selection == item ? AnyShapeStyle(Color.phoneScreen) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 16))
                .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Delete", systemImage: "trash", role: .destructive) { store.delete(chat) }
        }
    }

    private var footer: some View {
        HStack {
            Button {
                isShowingAccount.toggle()
            } label: {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 30, weight: .light))
                    .frame(width: 48, height: 48)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Account")
            Spacer()
            Button {
                store.newChat()
                ui.isDrawerOpen = false
            } label: {
                Label("New chat", systemImage: "plus.bubble")
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.invertedCapsule)
        }
    }

    // The account has no sign-in behind it yet (task AUTH-1), so the rows that depend on it only say so.
    @ViewBuilder
    private var accountMenu: some View {
        if isShowingAccount {
            FloatingMenu(sections: [
                MenuSection(id: "account", rows: [
                    MenuRow(id: "you", title: "You", subtitle: "Personal", systemImage: "person.crop.circle", isSelected: true) {},
                ]),
                MenuSection(id: "actions", rows: [
                    MenuRow(id: "settings", title: "Settings", systemImage: "gearshape") { isShowingSettings = true },
                    MenuRow(id: "add", title: "Add account", systemImage: "person.crop.circle.badge.plus") { ui.notify("Accounts are coming soon") },
                    MenuRow(id: "signout", title: "Sign out", systemImage: "rectangle.portrait.and.arrow.right", isDestructive: true) { ui.notify("Sign-in is coming soon") },
                ]),
            ], width: 260) { isShowingAccount = false }
            .padding(.leading, 16)
            .padding(.bottom, 72)
            .transition(reduceMotion ? .opacity : .scale(scale: 0.92, anchor: .bottomLeading).combined(with: .opacity))
        }
    }
}

// Icons of different widths would push the titles out of line.
private struct SidebarLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 14) {
            configuration.icon.frame(width: 28)
            configuration.title
        }
    }
}
#endif
