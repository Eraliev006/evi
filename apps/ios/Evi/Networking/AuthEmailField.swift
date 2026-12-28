#if os(iOS)
import SwiftUI
import UIKit

/// Keep Return validation in the current responder instead of dismissing and reopening the keyboard.
struct AuthEmailField: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    var onSubmit: () -> Void
    var isCode = false

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.keyboardType = isCode ? .numberPad : .emailAddress
        field.returnKeyType = isCode ? .done : .next
        field.textContentType = isCode ? .oneTimeCode : .emailAddress
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = isCode ? .clear : .label
        field.tintColor = isCode ? .clear : .label
        field.attributedPlaceholder = NSAttributedString(string: isCode ? "" : "you@example.com", attributes: [.foregroundColor: UIColor.secondaryLabel])
        field.accessibilityLabel = isCode ? "Six-digit code" : "Email address"
        field.accessibilityIdentifier = isCode ? "auth.code" : "auth.email"
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.addTarget(context.coordinator, action: #selector(Coordinator.edit), for: .editingChanged)
        return field
    }
    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        if field.text != text { field.text = text }
        field.textColor = isCode ? .clear : .label
        field.tintColor = isCode ? .clear : .label
        if isFocused && !field.isFirstResponder {
            DispatchQueue.main.async { [weak field, weak coordinator = context.coordinator] in
                guard let field, field.window != nil, coordinator?.parent.isFocused == true else { return }
                field.becomeFirstResponder()
            }
        } else if !isFocused && field.isFirstResponder { field.resignFirstResponder() }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextField, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? uiView.intrinsicContentSize.width,
               height: max(22, uiView.intrinsicContentSize.height))
    }
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AuthEmailField
        init(_ parent: AuthEmailField) { self.parent = parent }
        @objc func edit(_ field: UITextField) { parent.text = field.text ?? "" }
        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            parent.onSubmit()
            return false
        }
        func textFieldDidBeginEditing(_ field: UITextField) { parent.isFocused = true }
        func textFieldDidEndEditing(_ field: UITextField) { parent.isFocused = false }
    }
}
#endif
