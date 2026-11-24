#if os(macOS)
import SwiftUI

@Observable
final class NotchModel {
    var phase = NotchPhase.idle
    var isOpen = false
    var notch = CGSize(width: 180, height: 32)
    var askChat: ChatModel

    init(askChat: ChatModel) {
        self.askChat = askChat
    }
}

struct NotchActions {
    var openChat: (UUID) -> Void
    var submitAsk: () -> Void
    var closeAsk: () -> Void
    var followUp: () -> Void
    var openAskInApp: () -> Void
    var resolve: (Approval, Approval.Decision) -> Void
    var contentSized: (CGSize) -> Void
}

struct NotchView: View {
    static let ear: CGFloat = 8
    static let wing: CGFloat = 40
    static let askWidth: CGFloat = 540
    static let finishedWidth: CGFloat = 380
    static let approvalWidth: CGFloat = 580

    let model: NotchModel
    let actions: NotchActions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content
            .padding(.horizontal, Self.ear)
            .background(.black)
            // While the shape grows, the new card is already full size; clipping keeps it inside the black.
            .clipShape(NotchShape(ear: Self.ear, bottomRadius: bottomRadius))
            .fixedSize()
            .onGeometryChange(for: CGSize.self, of: \.size) { actions.contentSized($0) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
    }

    private var bottomRadius: CGFloat {
        guard model.isOpen else { return 10 }
        switch model.phase {
        case .idle, .thinking: return 10
        case .asking, .finished, .approval: return 24
        }
    }

    // Cards fade in once the shape has mostly opened and leave quickly, so the two motions don't fight.
    private var cardTransition: AnyTransition {
        let appear: AnyTransition = reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.97, anchor: .top))
        return .asymmetric(
            insertion: appear.animation(.easeOut(duration: 0.16).delay(0.04)),
            removal: .opacity.animation(.easeIn(duration: 0.12))
        )
    }

    @ViewBuilder
    private var content: some View {
        if model.isOpen {
            switch model.phase {
            case .idle:
                closed
            case .thinking(let count):
                ThinkingBar(count: count, notch: model.notch)
                    .transition(.opacity)
            case .asking:
                AskCard(chat: model.askChat, notch: model.notch, onSubmit: actions.submitAsk, onClose: actions.closeAsk)
                    .transition(cardTransition)
            case .finished(let announcement) where announcement.isAsk:
                AnswerCard(announcement: announcement, notch: model.notch,
                           onFollowUp: actions.followUp, onOpen: actions.openAskInApp)
                    .transition(cardTransition)
            case .finished(let announcement):
                FinishedCard(announcement: announcement, notch: model.notch) {
                    actions.openChat(announcement.chatID)
                }
                .transition(cardTransition)
            case .approval(let approval, let waiting):
                ApprovalCard(approval: approval, waiting: waiting, notch: model.notch) {
                    actions.resolve(approval, $0)
                }
                .transition(cardTransition)
            }
        } else {
            closed
        }
    }

    private var closed: some View {
        Color.clear.frame(width: model.notch.width, height: model.notch.height)
    }
}

private struct ThinkingBar: View {
    let count: Int
    let notch: CGSize

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "sparkle")
                .symbolEffect(.pulse, options: .repeating)
                .frame(width: NotchView.wing)
            Spacer(minLength: notch.width)
            Group {
                if count > 1 {
                    Text("\(count)").monospacedDigit()
                } else {
                    Image(systemName: "ellipsis")
                        .symbolEffect(.variableColor.iterative, options: .repeating)
                }
            }
            .frame(width: NotchView.wing)
        }
        .font(.system(size: 13, weight: .semibold))
        .frame(height: notch.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count > 1 ? "Evi is thinking in \(count) chats" : "Evi is thinking")
    }
}

private struct AskCard: View {
    @Bindable var chat: ChatModel
    let notch: CGSize
    let onSubmit: () -> Void
    let onClose: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Color.clear.frame(height: notch.height - 6)
            HStack(spacing: 12) {
                Image(systemName: "sparkle")
                    .font(.system(size: 14, weight: .semibold))
                TextField("Ask Evi…", text: $chat.draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .focused($isFocused)
                    .onSubmit(onSubmit)
                ModelMenu(selection: $chat.model)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color(white: 0.1), in: .rect(cornerRadius: 14))

            Text("↩ send · esc close")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 14)
        .frame(width: NotchView.askWidth)
        .onExitCommand(perform: onClose)
        .task { isFocused = true }
    }
}

private struct AnswerCard: View {
    let announcement: NotchAnnouncement
    let notch: CGSize
    let onFollowUp: () -> Void
    let onOpen: () -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Color.clear.frame(height: notch.height - 4)
            if let question = announcement.question {
                Text(question)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Text(announcement.text)
                .font(.system(size: 14))
                .lineSpacing(3)
                .lineLimit(8)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(announcement.isError ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
                .textSelection(.enabled)

            HStack(spacing: 8) {
                Button("Ask follow-up", action: onFollowUp)
                    .buttonStyle(NotchButtonStyle(kind: .secondary))
                Spacer()
                Button(copied ? "Copied" : "Copy") {
                    Clipboard.copy(announcement.fullText)
                    copied = true
                }
                .buttonStyle(NotchButtonStyle(kind: .plain))
                Button("Open in Evi", action: onOpen)
                    .buttonStyle(NotchButtonStyle(kind: .primary))
                    .keyboardShortcut("o", modifiers: .command)
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 16)
        .frame(width: NotchView.askWidth)
    }
}

private struct FinishedCard: View {
    let announcement: NotchAnnouncement
    let notch: CGSize
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: announcement.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(announcement.isError ? .orange : .green)
                    .frame(width: NotchView.wing, height: notch.height)

                VStack(alignment: .leading, spacing: 3) {
                    Text(announcement.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(announcement.text)
                        .font(.callout)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
            }
            .frame(width: NotchView.finishedWidth, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open \(announcement.title)")
    }
}

private struct ApprovalCard: View {
    let approval: Approval
    let waiting: Int
    let notch: CGSize
    let onDecide: (Approval.Decision) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Color.clear.frame(height: notch.height - 4)
            HStack(spacing: 10) {
                Circle().fill(.orange).frame(width: 8, height: 8)
                Text("Evi wants to run a command")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(waiting > 0 ? "\(approval.chatTitle) · \(waiting) more waiting" : approval.chatTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text(approval.command)
                .font(.system(size: 13, design: .monospaced))
                .textSelection(.enabled)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(white: 0.09), in: .rect(cornerRadius: 12))

            Text("\(approval.reason) Runs in \(approval.directory).")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button("Always allow in this chat") { onDecide(.alwaysAllowInChat) }
                    .buttonStyle(NotchButtonStyle(kind: .plain))
                Spacer()
                Button { onDecide(.deny) } label: { ShortcutLabel(title: "Deny", shortcut: "esc") }
                    .buttonStyle(NotchButtonStyle(kind: .secondary))
                    .keyboardShortcut(.cancelAction)
                Button { onDecide(.allow) } label: { ShortcutLabel(title: "Allow", shortcut: "⌘↩") }
                    .buttonStyle(NotchButtonStyle(kind: .primary))
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 16)
        .frame(width: NotchView.approvalWidth)
    }
}

private struct ModelMenu: View {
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
            HStack(spacing: 4) {
                Text(selection.rawValue)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Model: \(selection.rawValue)")
    }
}

private struct ShortcutLabel: View {
    let title: String
    let shortcut: String

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            Text(shortcut).opacity(0.5)
        }
    }
}

private struct NotchButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, plain }
    let kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: kind == .primary ? .semibold : .regular))
            .foregroundStyle(foreground)
            .padding(.horizontal, kind == .plain ? 4 : 14)
            .padding(.vertical, 8)
            .background(background, in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }

    private var foreground: Color {
        switch kind {
        case .primary: .black
        case .secondary: .white
        case .plain: Color(white: 0.75)
        }
    }

    private var background: Color {
        switch kind {
        case .primary: .white
        case .secondary: Color(white: 0.14)
        case .plain: .clear
        }
    }
}

// The top corners flare outwards so the shape melts into the menu bar like the hardware notch.
struct NotchShape: Shape {
    let ear: CGFloat
    var bottomRadius: CGFloat

    var animatableData: CGFloat {
        get { bottomRadius }
        set { bottomRadius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius = max(0, min(bottomRadius, rect.height / 2, (rect.width - 2 * ear) / 2))
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
                          control: CGPoint(x: rect.minX + ear, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - radius))
        path.addQuadCurve(to: CGPoint(x: rect.minX + ear + radius, y: rect.maxY),
                          control: CGPoint(x: rect.minX + ear, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - ear - radius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - ear, y: rect.maxY - radius),
                          control: CGPoint(x: rect.maxX - ear, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                          control: CGPoint(x: rect.maxX - ear, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
#endif
