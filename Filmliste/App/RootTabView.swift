import SwiftData
import SwiftUI

enum AppTab: Int, Hashable {
    case library = 0
    case watched = 1
    case profile = 2
    case search = 3
}

struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var selectedTab: AppTab = .library

    var body: some View {
        let settings = AppSettings.shared

        TabView(selection: $selectedTab) {
            Tab(L10n.tabLibrary, systemImage: "square.grid.2x2", value: AppTab.library) {
                LibraryView()
            }

            Tab(L10n.tabWatched, systemImage: "checkmark.circle", value: AppTab.watched) {
                WatchedView()
            }

            Tab(L10n.tabProfile, systemImage: "person.crop.circle", value: AppTab.profile) {
                ProfileView()
            }

            Tab(L10n.tabSearch, systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                SearchView()
            }
        }
        .applyTabBarMinimizeOnScroll()
        .tint(AppTheme.accent)
        .environment(\.locale, settings.appLanguage.locale)
        .task {
            SampleMovies.migrateLegacyRatingsIfNeeded(context: modelContext)
            SampleMovies.seedIfNeeded(context: modelContext, settings: AppSettings.shared)
        }
    }
}
