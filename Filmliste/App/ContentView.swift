import SwiftData
import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case home = "Filme"
    case add = "Hinzufügen"
    case watched = "Gesehen"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .home: return "film"
        case .add: return "plus"
        case .watched: return "tv"
        }
    }
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var selectedTab: AppTab = .home
    @State private var pendingAddQuery: String = ""
    @State private var showingSettings: Bool = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .home:
                    HomeView(
                        onNavigateToAdd: { query in
                            pendingAddQuery = query
                            withAnimation(.snappy(duration: 0.22)) {
                                selectedTab = .add
                            }
                        },
                        onOpenSettings: {
                            showingSettings = true
                        }
                    )
                case .add:
                    AddMovieView(
                        incomingQuery: $pendingAddQuery,
                        onOpenSettings: {
                            showingSettings = true
                        }
                    )
                case .watched:
                    WatchedView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            customTabBar
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .preferredColorScheme(.dark)
        .onAppear {
            SampleMovies.seedIfNeeded(context: modelContext, settings: AppSettings.shared)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsSheetView()
        }
    }

    // MARK: - Minimalist Warm Dark Tab Bar matching Screenshots
    private var customTabBar: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    Haptics.light()
                    withAnimation(.snappy(duration: 0.18)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: tab == .add ? 19 : 17, weight: isSelected ? .bold : .regular))
                            .frame(height: 22)
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    }
                    .foregroundStyle(isSelected ? Color.white : CinemaTheme.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 9)
                    .padding(.bottom, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .background(
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(Color(red: 0.065, green: 0.055, blue: 0.047).opacity(0.88))
            }
            .ignoresSafeArea(edges: .bottom)
        )
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.white.opacity(0.09))
                .frame(height: 0.6)
        }
    }
}
