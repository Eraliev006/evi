import Foundation

// Mirrors ModelSchema and ModelResponseSchema in @ev/contracts.
struct ServerModel: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    // Plain strings, so a capability the server adds later doesn't break decoding.
    let capabilities: [String]
    let contextLength: Int?
}

struct ModelList: Codable, Equatable {
    let models: [ServerModel]
    let defaultModel: String
}
