import Foundation

/// Persists user-created or overridden earphone capability profiles in Application Support.
public final class CustomProfileStore {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(directoryURL: URL? = nil) {
        let baseDir: URL
        if let directoryURL {
            baseDir = directoryURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            baseDir = appSupport.appendingPathComponent("EarDesk", isDirectory: true)
        }
        self.fileURL = baseDir.appendingPathComponent("custom_profiles.json")
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.decoder = JSONDecoder()
    }

    public func loadProfiles() -> [EarphoneProfile] {
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? decoder.decode([EarphoneProfile].self, from: data) else {
            return []
        }
        return decoded
    }

    public func saveProfiles(_ profiles: [EarphoneProfile]) throws {
        let folder = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try encoder.encode(profiles)
        try data.write(to: fileURL, options: .atomic)
    }

    public func upsert(_ profile: EarphoneProfile) throws -> [EarphoneProfile] {
        var existing = loadProfiles()
        if let idx = existing.firstIndex(where: { $0.id == profile.id }) {
            existing[idx] = profile
        } else {
            existing.append(profile)
        }
        try saveProfiles(existing)
        return existing
    }

    public func delete(id: String) throws -> [EarphoneProfile] {
        var existing = loadProfiles()
        existing.removeAll { $0.id == id }
        try saveProfiles(existing)
        return existing
    }
}
