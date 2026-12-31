import CoreData
import os
import SwiftData
import SwiftUI

@main
struct FilmlisteApp: App {
    private static let logger = Logger(subsystem: "ch.filmliste.app", category: "Persistence")

    private let sharedModelContainer: ModelContainer

    init() {
        // Intentionally NO opaque UINavigationBarAppearance / UITabBarAppearance overrides:
        // let iOS 26 render authentic floating Liquid Glass across bars, back buttons, and sheets.
        self.sharedModelContainer = Self.makeModelContainer()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .tint(AppTheme.accent)
                .preferredColorScheme(.dark)
        }
        .modelContainer(sharedModelContainer)
    }

    private static func makeModelContainer() -> ModelContainer {
        let schema = Schema([Movie.self])
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first

        let defaultConfig: ModelConfiguration
        if let appSupport {
            do {
                try fm.createDirectory(at: appSupport, withIntermediateDirectories: true)
            } catch {
                logger.error("Failed to create Application Support directory: \(String(describing: error), privacy: .public)")
            }
            let storeURL = appSupport.appendingPathComponent("default.store")
            defaultConfig = ModelConfiguration(schema: schema, url: storeURL)
        } else {
            defaultConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        }

        do {
            return try ModelContainer(for: schema, configurations: [defaultConfig])
        } catch {
            logger.error("Primary SwiftData ModelContainer open failed: \(String(describing: error), privacy: .public)")

            let nsError = error as NSError
            if isGenuineStoreCorruptionOrMigrationFailure(nsError), let appSupport {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = TimeZone(secondsFromGMT: 0)
                formatter.dateFormat = "yyyyMMdd-HHmmss"
                let timestamp = formatter.string(from: .now)

                for suffix in ["default.store", "default.store-shm", "default.store-wal"] {
                    let storeURL = appSupport.appendingPathComponent(suffix)
                    guard fm.fileExists(atPath: storeURL.path) else { continue }

                    // Never overwrite an existing .bak file: use a unique UTC timestamped backup name
                    var backupURL = appSupport.appendingPathComponent("\(suffix).\(timestamp).bak")
                    if fm.fileExists(atPath: backupURL.path) {
                        let uniqueToken = UUID().uuidString.prefix(8)
                        backupURL = appSupport.appendingPathComponent("\(suffix).\(timestamp)-\(uniqueToken).bak")
                    }

                    do {
                        try fm.moveItem(at: storeURL, to: backupURL)
                        logger.warning("Quarantined corrupted store file to \(backupURL.lastPathComponent, privacy: .public)")
                    } catch {
                        logger.error("Failed to preserve backup for \(suffix, privacy: .public): \(String(describing: error), privacy: .public)")
                    }
                }

                do {
                    return try ModelContainer(for: schema, configurations: [defaultConfig])
                } catch {
                    logger.fault("Recovery ModelContainer creation failed after backup: \(String(describing: error), privacy: .public)")
                }
            } else {
                logger.fault("Skipping destructive store reset for non-corruption error; falling back to temporary in-memory container.")
            }
        }

        let inMemoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: schema, configurations: [inMemoryConfig])
        } catch {
            fatalError("FTW ModelContainer error: \(error)")
        }
    }

    /// Distinguishes genuine SQLite corruption / incompatible schema migration errors from transient lock, permission, or disk-space errors.
    private static func isGenuineStoreCorruptionOrMigrationFailure(_ error: NSError) -> Bool {
        var queue: [NSError] = [error]
        var visited = Set<ObjectIdentifier>()
        var foundCorruptionOrMigration = false

        while !queue.isEmpty {
            let current = queue.removeFirst()
            guard visited.insert(ObjectIdentifier(current)).inserted else { continue }

            if let underlying = current.userInfo[NSUnderlyingErrorKey] as? NSError {
                queue.append(underlying)
            }
            for extra in current.underlyingErrors {
                queue.append(extra as NSError)
            }

            // Never destroy the user's store on transient lock, timeout, permission, or out-of-space errors
            if current.domain == NSSQLiteErrorDomain && (current.code == 5 || current.code == 6 || current.code == 13) {
                return false
            }
            if current.domain == NSCocoaErrorDomain && (
                current.code == NSPersistentStoreTimeoutError
                || current.code == NSFileReadNoPermissionError
                || current.code == NSFileWriteNoPermissionError
                || current.code == NSFileWriteOutOfSpaceError
            ) {
                return false
            }

            // SQLite SQLITE_CORRUPT (11) or SQLITE_NOTADB (26)
            if current.domain == NSSQLiteErrorDomain && (current.code == 11 || current.code == 26) {
                foundCorruptionOrMigration = true
            }

            // CoreData store corruption / incompatible model / failed migration codes
            if current.domain == NSCocoaErrorDomain {
                if current.code == NSFileReadCorruptFileError
                    || (134000...134200).contains(current.code) {
                    foundCorruptionOrMigration = true
                }
            }

            let desc = "\(current.domain) \(current.localizedDescription) \(String(describing: current.userInfo))".lowercased()
            if desc.contains("corrupt")
                || desc.contains("malformed")
                || desc.contains("not a database")
                || desc.contains("migration")
                || desc.contains("incompatible model") {
                foundCorruptionOrMigration = true
            }
        }

        return foundCorruptionOrMigration
    }
}
