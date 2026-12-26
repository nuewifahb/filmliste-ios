import SwiftData
import SwiftUI

enum AppTab: Int, Hashable {
    case library = 0
    case search = 1
    case watched = 2
    case profile = 3
}

struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var selectedTab: AppTab = .library

    var body: some View {
        TabView(selection: $selectedTab) {
            LibraryView()
                .tabItem {
                    Label("Bibliothek", systemImage: "square.grid.2x2")
                }
                .tag(AppTab.library)

            SearchView()
                .tabItem {
                    Label("Suche", systemImage: "magnifyingglass")
                }
                .tag(AppTab.search)

            WatchedView()
                .tabItem {
                    Label("Gesehen", systemImage: "checkmark.circle")
                }
                .tag(AppTab.watched)

            ProfileView()
                .tabItem {
                    Label("Profil", systemImage: "person.crop.circle")
                }
                .tag(AppTab.profile)
        }
        .tint(AppTheme.accent)
        .task {
            SampleMovies.migrateLegacyRatingsIfNeeded(context: modelContext)
            SampleMovies.seedIfNeeded(context: modelContext, settings: AppSettings.shared)
        }
    }
}
