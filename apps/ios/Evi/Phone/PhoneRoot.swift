#if os(iOS)
import SwiftUI

// The phone shell: the screen fills the display, and the menu slides in underneath it.
struct PhoneRoot: View {
    let store: ChatStore
    @State private var ui = PhoneUIState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var dragX: CGFloat = 0

    private let edgeZone: CGFloat = 30

    var body: some View {
        GeometryReader { proxy in
            let drawerWidth = ui.isSearching ? proxy.size.width : min(proxy.size.width * 0.84, 360)
            let offset = screenOffset(drawerWidth: drawerWidth)
            let progress = min(1, max(0, offset / drawerWidth))
            ZStack(alignment: .leading) {
                PhoneSidebar(store: store)
                    .frame(width: drawerWidth)
                    .frame(maxHeight: .infinity)
                    .accessibilityHidden(!ui.isDrawerOpen)
                ZStack {
                    PhoneScreen(store: store)
                        .allowsHitTesting(!ui.isDrawerOpen)
                        .accessibilityHidden(ui.isDrawerOpen)
                    if ui.isDrawerOpen {
                        Color.clear
                            .contentShape(.rect)
                            .onTapGesture { ui.isDrawerOpen = false }
                            .accessibilityLabel("Close menu")
                            .accessibilityAddTraits(.isButton)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    RoundedRectangle(cornerRadius: 44 * progress, style: .continuous)
                        .fill(Color.phoneScreen)
                        .shadow(color: .black.opacity(ui.isSearching ? 0 : 0.12 * progress), radius: 20)
                        .ignoresSafeArea()
                }
                .ignoresSafeArea(.keyboard, edges: ui.isDrawerOpen ? .bottom : [])
                .offset(x: offset)
                .simultaneousGesture(drag(drawerWidth: drawerWidth))
            }
            .background(Color.phoneDrawer)
        }
        .ignoresSafeArea(.keyboard, edges: ui.isDrawerOpen ? [] : .bottom)
        .environment(ui)
        .animation(.smooth(duration: 0.3), value: ui.isDrawerOpen)
        .animation(.smooth(duration: 0.3), value: ui.isSearching)
        // A drag that is let go below the threshold snaps back instead of jumping.
        .animation(.smooth(duration: 0.25), value: dragX == 0)
        .onChange(of: ui.isDrawerOpen) { _, isOpen in
            if isOpen { Device.dismissKeyboard() }
        }
    }

    private func screenOffset(drawerWidth: CGFloat) -> CGFloat {
        #if DEBUG
        let held = UserDefaults.standard.double(forKey: "EviDrawerFraction")
        if held > 0 { return drawerWidth * held }
        #endif
        if ui.isDrawerOpen { return drawerWidth + min(0, max(-drawerWidth, dragX)) }
        return min(drawerWidth, max(0, dragX))
    }

    private func isHorizontal(_ value: DragGesture.Value) -> Bool {
        abs(value.translation.width) > abs(value.translation.height)
    }

    // Open by dragging in from the left edge, close by dragging back left. A quick flick counts too.
    private func drag(drawerWidth: CGFloat) -> some Gesture {
        // Screen coordinates: the card moves with the finger, so local ones would cancel the drag out.
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($dragX) { value, state, _ in
                guard isHorizontal(value) else { return }
                if ui.isDrawerOpen || value.startLocation.x < edgeZone { state = value.translation.width }
            }
            .onEnded { value in
                guard isHorizontal(value) else { return }
                let threshold = drawerWidth / 3
                if ui.isDrawerOpen {
                    if value.predictedEndTranslation.width < -threshold { ui.isDrawerOpen = false }
                } else if value.startLocation.x < edgeZone, value.predictedEndTranslation.width > threshold {
                    ui.isDrawerOpen = true
                }
            }
    }
}

private struct PhoneScreen: View {
    let store: ChatStore

    var body: some View {
        if let chat = store.selectedChat {
            ChatView(model: chat).id(chat.id)
        } else {
            ContentUnavailableView {
                Label("Pick a chat", systemImage: "bubble.left.and.bubble.right")
            } actions: {
                Button("New chat", action: store.newChat)
            }
        }
    }
}

#Preview {
    let store = ChatStore()
    PhoneRoot(store: store)
        .environment(store)
        .environment(store.models)
}
#endif
