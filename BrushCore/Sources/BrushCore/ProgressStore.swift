import Foundation

/// Errors thrown by a `ProgressStore`.
public enum ProgressStoreError: Error, Equatable, Sendable {
    /// The progress could not be encoded (should never happen for the
    /// current models, but the caller must handle it instead of losing data).
    case encodingFailed
    /// The stored payload could not be decoded. The raw bytes were preserved
    /// under `backupKey`; the main key is left untouched until the next save.
    case corruptPayload(backupKey: String)
}

/// Abstraction over the persistence layer so views/models can be tested
/// with an in-memory store if needed.
///
/// `load()` and `save(_:)` throw so callers can log the failure, keep a
/// backup and inform the parent instead of silently wiping progress (#13).
public protocol ProgressStore: AnyObject {
    func load() throws -> AppProgress
    func save(_ progress: AppProgress) throws
    func reset()
}

/// Stores the progress as JSON in `UserDefaults`.
///
/// - A missing value loads fresh defaults (normal first launch).
/// - An unreadable payload is **not** silently replaced: the raw bytes are
///   copied to `<key>.corrupt.<timestamp>` (only the latest backup is kept),
///   the original key is left untouched and `load()` throws
///   `.corruptPayload(backupKey:)` so the app can report the problem.
/// - Encoding failures throw `.encodingFailed` instead of being swallowed.
public final class UserDefaultsProgressStore: ProgressStore {
    public static let defaultKey = "zahnputzheld.progress.v1"
    public static let corruptBackupMarker = ".corrupt."

    private let defaults: UserDefaults
    private let key: String
    private let now: () -> Date

    public init(
        defaults: UserDefaults = .standard,
        key: String = UserDefaultsProgressStore.defaultKey,
        now: @escaping () -> Date = Date.init
    ) {
        self.defaults = defaults
        self.key = key
        self.now = now
    }

    public func load() throws -> AppProgress {
        guard let data = defaults.data(forKey: key) else {
            return AppProgress()
        }
        do {
            return try JSONDecoder().decode(AppProgress.self, from: data)
        } catch {
            let backupKey = storeCorruptBackup(data)
            throw ProgressStoreError.corruptPayload(backupKey: backupKey)
        }
    }

    public func save(_ progress: AppProgress) throws {
        let data: Data
        do {
            data = try JSONEncoder().encode(progress)
        } catch {
            throw ProgressStoreError.encodingFailed
        }
        defaults.set(data, forKey: key)
        // Flush synchronously so a session-in-progress record survives an
        // immediate termination right after backgrounding.
        defaults.synchronize()
    }

    public func reset() {
        defaults.removeObject(forKey: key)
        removeCorruptBackups()
    }

    private var corruptBackupPrefix: String {
        key + Self.corruptBackupMarker
    }

    private func removeCorruptBackups() {
        for existingKey in defaults.dictionaryRepresentation().keys where existingKey.hasPrefix(corruptBackupPrefix) {
            defaults.removeObject(forKey: existingKey)
        }
    }

    /// Copies the unreadable raw payload to `<key>.corrupt.<timestamp>`,
    /// keeping only the newest backup, and returns the backup key.
    private func storeCorruptBackup(_ data: Data) -> String {
        removeCorruptBackups()
        let prefix = corruptBackupPrefix
        let stamp = Int(now().timeIntervalSince1970)
        var backupKey = prefix + String(stamp)
        var suffix = 1
        while defaults.data(forKey: backupKey) != nil {
            backupKey = prefix + "\(stamp)-\(suffix)"
            suffix += 1
        }
        defaults.set(data, forKey: backupKey)
        return backupKey
    }
}
