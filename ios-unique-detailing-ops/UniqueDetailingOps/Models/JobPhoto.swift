import Foundation

nonisolated enum PhotoStage: String, Codable, CaseIterable, Sendable {
    case before
    case after

    nonisolated var title: String {
        switch self {
        case .before: return L10n.t("Prieš", "Before", "До")
        case .after: return L10n.t("Po", "After", "После")
        }
    }
}

/// Reference to a captured photo stored on disk in the app's documents folder.
nonisolated struct JobPhoto: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var fileName: String
    var stage: PhotoStage
    var capturedAt: Date = Date()
}
