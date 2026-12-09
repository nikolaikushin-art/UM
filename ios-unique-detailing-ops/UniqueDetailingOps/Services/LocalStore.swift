import Foundation

/// Lightweight JSON persistence in the app's Application Support directory.
/// Keeps jobs, inventory, shifts and the signed-in account across launches.
nonisolated struct LocalStore: Sendable {
    static let shared = LocalStore()

    private let directory: URL

    /// A throwaway store in a unique temporary folder. Used by tests so they
    /// never touch — or inherit — the studio's real data.
    static func ephemeral() -> LocalStore {
        LocalStore(folderName: "UniqueOps-\(UUID().uuidString)", inTemporaryDirectory: true)
    }

    init(folderName: String = "UniqueOps", inTemporaryDirectory: Bool = false) {
        let base: URL
        if inTemporaryDirectory {
            base = FileManager.default.temporaryDirectory
        } else {
            base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
        }
        directory = base.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            // Client data stays unreadable until the device is unlocked once.
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        )
        excludeFromBackupIfNeeded(directory)
    }

    /// Folder that holds captured job photos.
    var photosDirectory: URL {
        let url = directory.appendingPathComponent("Photos", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        )
        return url
    }

    /// Keeps client photos and records out of iCloud backups, so personal data
    /// never leaves the studio's device implicitly.
    private func excludeFromBackupIfNeeded(_ url: URL) {
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }

    func url(for key: String) -> URL {
        directory.appendingPathComponent("\(key).json")
    }

    func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = try? Data(contentsOf: url(for: key)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            print("LocalStore decode failed for \(key)")
            return nil
        }
    }

    func save<T: Encodable>(_ value: T, key: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(value)
            try data.write(to: url(for: key), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            NotificationCenter.default.post(name: .studioDataSaved, object: key)
        } catch {
            // The key, never the contents — client data must not reach the log.
            print("LocalStore save failed for \(key)")
        }
    }

    func savePhoto(data: Data, fileName: String) -> Bool {
        let url = photosDirectory.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            print("LocalStore photo save failed")
            return false
        }
    }

    func photoURL(fileName: String) -> URL {
        photosDirectory.appendingPathComponent(fileName)
    }

    func deletePhoto(fileName: String) {
        try? FileManager.default.removeItem(at: photoURL(fileName: fileName))
    }
}
