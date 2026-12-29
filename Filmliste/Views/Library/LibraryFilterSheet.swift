import SwiftUI

struct LibraryFilterSheet: View {
    @Binding var filterState: LibraryFilterState
    let libraryItems: [Movie]

    @Environment(\.dismiss) private var dismiss

    private var providerLogoLookup: [String: String] {
        var map: [String: String] = [:]
        for item in libraryItems {
            for p in item.streamingProviders {
                if let logo = p.logoURL, !logo.isEmpty, map[p.name] == nil {
                    map[p.name] = logo
                }
            }
        }
        return map
    }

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
        var result = GenreCatalog.canonical
        for item in libraryItems {
            for genre in item.genres where !genre.isEmpty && !result.contains(genre) {
                result.append(genre)
            }
        }
        return result
    }

    private var matchingCount: Int {
        libraryItems.filter { filterState.matches($0) }.count
    }

    var body: some View {
        let logos = providerLogoLookup
        let regionCode = AppSettings.shared.watchRegion

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // 1. Media Type
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader(title: L10n.mediaType, subtitle: nil)

                        Picker(L10n.mediaType, selection: $filterState.mediaType) {
                            ForEach(MediaTypeFilter.allCases) { option in
                                Text(option.localizedTitle).tag(option)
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

                    // 2. Streaming Providers
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            sectionHeader(
                                title: L10n.streamingTitle(region: regionCode),
                                subtitle: filterState.providers.isEmpty ? nil : L10n.selectedCount(filterState.providers.count)
                            )
                            Spacer()
                            if !filterState.providers.isEmpty {
                                Button(L10n.reset) {
                                    Haptics.light()
                                    withAnimation(.snappy(duration: 0.2)) {
                                        filterState.providers.removeAll()
                                    }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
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
                                                name: providerName,
                                                logoURL: logos[providerName] ?? AppTheme.defaultProviderLogoURL(for: providerName)
                                            ),
                                            size: 22,
                                            cornerRadius: 5
                                        )

                                        Text(providerName)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(isSelected ? Color.black : AppTheme.textPrimary)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.85)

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
                                        isSelected ? AppTheme.accent : AppTheme.surfaceElevated,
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

                    // 3. Broad Genres (FlowLayout prevents long German words like "Dokumentation" from truncating!)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            sectionHeader(
                                title: L10n.genres,
                                subtitle: filterState.genres.isEmpty ? nil : L10n.selectedCount(filterState.genres.count)
                            )
                            Spacer()
                            if !filterState.genres.isEmpty {
                                Button(L10n.reset) {
                                    Haptics.light()
                                    withAnimation(.snappy(duration: 0.2)) {
                                        filterState.genres.removeAll()
                                    }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            }
                        }

                        FlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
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
                                    Text(L10n.genre(genre))
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(isSelected ? Color.black : AppTheme.textPrimary)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 8)
                                        .background(
                                            isSelected ? AppTheme.accent : AppTheme.surfaceElevated,
                                            in: Capsule(style: .continuous)
                                        )
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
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
            .navigationTitle(filterState.isActive ? "\(L10n.filters) (\(filterState.activeCount))" : L10n.filters)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if filterState.isActive {
                        Button(L10n.reset) {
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
                        Text(L10n.showResultsCount(matchingCount))
                            .fontWeight(.semibold)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
        .tint(AppTheme.accent)
    }

    @ViewBuilder
    private func sectionHeader(title: String, subtitle: String?) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(AppTheme.textPrimary)
                .lineLimit(1)

            if let subtitle {
                Text(subtitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
            }
        }
    }
}
