import Foundation
import SwiftUI

enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    static let storageKey = "antigravity.native.appearanceMode"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Auto"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var systemImage: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum RemoteAuthState: Equatable, Sendable {
    case loading
    case signedOut
    case connecting
    case connected
}

struct RemoteConversation: Identifiable, Hashable, Sendable, Codable {
    let id: String
    let title: String
    let href: String
    let projectId: String
    let relativeTime: String
    let hasAttention: Bool
}

struct RemoteProject: Identifiable, Hashable, Sendable, Codable {
    let id: String
    let name: String
    let isExpanded: Bool
    let newChatHref: String?
    let conversations: [RemoteConversation]
}

struct RemoteCodeBlock: Identifiable, Hashable, Sendable, Codable {
    let id: String
    let language: String
    let code: String
}

struct RemoteMessage: Identifiable, Hashable, Sendable, Codable {
    enum Role: String, Sendable, Codable {
        case user
        case assistant
    }

    let id: String
    let role: Role
    let text: String
    let codeBlocks: [RemoteCodeBlock]
    let thinkingSummary: String?
    let relativeTime: String
    let hasReviewCard: Bool
    let reviewSummary: String?
}

struct RemoteActionButton: Identifiable, Hashable, Sendable, Codable {
    let id: String
    let title: String
    let isPrimary: Bool
    let isDestructive: Bool
}

struct RemoteBridgeSnapshot: Equatable, Sendable, Codable {
    let route: String
    let isInChatView: Bool
    let instanceName: String
    let isInstanceOnline: Bool
    let chatTitle: String
    let selectedModel: String
    let isGenerating: Bool
    let canSend: Bool
    let projects: [RemoteProject]
    let ungroupedConversations: [RemoteConversation]
    let messages: [RemoteMessage]
    let liveActions: [RemoteActionButton]

    static let empty = RemoteBridgeSnapshot(
        route: "",
        isInChatView: false,
        instanceName: "",
        isInstanceOnline: false,
        chatTitle: "",
        selectedModel: "",
        isGenerating: false,
        canSend: false,
        projects: [],
        ungroupedConversations: [],
        messages: [],
        liveActions: []
    )
}
