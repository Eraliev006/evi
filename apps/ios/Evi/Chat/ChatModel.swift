import Foundation
import Observation

@Observable
final class ChatModel {
    private(set) var messages: [Message] = []
    private(set) var isThinking = false
    private(set) var errorText: String?
    var draft = ""

    private let client = ChatClient()

    var canSend: Bool {
        !isThinking && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func send() async {
        guard canSend else { return }
        messages.append(Message(role: .user, content: draft.trimmingCharacters(in: .whitespacesAndNewlines)))
        draft = ""
        errorText = nil
        isThinking = true
        defer { isThinking = false }

        do {
            let reply = try await client.send(messages)
            messages.append(reply)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
