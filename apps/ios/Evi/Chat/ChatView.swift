import SwiftUI

struct ChatView: View {
    let model: ChatModel
    #if os(macOS)
    // `-EviSources YES` opens the panel on launch, for screenshots.
    @State private var isShowingSources = UserDefaults.standard.bool(forKey: "EviSources")
    #endif

    var body: some View {
        #if os(iOS)
        if Device.isPhone {
            PhoneChatScreen(model: model)
        } else {
            regularBody
        }
        #else
        regularBody
        #endif
    }

    private var regularBody: some View {
        Group {
            if model.isEmpty {
                EmptyChat(model: model)
            } else {
                VStack(spacing: 0) {
                    MessageFeed(model: model)
                    ComposerWithOptions(model: model)
                        #if os(iOS)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                        #else
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                        #endif
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 480)
        // An overlay, not .inspector: the system inspector widens the content past the window even when closed.
        .overlay(alignment: .trailing) {
            if isShowingSources {
                SourcesInspector(model: model)
                    .frame(width: 280)
                    .overlay(alignment: .leading) { Rectangle().fill(.separator).frame(width: 1) }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.25), value: isShowingSources)
        .toolbar {
            ToolbarItem {
                Button("Sources", systemImage: "sidebar.trailing") { isShowingSources.toggle() }
                    .help("Show where the answer's data came from")
            }
        }
        #endif
        .background(.canvas)
        .navigationTitle(model.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

private struct EmptyChat: View {
    let model: ChatModel

    private let suggestions = [
        "Explain how an agent loop works",
        "Draft an X post about today's progress",
        "Help me debug a NestJS error",
    ]

    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        if sizeClass == .compact {
            phoneLayout
        } else {
            regularLayout
        }
    }

    private func greeting(title: Font) -> some View {
        VStack(spacing: 8) {
            Text("What are we building today?")
                .font(title.weight(.semibold))
            Text("Ask a question or hand Evi a task.")
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
    }

    private func pick(_ suggestion: String) {
        model.draft = suggestion
        model.submit()
    }

    private var regularLayout: some View {
        VStack(spacing: 28) {
            greeting(title: .largeTitle)
            ComposerWithOptions(model: model)
            SuggestionChips(suggestions: suggestions, onPick: pick)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 60)
    }

    // On a phone the composer sits at the bottom, next to the keyboard, with full-width suggestions above it.
    private var phoneLayout: some View {
        VStack(spacing: 0) {
            Spacer()
            greeting(title: .title2)
                .padding(.horizontal, 24)
            Spacer()
            VStack(spacing: 8) {
                ForEach(suggestions, id: \.self) { suggestion in
                    SuggestionRow(text: suggestion) { pick(suggestion) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            ComposerWithOptions(model: model)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
        }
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

private struct SuggestionRow: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(text)
                    .font(.callout)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(.surface, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.separator))
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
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
                ForEach(model.messages.filter { $0.role != .tool }) { message in
                    MessageRow(
                        message: message,
                        thoughtFor: model.thinkingTime[message.id],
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
                if let failure = model.failure {
                    FailureCard(failure: failure) {
                        if failure.needsNewGeneration {
                            model.regenerate()
                        } else {
                            model.retry()
                        }
                    }
                    .transition(appear)
                }
            }
            .animation(.smooth(duration: 0.3), value: model.messages)
            .animation(.smooth(duration: 0.25), value: model.isThinking)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

private struct FailureCard: View {
    let failure: ChatFailure
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text(failure.title)
                        .fontWeight(.medium)
                    if let detail = failure.detail {
                        Text(detail)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack(spacing: 8) {
                Button(action: onRetry) {
                    Label(failure.needsNewGeneration ? "Generate again" : "Try again", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.invertedCapsule)
                .keyboardShortcut("r", modifiers: .command)
                .help(failure.needsNewGeneration ? "Generate again (⌘R)" : "Try again (⌘R)")
                #if os(macOS)
                if failure.isServerSetup {
                    SettingsLink { Text("Settings") }
                        .buttonStyle(.bordered)
                }
                #endif
            }
            .buttonBorderShape(.capsule)
            .padding(.leading, 26)
        }
        .padding(16)
        .frame(maxWidth: 560, alignment: .leading)
        .background(.surface, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.separator))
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
        #if os(iOS)
        if Device.isPhone {
            ShimmerText(text: "Thinking")
        } else {
            standard
        }
        #else
        standard
        #endif
    }

    private var standard: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Thinking…").foregroundStyle(.secondary)
        }
    }
}

private struct MessageRow: View {
    let message: Message
    let thoughtFor: Duration?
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
        editText == nil && isLastReply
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
        #if os(iOS)
        .contextMenu {
            Button("Copy", systemImage: "square.on.square") { Clipboard.copy(message.content) }
            if isUser {
                Button("Edit", systemImage: "pencil") { editText = message.content }
            }
            if canRegenerate {
                Button("Regenerate", systemImage: "arrow.clockwise", action: onRegenerate)
            }
        }
        #endif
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
            let bubble = Text(message.content)
                .textSelection(.enabled)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            #if os(iOS)
            if Device.isPhone {
                bubble.overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.separator))
            } else {
                bubble.background(.quaternary, in: .rect(cornerRadius: 20))
            }
            #else
            bubble.background(.quaternary, in: .rect(cornerRadius: 20))
            #endif
        } else {
            VStack(alignment: .leading, spacing: 8) {
                #if os(iOS)
                if Device.isPhone, let seconds = thoughtFor?.components.seconds, seconds >= 1 {
                    Text("Thought for \(seconds)s")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                #endif
                MarkdownText(message.content)
            }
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
                    .buttonStyle(.invertedCapsule)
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

// The model and permission menus sit just under the field, outside it, so the field stays one clean line.
struct ComposerWithOptions: View {
    @Bindable var model: ChatModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Composer(model: model)
            HStack(spacing: 18) {
                ModelPicker(selection: $model.model)
                ModePicker(selection: $model.mode)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(.leading, 14)
        }
        .frame(maxWidth: 720)
    }
}

// One line with the send button beside it; longer text grows the field and the button stays at the bottom.
struct Composer: View {
    @Bindable var model: ChatModel

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Ask anything", text: $model.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.body)
                .lineLimit(1...8)
                .padding(.vertical, 7)
                .onKeyPress(.return, phases: .down) { press in
                    if press.modifiers.contains(.shift) {
                        model.draft.append("\n")
                    } else {
                        model.submit()
                    }
                    return .handled
                }
            SendOrStopButton(model: model)
        }
        .padding(.leading, 18)
        .padding(.trailing, 7)
        .padding(.vertical, 7)
        .background(.surface, in: .rect(cornerRadius: 24))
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
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.invertedCircle)
            .keyboardShortcut(.cancelAction)
            .help("Stop (Esc)")
            .accessibilityLabel("Stop")
        } else {
            Button(action: model.submit) {
                Image(systemName: "arrow.up")
                    .fontWeight(.semibold)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.invertedCircle)
            .disabled(!model.canSend)
            .help("Send (Return)")
            .accessibilityLabel("Send")
        }
    }
}

private struct ModelPicker: View {
    @Binding var selection: String?
    @Environment(ModelCatalog.self) private var catalog

    var body: some View {
        Menu {
            ModelMenuItems(selection: $selection)
        } label: {
            Text(catalog.title(for: selection))
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .fixedSize()
        .help("Model")
    }
}

private struct ModePicker: View {
    @Binding var selection: PermissionMode

    var body: some View {
        Menu {
            Picker("Permissions", selection: $selection) {
                ForEach(PermissionMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label(selection.rawValue, systemImage: "checkmark.shield")
                .labelStyle(.titleAndIcon)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .fixedSize()
        .help("What Evi may do without asking")
    }
}

#Preview {
    ChatView(model: ChatModel(settings: AppSettings()))
}
