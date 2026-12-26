import SwiftUI

struct LibraryFilterSheet: View {
    @Binding var filterState: LibraryFilterState
    let libraryItems: [Movie]

    @Environment(\.dismiss) private var dismiss

    private var availableProviders: [String] {
        var seen = Set<String>()
        var ordered: [String] = []

        for core in AppTheme.coreSwissProviders {
            if seen.insert(core).inserted {
                ordered.append(core)
            }
        }

        var extra: [String] = []
        for item in libraryItems {
            for name in item.streamingNames where !name.isEmpty {
                if seen.insert(name).inserted {
                    extra.append(name)
                }
            }
        }
        extra.sort { $0.localizedStandardCompare($1) == .orderedAscending }
        return ordered + extra
    }

    private var availableGenres: [String] {
        // Show canonical genres cleanly ordered, prioritizing genres present in library, plus any custom genres
        var libraryGenreCounts: [String: Int] = [:]
        for item in libraryItems {
            for genre in item.genres {
                libraryGenreCounts[genre, default: 0] += 1
            }
        }

        var result = GenreCatalog.canonical
        for extra in libraryGenreCounts.keys where !result.contains(extra) {
            result.append(extra)
        }
        return result
    }

    private var matchingCount: Int {
        libraryItems.filter { filterState.matches($0) }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // 1. Media Type
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader(title: "Medientyp", subtitle: nil)

                        Picker("Medientyp", selection: $filterState.mediaType) {
                            ForEach(MediaTypeFilter.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: filterState.mediaType) { _, _ in
                            Haptics.selection()
                        }
                    }
                    .padding(16)
                    .background(
                        AppTheme.surface,
                        in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                    )

                    // 2. Swiss Streaming Providers
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            sectionHeader(
                                title: "Streaming (CH)",
                                subtitle: filterState.providers.isEmpty ? nil : "\(filterState.providers.count) ausgewählt"
                            )
                            Spacer()
                            if !filterState.providers.isEmpty {
                                Button("Alle") {
                                    Haptics.light()
                                    withAnimation(.snappy(duration: 0.2)) {
                                        filterState.providers.removeAll()
                                    }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                            }
                        }

                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8)
                            ],
                            spacing: 8
                        ) {
                            ForEach(availableProviders, id: \.self) { providerName in
                                let isSelected = filterState.providers.contains(providerName)
                                Button {
                                    Haptics.selection()
                                    withAnimation(.snappy(duration: 0.18)) {
                                        if isSelected {
                                            filterState.providers.remove(providerName)
                                        } else {
                                            filterState.providers.insert(providerName)
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        ProviderIconBadge(
                                            provider: StreamingProvider(
                                                id: providerName,
                                                name: providerName
                                            ),
                                            size: 22
                                        )

                                        Text(providerName)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(isSelected ? Color.black : AppTheme.textPrimary)
                                            .lineLimit(1)

                                        Spacer(minLength: 2)

                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(Color.black)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 9)
                                    .background(
                                        isSelected ? Color.white : AppTheme.surfaceElevated,
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                    .background(
                        AppTheme.surface,
                        in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                    )

                    // 3. Broad Genres
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            sectionHeader(
                                title: "Genres",
                                subtitle: filterState.genres.isEmpty ? nil : "\(filterState.genres.count) ausgewählt"
                            )
                            Spacer()
                            if !filterState.genres.isEmpty {
                                Button("Alle") {
                                    Haptics.light()
                                    withAnimation(.snappy(duration: 0.2)) {
                                        filterState.genres.removeAll()
                                    }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                            }
                        }

                        LazyVGrid(
                            columns: [
                                GridItem(.adaptive(minimum: 98), spacing: 8)
                            ],
                            spacing: 8
                        ) {
                            ForEach(availableGenres, id: \.self) { genre in
                                let isSelected = filterState.genres.contains(genre)
                                Button {
                                    Haptics.selection()
                                    withAnimation(.snappy(duration: 0.18)) {
                                        if isSelected {
                                            filterState.genres.remove(genre)
                                        } else {
                                            filterState.genres.insert(genre)
                                        }
                                    }
                                } label: {
                                    Text(genre)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(isSelected ? Color.black : AppTheme.textPrimary)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 9)
                                        .background(
                                            isSelected ? Color.white : AppTheme.surfaceElevated,
                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                    .background(
                        AppTheme.surface,
                        in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                    )
                }
                .padding(16)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle(filterState.isActive ? "Filter (\(filterState.activeCount))" : "Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if filterState.isActive {
                        Button("Zurücksetzen") {
                            Haptics.medium()
                            withAnimation(.snappy(duration: 0.2)) {
                                filterState.reset()
                            }
                        }
                        .foregroundStyle(AppTheme.red)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Anzeigen (\(matchingCount))")
                            .fontWeight(.semibold)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func sectionHeader(title: String, subtitle: String?) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(AppTheme.textPrimary)

            if let subtitle {
                Text(subtitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
    }
}
