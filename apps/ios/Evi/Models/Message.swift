import Foundation

struct Message: Codable, Identifiable, Equatable {
    enum Role: String, Codable {
        case user
        case assistant
        case tool
    }

    // The server knows nothing about id: it's only for SwiftUI lists, so it stays out of JSON.
    var id = UUID()
    let role: Role
    var toolName: String?
    let content: String

    private enum CodingKeys: String, CodingKey {
        case role, toolName, content
    }
}
