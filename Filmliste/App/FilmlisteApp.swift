import SwiftData
import SwiftUI

@main
struct FilmlisteApp: App {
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
            try? fm.createDirectory(at: appSupport, withIntermediateDirectories: true)
            let storeURL = appSupport.appendingPathComponent("default.store")
            defaultConfig = ModelConfiguration(schema: schema, url: storeURL)
        } else {
            defaultConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        }

        if let container = try? ModelContainer(for: schema, configurations: [defaultConfig]) {
            return container
        }

        // Resilient fallback: preserve a backup copy before attempting recovery on store corruption
        if let appSupport {
            for suffix in ["default.store", "default.store-shm", "default.store-wal"] {
                let storeURL = appSupport.appendingPathComponent(suffix)
                guard fm.fileExists(atPath: storeURL.path) else { continue }
                let backupURL = appSupport.appendingPathComponent("\(suffix).bak")
                try? fm.removeItem(at: backupURL)
                try? fm.copyItem(at: storeURL, to: backupURL)
                try? fm.removeItem(at: storeURL)
            }
        }

        if let recovered = try? ModelContainer(for: schema, configurations: [defaultConfig]) {
            return recovered
        }

        let inMemoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: schema, configurations: [inMemoryConfig])
        } catch {
            fatalError("FTW ModelContainer error: \(error)")
        }
    }
}
