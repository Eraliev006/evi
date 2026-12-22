#if os(iOS)
import SwiftUI
import UIKit

/// UIKit owns the keyboard-following constraints; SwiftUI owns the chat and composer contents.
struct ChatKeyboardDock<Content: View, Composer: View>: UIViewControllerRepresentable {
    let content: Content
    let composer: Composer

    func makeUIViewController(context: Context) -> Controller { Controller(content: content, composer: composer) }
    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.messages.rootView = content
        controller.input.rootView = composer
    }

    final class Controller: UIViewController {
        let messages: UIHostingController<Content>
        let input: UIHostingController<Composer>

        init(content: Content, composer: Composer) {
            messages = UIHostingController(rootView: content)
            input = UIHostingController(rootView: composer)
            super.init(nibName: nil, bundle: nil)
            messages.safeAreaRegions = []
            input.safeAreaRegions = []
            input.sizingOptions = [.intrinsicContentSize]
        }
        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            for child in [messages as UIViewController, input as UIViewController] {
                addChild(child)
                child.view.translatesAutoresizingMaskIntoConstraints = false
                child.view.backgroundColor = .clear
                view.addSubview(child.view)
                child.didMove(toParent: self)
            }
            input.view.setContentHuggingPriority(.required, for: .vertical)
            input.view.setContentCompressionResistancePriority(.required, for: .vertical)
            NSLayoutConstraint.activate([
                messages.view.topAnchor.constraint(equalTo: view.topAnchor),
                messages.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                messages.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                messages.view.bottomAnchor.constraint(equalTo: input.view.topAnchor),
                input.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                input.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                input.view.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
            ])
        }
        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            // WWDC23: start the interactive dismiss when the finger reaches the input bar.
            let height = input.view.bounds.height
            if abs(view.keyboardLayoutGuide.keyboardDismissPadding - height) > 0.5 {
                view.keyboardLayoutGuide.keyboardDismissPadding = height
            }
        }
        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            view.endEditing(true)
        }
    }
}
#endif
