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
        let defaultConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        if let container = try? ModelContainer(for: schema, configurations: [defaultConfig]) {
            return container
        }

        // Resilient fallback: attempt store cleanup on schema corruption before retrying on disk
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        if let appSupport {
            for suffix in ["default.store", "default.store-shm", "default.store-wal"] {
                let storeURL = appSupport.appendingPathComponent(suffix)
                try? FileManager.default.removeItem(at: storeURL)
            }
        }

        if let recovered = try? ModelContainer(for: schema, configurations: [defaultConfig]) {
            return recovered
        }

        let inMemoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: schema, configurations: [inMemoryConfig])
        } catch {
            fatalError("SwiftData ModelContainer konnte nicht erstellt werden: \(error)")
        }
    }
}
