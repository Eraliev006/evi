import SwiftUI

struct ChatView: View {
    let model: ChatModel

    var body: some View {
        Group {
            if model.isEmpty {
                EmptyChat(model: model)
            } else {
                VStack(spacing: 0) {
                    MessageFeed(model: model)
                    Composer(model: model)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                }
            }
        }
        .frame(minWidth: 480, minHeight: 480)
        .background(.background)
        .navigationTitle(model.title)
    }
}

private struct EmptyChat: View {
    let model: ChatModel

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

            Composer(model: model)

            SuggestionChips(suggestions: suggestions) { suggestion in
                model.draft = suggestion
                model.submit()
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 60)
    }
}

private struct SuggestionChips: View {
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

struct MessageFeed: View {
    let model: ChatModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var isAtBottom = true

    private var appear: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8))
    }

    var body: some View {
        feed
            .scrollPosition($position)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.visibleRect.maxY >= geometry.contentSize.height - 40
            } action: { _, atBottom in
                isAtBottom = atBottom
            }
            .onChange(of: model.messages.last?.id) {
                // Your own message always jumps down; a reply only follows if you were already at the bottom.
                if model.messages.last?.role == .user || isAtBottom { scrollToBottom() }
            }
            .onChange(of: model.isThinking) {
                if isAtBottom { scrollToBottom() }
            }
            .overlay(alignment: .bottom) {
                if !isAtBottom {
                    ScrollToBottomButton(action: scrollToBottom)
                        .padding(.bottom, 12)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }
            }
            .animation(.smooth(duration: 0.2), value: isAtBottom)
    }

    private func scrollToBottom() {
        withAnimation(.smooth(duration: 0.35)) {
            position.scrollTo(edge: .bottom)
        }
    }

    private var feed: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                ForEach(model.messages) { message in
                    MessageRow(
                        message: message,
                        isLastReply: message.id == model.lastReplyID,
                        canRegenerate: message.id == model.lastReplyID && !model.isThinking,
                        onResend: { model.resend(message, as: $0) },
                        onRegenerate: model.regenerate
                    )
                    .transition(appear)
                }
                if model.isThinking {
                    ThinkingIndicator().transition(.opacity)
                }
                if let errorText = model.errorText {
                    HStack(spacing: 12) {
                        Label(errorText, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.secondary)
                        Button("Retry", action: model.regenerate)
                            .buttonStyle(.borderless)
                    }
                    .transition(.opacity)
                }
            }
            .animation(.smooth(duration: 0.3), value: model.messages)
            .animation(.smooth(duration: 0.25), value: model.isThinking)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
        }
    }
}

private struct ScrollToBottomButton: View {
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.down")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 34, height: 34)
                .background(.regularMaterial, in: .circle)
                .overlay(Circle().strokeBorder(.separator))
                .shadow(color: .black.opacity(isHovering ? 0.18 : 0.1), radius: 8, y: 2)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .help("Scroll to bottom")
        .accessibilityLabel("Scroll to bottom")
    }
}

private struct ThinkingIndicator: View {
    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Thinking…").foregroundStyle(.secondary)
        }
    }
}

private struct MessageRow: View {
    let message: Message
    let isLastReply: Bool
    let canRegenerate: Bool
    let onResend: (String) -> Void
    let onRegenerate: () -> Void

    @State private var isHovering = false
    @State private var hideActions: Task<Void, Never>?
    @State private var editText: String?

    private var isUser: Bool { message.role == .user }

    private var showsActions: Bool {
        #if os(macOS)
        editText == nil && (isHovering || isLastReply)
        #else
        editText == nil
        #endif
    }

    var body: some View {
        VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
            if let editText {
                InlineEditor(
                    text: Binding(get: { editText }, set: { self.editText = $0 }),
                    onCancel: { self.editText = nil },
                    onSend: {
                        onResend(editText)
                        self.editText = nil
                    }
                )
            } else {
                content
            }
            actions
                .opacity(showsActions ? 1 : 0)
                .animation(.easeOut(duration: 0.15), value: showsActions)
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
        .contentShape(.rect)
        .onHover(perform: updateHover)
    }

    // Hiding a beat later lets the pointer travel from the text to the buttons without them vanishing.
    private func updateHover(_ hovering: Bool) {
        hideActions?.cancel()
        if hovering {
            isHovering = true
        } else {
            hideActions = Task {
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { isHovering = false }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if isUser {
            Text(message.content)
                .textSelection(.enabled)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.quaternary, in: .rect(cornerRadius: 20))
        } else {
            MarkdownText(message.content)
        }
    }

    private var actions: some View {
        HStack(spacing: 0) {
            CopyButton(text: message.content)
            if isUser {
                ActionButton(title: "Edit", systemImage: "pencil") {
                    editText = message.content
                }
            }
            if canRegenerate {
                ActionButton(title: "Regenerate", systemImage: "arrow.clockwise", action: onRegenerate)
            }
        }
    }
}

private struct InlineEditor: View {
    @Binding var text: String
    let onCancel: () -> Void
    let onSend: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            TextField("Message", text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...12)
                .focused($isFocused)
                .onKeyPress(.return, phases: .down) { press in
                    if press.modifiers.contains(.shift) {
                        text.append("\n")
                    } else {
                        onSend()
                    }
                    return .handled
                }
                .onKeyPress(.escape) {
                    onCancel()
                    return .handled
                }
            HStack(spacing: 8) {
                Button("Cancel", action: onCancel)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                Button("Send", action: onSend)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .tint(.primary)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(maxWidth: 560, alignment: .trailing)
        .background(.quaternary, in: .rect(cornerRadius: 20))
        .onAppear { isFocused = true }
    }
}

private struct CopyButton: View {
    let text: String
    @State private var copied = false

    var body: some View {
        ActionButton(title: copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "square.on.square") {
            Clipboard.copy(text)
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                copied = false
            }
        }
    }
}

private struct ActionButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 28, height: 28)
                .background(isHovering ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isHovering ? .primary : .secondary)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .help(title)
        .accessibilityLabel(title)
    }
}

struct Composer: View {
    @Bindable var model: ChatModel
    var showsPickers = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Ask anything", text: $model.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.body)
                .lineLimit(1...6)
                .padding(.top, 6)
                .onKeyPress(.return, phases: .down) { press in
                    if press.modifiers.contains(.shift) {
                        model.draft.append("\n")
                    } else {
                        model.submit()
                    }
                    return .handled
                }
            HStack(spacing: 6) {
                if showsPickers {
                    ModelPicker(selection: $model.model)
                    ModePicker(selection: $model.mode)
                }
                Spacer()
                SendOrStopButton(model: model)
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(.background, in: .rect(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.separator))
        .frame(maxWidth: 720)
    }
}

private struct SendOrStopButton: View {
    let model: ChatModel

    var body: some View {
        if model.isThinking {
            Button(action: model.stop) {
                Image(systemName: "stop.fill")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .tint(.primary)
            .keyboardShortcut(.cancelAction)
            .help("Stop (Esc)")
            .accessibilityLabel("Stop")
        } else {
            Button(action: model.submit) {
                Image(systemName: "arrow.up")
                    .fontWeight(.semibold)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .tint(.primary)
            .disabled(!model.canSend)
            .help("Send (Return)")
            .accessibilityLabel("Send")
        }
    }
}

private struct ModelPicker: View {
    @Binding var selection: ModelChoice

    var body: some View {
        Menu {
            ForEach(ModelChoice.allCases) { choice in
                Button {
                    selection = choice
                } label: {
                    if choice == selection {
                        Label(choice.rawValue, systemImage: "checkmark")
                    } else {
                        Text(choice.isAvailable ? choice.rawValue : "\(choice.rawValue) (soon)")
                    }
                }
                .disabled(!choice.isAvailable)
            }
        } label: {
            Text(selection.rawValue)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .fixedSize()
        .foregroundStyle(.secondary)
    }
}

private struct ModePicker: View {
    @Binding var selection: PermissionMode

    var body: some View {
        Picker("Mode", selection: $selection) {
            ForEach(PermissionMode.allCases) { mode in
                Text(mode.rawValue).tag(mode)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .buttonStyle(.borderless)
        .fixedSize()
        .foregroundStyle(.secondary)
    }
}

#Preview {
    ChatView(model: ChatModel(settings: AppSettings()))
}
