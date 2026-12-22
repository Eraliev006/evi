#if os(iOS)
import SwiftUI
import UIKit

/// The text editor participates in UIKit's interactive keyboard gesture itself.
struct ChatTextInput: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> UITextView {
        let input = UITextView()
        input.delegate = context.coordinator
        input.backgroundColor = .clear
        input.font = .preferredFont(forTextStyle: .title3)
        input.adjustsFontForContentSizeCategory = true
        input.textColor = .label
        input.tintColor = .label
        input.textContainerInset = .zero
        input.textContainer.lineFragmentPadding = 0
        input.keyboardDismissMode = .interactive
        input.alwaysBounceVertical = true
        input.showsVerticalScrollIndicator = false
        input.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        input.accessibilityLabel = "Message"
        input.accessibilityIdentifier = "chat.message"
        let placeholder = UILabel()
        placeholder.text = "Ask anything"
        placeholder.textColor = .placeholderText
        placeholder.font = input.font
        placeholder.adjustsFontForContentSizeCategory = true
        placeholder.isUserInteractionEnabled = false
        placeholder.isAccessibilityElement = false
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        input.addSubview(placeholder)
        NSLayoutConstraint.activate([
            placeholder.leadingAnchor.constraint(equalTo: input.frameLayoutGuide.leadingAnchor),
            placeholder.topAnchor.constraint(equalTo: input.frameLayoutGuide.topAnchor),
            placeholder.trailingAnchor.constraint(lessThanOrEqualTo: input.frameLayoutGuide.trailingAnchor)
        ])
        context.coordinator.placeholder = placeholder
        return input
    }
    func updateUIView(_ input: UITextView, context: Context) {
        context.coordinator.parent = self
        if input.text != text && input.markedTextRange == nil { input.text = text }
        context.coordinator.placeholder?.isHidden = !text.isEmpty
        if !isFocused && input.isFirstResponder { input.resignFirstResponder() }
        else if isFocused && !input.isFirstResponder {
            DispatchQueue.main.async { [weak input, weak coordinator = context.coordinator] in
                guard let input, input.window != nil, coordinator?.parent.isFocused == true else { return }
                input.becomeFirstResponder()
            }
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0 else { return nil }
        let line = uiView.font?.lineHeight ?? 24
        let content = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: min(max(content.height, line), line * 6))
    }
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ChatTextInput
        weak var placeholder: UILabel?
        init(_ parent: ChatTextInput) { self.parent = parent }
        func textViewDidChange(_ textView: UITextView) {
            placeholder?.isHidden = !textView.text.isEmpty
            parent.text = textView.text
            textView.invalidateIntrinsicContentSize()
        }
        func textViewDidBeginEditing(_ textView: UITextView) { parent.isFocused = true }
        func textViewDidEndEditing(_ textView: UITextView) { parent.isFocused = false }
    }
}
#endif
