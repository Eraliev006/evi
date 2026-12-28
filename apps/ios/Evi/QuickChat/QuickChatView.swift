#if os(macOS)
import SwiftUI

struct QuickChatView: View {
    let model: ChatModel
    var session: AuthSession? = nil
    let onClose: () -> Void
    let onOpenInApp: () -> Void

    var body: some View {
        Group {
            if let session, session.phase != .signedIn {
                VStack(spacing: 16) {
                    Text("Sign in to continue")
                    Button("Open Evi", action: onOpenInApp)
                }.padding(32).frame(width: 640)
            } else { chatContent }
        }
    }
    private var chatContent: some View {
        VStack(spacing: 0) {
            if !model.isEmpty {
                MessageFeed(model: model)
                    .frame(height: 380)
                Divider()
            }
            Composer(model: model)
                .padding(12)
            HStack {
                Text("Esc to close")
                Spacer()
                if !model.isEmpty {
                    Button("Open in Evi", action: onOpenInApp)
                        .buttonStyle(.borderless)
                        .keyboardShortcut("o", modifiers: .command)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
        }
        .frame(width: 640)
        .background(.regularMaterial, in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.separator))
        .onExitCommand {
            if model.isThinking { model.stop() } else { onClose() }
        }
    }
}
#endif
