import SwiftData
import SwiftUI
import UIKit

@main
struct FilmlisteApp: App {
    private let sharedModelContainer: ModelContainer

    init() {
        Self.configureSystemAppearance()
        self.sharedModelContainer = Self.makeModelContainer()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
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

    private static func configureSystemAppearance() {
        let black = UIColor.black
        let surface = UIColor(red: 20.0 / 255.0, green: 20.0 / 255.0, blue: 22.0 / 255.0, alpha: 0.94)
        let accent = UIColor(red: 48.0 / 255.0, green: 209.0 / 255.0, blue: 88.0 / 255.0, alpha: 1.0)
        let inactive = UIColor(white: 0.52, alpha: 1.0)

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = black
        navAppearance.shadowColor = .clear
        navAppearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navAppearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]

        let navBar = UINavigationBar.appearance()
        navBar.standardAppearance = navAppearance
        navBar.scrollEdgeAppearance = navAppearance
        navBar.compactAppearance = navAppearance
        navBar.tintColor = accent

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithDefaultBackground()
        tabAppearance.backgroundEffect = UIBlurEffect(style: .systemChromeMaterialDark)
        tabAppearance.backgroundColor = surface
        tabAppearance.shadowColor = .clear

        let itemAppearances = [
            tabAppearance.stackedLayoutAppearance,
            tabAppearance.inlineLayoutAppearance,
            tabAppearance.compactInlineLayoutAppearance
        ]
        for item in itemAppearances {
            item.normal.iconColor = inactive
            item.normal.titleTextAttributes = [.foregroundColor: inactive]
            item.selected.iconColor = accent
            item.selected.titleTextAttributes = [.foregroundColor: accent]
        }

        let tabBar = UITabBar.appearance()
        tabBar.standardAppearance = tabAppearance
        tabBar.scrollEdgeAppearance = tabAppearance
        tabBar.tintColor = accent
    }
}
