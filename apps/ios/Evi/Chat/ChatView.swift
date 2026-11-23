import SwiftUI

struct ChatView: View {
    @State private var model = ChatModel()

    private var isEmpty: Bool {
        model.messages.isEmpty && !model.isThinking && model.errorText == nil
    }

    var body: some View {
        Group {
            if isEmpty {
                EmptyChat(draft: $model.draft, canSend: model.canSend, onSend: send)
            } else {
                VStack(spacing: 0) {
                    MessageFeed(messages: model.messages, isThinking: model.isThinking, errorText: model.errorText)
                    Composer(draft: $model.draft, canSend: model.canSend, onSend: send)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                }
            }
        }
        .frame(minWidth: 520, minHeight: 480)
        .background(.background)
    }

    private func send() {
        Task { await model.send() }
    }
}

private struct EmptyChat: View {
    @Binding var draft: String
    let canSend: Bool
    let onSend: () -> Void

    private let suggestions = [
        "Explain how an agent loop works",
        "Draft an X post about today's progress",
        "Help me debug a NestJS error",
    ]

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 8) {
                Text("What are we building today?")
                    .font(.largeTitle.weight(.semibold))
                Text("Ask a question or hand Evi a task. It runs right here on your Mac.")
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            Composer(draft: $draft, canSend: canSend, onSend: onSend)

            FlowRow(suggestions: suggestions) { suggestion in
                draft = suggestion
                onSend()
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 60)
    }
}

private struct FlowRow: View {
    let suggestions: [String]
    let onPick: (String) -> Void

    var body: some View {
        ViewThatFits {
            HStack(spacing: 8) { chips }
            VStack(spacing: 8) { chips }
        }
        .frame(maxWidth: 720)
    }

    private var chips: some View {
        ForEach(suggestions, id: \.self) { suggestion in
            Button(suggestion) { onPick(suggestion) }
                .buttonStyle(.plain)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .overlay(Capsule().strokeBorder(.separator))
                .contentShape(Capsule())
        }
    }
}

private struct MessageFeed: View {
    let messages: [Message]
    let isThinking: Bool
    let errorText: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                ForEach(messages) { message in
                    MessageRow(message: message)
                }
                if isThinking {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Evi is thinking…").foregroundStyle(.secondary)
                    }
                }
                if let errorText {
                    Label(errorText, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
        }
        .defaultScrollAnchor(.bottom)
    }
}

private struct MessageRow: View {
    let message: Message

    var body: some View {
        switch message.role {
        case .user:
            Text(message.content)
                .textSelection(.enabled)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.quaternary, in: .rect(cornerRadius: 20))
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .assistant, .tool:
            MarkdownText(message.content)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct Composer: View {
    @Binding var draft: String
    let canSend: Bool
    let onSend: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            TextField("Ask anything", text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.body)
                .lineLimit(1...6)
                .onSubmit(onSend)
            Button(action: onSend) {
                Image(systemName: "arrow.up")
                    .fontWeight(.semibold)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .tint(.primary)
            .disabled(!canSend)
            .accessibilityLabel("Send")
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(.background, in: .rect(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.separator))
        .frame(maxWidth: 720)
    }
}

#Preview {
    ChatView()
}
