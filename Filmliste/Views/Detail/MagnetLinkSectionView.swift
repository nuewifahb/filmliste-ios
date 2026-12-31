import SwiftUI
import UIKit

private struct ShareableTorrentFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct MagnetLinkSectionView: View {
    @Binding var magnetLinks: [MagnetLinkItem]
    let mediaType: MediaType
    let seasons: [SeasonInfo]
    @Binding var selectedSeason: Int
    @Binding var selectedEpisode: Int
    var isRefreshing: Bool = false
    var onReload: ((Int?, Int?) async -> Void)? = nil
    var onSelectEpisode: ((Int, Int) async -> Void)? = nil
    var onAddManual: ((MagnetLinkItem) -> Void)? = nil
    var onDelete: ((MagnetLinkItem) -> Void)? = nil

    @Environment(\.openURL) private var openURL

    @State private var sortOption: MagnetSortOption = .defaultOrder
    @State private var hideZeroSeeders: Bool = false
    @State private var packFilter: PackFilter = .all
    @State private var expandedLinkIDs: Set<String> = []
    @State private var copiedLinkID: String?
    @State private var copyFeedbackTick: Int = 0
    @State private var isShowingManualSheet = false
    @State private var episodeFetchTask: Task<Void, Never>?

    // .torrent download, share sheet & iTorrent feedback state
    @State private var downloadingTorrentID: String?
    @State private var sharedTorrentFile: ShareableTorrentFile?
    @State private var unavailableTorrentLink: MagnetLinkItem?
    @State private var isShowingITorrentMissingAlert = false

    enum PackFilter: Hashable, Identifiable {
        case all
        case episode
        case complete

        var id: String {
            switch self {
            case .all: return "all"
            case .episode: return "episode"
            case .complete: return "complete"
            }
        }

        @MainActor
        func localizedLabel(season: Int, episode: Int) -> String {
            switch self {
            case .all: return L10n.all
            case .episode: return String(format: "S%02dE%02d", season, episode)
            case .complete: return L10n.packComplete
            }
        }
    }

    private var regularSeasons: [SeasonInfo] {
        let filtered = seasons.filter { $0.number > 0 }.sorted { $0.number < $1.number }
        if filtered.isEmpty {
            return [SeasonInfo(number: 1, name: L10n.seasonLabel(1), episodeCount: 24, airYear: nil)]
        }
        return filtered
    }

    private var maxEpisodesForSelectedSeason: Int {
        if let info = regularSeasons.first(where: { $0.number == selectedSeason }), info.episodeCount > 0 {
            return info.episodeCount
        }
        return 24
    }

    private var selectedEpisodeTag: String {
        String(format: "S%02dE%02d", max(1, selectedSeason), max(1, selectedEpisode))
    }

    private var hasZeroSeederLinks: Bool {
        magnetLinks.contains { $0.seeders == 0 && $0.addedManually != true }
    }

    /// Evaluates filtering, deduplication, and sorting ONCE per render, pairing each item with its memoized `ReleaseSpecs`.
    private func computeDisplayedRows() -> [ParsedMagnetRow] {
        let targetSeason = max(1, selectedSeason)
        let targetEpTag = selectedEpisodeTag

        var matchedRows: [ParsedMagnetRow] = []
        matchedRows.reserveCapacity(magnetLinks.count)

        for item in magnetLinks {
            if hideZeroSeeders, let seeders = item.seeders, seeders == 0, item.addedManually != true {
                continue
            }

            let specs = ReleaseNameParser.parse(item.metadataParseInput)

            if mediaType == .tv && item.addedManually != true {
                let title = item.title
                let upperTitle = title.uppercased()
                let lowerTitle = title.lowercased()
                let hasEpisodeMarker = ReleaseNameParser.containsEpisodeToken(in: title)

                let isCompleteSeriesPack: Bool = {
                    if let pack = specs.seasonPackLabel {
                        if pack == "Komplett" { return true }
                        if ReleaseNameParser.matchesTargetSeason(targetSeason, in: pack) {
                            return true
                        }
                        if pack.contains("–") || pack.contains("-") {
                            return ReleaseNameParser.matchesTargetSeason(targetSeason, in: pack)
                        }
                    }
                    return !hasEpisodeMarker && (lowerTitle.contains("complete") || lowerTitle.contains("komplett"))
                }()

                let matchesSelectedSeasonPack: Bool = {
                    if let pack = specs.seasonPackLabel,
                       ReleaseNameParser.matchesTargetSeason(targetSeason, in: pack) {
                        return true
                    }
                    guard !hasEpisodeMarker else { return false }
                    return ReleaseNameParser.matchesTargetSeason(targetSeason, in: title)
                }()

                let matchesSelectedEpisode: Bool = {
                    if upperTitle.contains(targetEpTag) {
                        return true
                    }
                    // Stremio season-pack streams fetched specifically for SxxExx carry episodeTag + fileIdx without SxxExx in pack title
                    if item.episodeTag == targetEpTag && !hasEpisodeMarker {
                        return true
                    }
                    if item.episodeTag == targetEpTag && upperTitle.contains(targetEpTag) {
                        return true
                    }
                    return false
                }()

                let keep: Bool
                switch packFilter {
                case .all:
                    if let itemEp = item.episodeTag, itemEp != targetEpTag {
                        // Only carry over cross-episode items if they are genuine season/complete packs without a mismatched episode token
                        keep = !hasEpisodeMarker && (matchesSelectedSeasonPack || isCompleteSeriesPack)
                    } else {
                        keep = matchesSelectedEpisode || matchesSelectedSeasonPack || isCompleteSeriesPack || item.episodeTag == nil
                    }
                case .episode:
                    keep = matchesSelectedEpisode
                case .complete:
                    keep = !hasEpisodeMarker && (isCompleteSeriesPack || matchesSelectedSeasonPack)
                }

                guard keep else { continue }
            }

            matchedRows.append(ParsedMagnetRow(item: item, specs: specs))
        }

        // Deduplicate same infoHash across cached TV episodes in the current view (preferring exact selectedEpisodeTag match)
        var dedupedOrder: [String] = []
        var dedupedMap: [String: ParsedMagnetRow] = [:]
        for row in matchedRows {
            let hashKey = (row.item.infoHash ?? row.item.id).lowercased()
            if let existing = dedupedMap[hashKey] {
                if existing.item.episodeTag != targetEpTag && row.item.episodeTag == targetEpTag {
                    dedupedMap[hashKey] = row
                }
            } else {
                dedupedOrder.append(hashKey)
                dedupedMap[hashKey] = row
            }
        }

        let uniqueRows = dedupedOrder.compactMap { dedupedMap[$0] }
        return sortOption.sortParsed(uniqueRows)
    }

    var body: some View {
        let rows = computeDisplayedRows()

        VStack(alignment: .leading, spacing: 12) {
            // Row 1: Clean Title + Count + Refresh & + Manual
            HStack(spacing: 10) {
                Text(L10n.torrentsHeader)
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if !magnetLinks.isEmpty {
                    Text("\(rows.count)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(AppTheme.surfaceElevated, in: Capsule())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Spacer(minLength: 8)

                if let onReload {
                    Button {
                        Haptics.light()
                        episodeFetchTask?.cancel()
                        episodeFetchTask = Task { @MainActor in
                            if mediaType == .tv {
                                await onReload(selectedSeason, selectedEpisode)
                            } else {
                                await onReload(nil, nil)
                            }
                        }
                    } label: {
                        Group {
                            if isRefreshing {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(.white)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(AppTheme.textPrimary)
                            }
                        }
                        .frame(width: 30, height: 30)
                        .background(AppTheme.surfaceElevated, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isRefreshing)
                    .accessibilityLabel(L10n.refreshMetadata)
                }

                Button {
                    Haptics.light()
                    isShowingManualSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                        Text(L10n.manual)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(AppTheme.textPrimary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(AppTheme.surfaceElevated, in: Capsule(style: .continuous))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
            }

            // Series Compact Season & Episode Picker (S01 • E01)
            if mediaType == .tv {
                seriesEpisodePickerBar
            }

            // Row 2: Horizontal Sort & 0-Seeder Filter Bar
            if !magnetLinks.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(MagnetSortOption.allCases) { option in
                            let isSelected = sortOption == option
                            Button {
                                Haptics.selection()
                                withAnimation(.snappy(duration: 0.18)) {
                                    sortOption = option
                                }
                            } label: {
                                Text(option.localizedTitle)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isSelected ? Color.black : AppTheme.textPrimary)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6.5)
                                    .background(
                                        isSelected ? AppTheme.accent : AppTheme.surfaceElevated,
                                        in: Capsule(style: .continuous)
                                    )
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(.plain)
                        }

                        if mediaType == .tv {
                            ForEach([PackFilter.all, .episode, .complete]) { chip in
                                let isSelected = packFilter == chip
                                Button {
                                    Haptics.selection()
                                    withAnimation(.snappy(duration: 0.18)) {
                                        packFilter = chip
                                    }
                                } label: {
                                    Text(chip.localizedLabel(season: selectedSeason, episode: selectedEpisode))
                                        .font(.caption.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(isSelected ? Color.black : AppTheme.textPrimary)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6.5)
                                        .background(
                                            isSelected ? Color.white : AppTheme.surfaceElevated,
                                            in: Capsule(style: .continuous)
                                        )
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if hasZeroSeederLinks || hideZeroSeeders {
                            Button {
                                Haptics.selection()
                                withAnimation(.snappy(duration: 0.18)) {
                                    hideZeroSeeders.toggle()
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: hideZeroSeeders ? "checkmark.circle.fill" : "line.3.horizontal.decrease")
                                        .font(.system(size: 10.5, weight: .bold))
                                    Text(L10n.hideZeroSeeders)
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(hideZeroSeeders ? Color.black : AppTheme.textSecondary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6.5)
                                .background(
                                    hideZeroSeeders ? AppTheme.accent : AppTheme.surfaceElevated,
                                    in: Capsule(style: .continuous)
                                )
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Torrent Result Cards or Empty State
            if rows.isEmpty {
                emptyMagnetsCard
            } else {
                VStack(spacing: 10) {
                    ForEach(rows) { row in
                        torrentRow(row.item, specs: row.specs)
                    }
                }
            }
        }
        .sensoryFeedback(.success, trigger: copyFeedbackTick)
        .onAppear {
            clampSelectedEpisodeIfNeeded()
        }
        .onChange(of: seasons) { _, _ in
            clampSelectedEpisodeIfNeeded()
        }
        .onChange(of: selectedSeason) { _, _ in
            clampSelectedEpisodeIfNeeded()
        }
        .onDisappear {
            episodeFetchTask?.cancel()
        }
        .sheet(isPresented: $isShowingManualSheet) {
            ManualMagnetSheet { newLink in
                if let onAddManual {
                    onAddManual(newLink)
                } else {
                    magnetLinks.insert(newLink, at: 0)
                }
            }
        }
        .sheet(item: $sharedTorrentFile) { file in
            ActivityShareSheet(activityItems: [file.url])
                .presentationDetents([.medium, .large])
        }
        .alert(
            L10n.torrentUnavailableTitle,
            isPresented: Binding(
                get: { unavailableTorrentLink != nil },
                set: { if !$0 { unavailableTorrentLink = nil } }
            )
        ) {
            if let fallback = unavailableTorrentLink {
                Button(L10n.copy) {
                    copyMagnet(fallback)
                    unavailableTorrentLink = nil
                }
            }
            Button("OK", role: .cancel) {
                unavailableTorrentLink = nil
            }
        } message: {
            Text(L10n.torrentUnavailableMessage)
        }
        .alert(L10n.iTorrentNotInstalledTitle, isPresented: $isShowingITorrentMissingAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(L10n.iTorrentNotInstalledMessage)
        }
    }

    // MARK: - Series Compact Season & Episode Picker (S01 • E01)
    private var seriesEpisodePickerBar: some View {
        let maxEp = max(1, maxEpisodesForSelectedSeason)
        let clampedEp = min(max(1, selectedEpisode), maxEp)
        let canGoPrev = clampedEp > 1
        let canGoNext = clampedEp < maxEp

        return HStack(spacing: 8) {
            Menu {
                ForEach(regularSeasons) { season in
                    Button {
                        guard selectedSeason != season.number else { return }
                        Haptics.selection()
                        selectedSeason = season.number
                        selectedEpisode = 1
                        triggerEpisodeSelect(season: season.number, episode: 1)
                    } label: {
                        HStack {
                            Text(L10n.seasonLabel(season.number))
                            if season.episodeCount > 0 {
                                Text("(\(season.episodeCount) Ep.)")
                            }
                            if season.number == selectedSeason {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(String(format: "S%02d", max(1, selectedSeason)))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.accent)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(AppTheme.surfaceElevated, in: Capsule(style: .continuous))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }

            Text("•")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppTheme.textTertiary)

            Menu {
                ForEach(1...maxEp, id: \.self) { ep in
                    Button {
                        guard selectedEpisode != ep else { return }
                        Haptics.selection()
                        selectedEpisode = ep
                        triggerEpisodeSelect(season: selectedSeason, episode: ep)
                    } label: {
                        HStack {
                            Text("\(L10n.episodePickerLabel) \(ep)")
                            if ep == clampedEp {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(String(format: "E%02d", clampedEp))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textPrimary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppTheme.textSecondary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(AppTheme.surfaceElevated, in: Capsule(style: .continuous))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Button {
                    guard canGoPrev else { return }
                    Haptics.selection()
                    let next = max(1, clampedEp - 1)
                    selectedEpisode = next
                    triggerEpisodeSelect(season: selectedSeason, episode: next)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(canGoPrev ? AppTheme.textPrimary : AppTheme.textTertiary)
                        .frame(width: 28, height: 28)
                        .background(AppTheme.surfaceElevated, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canGoPrev)
                .accessibilityLabel(L10n.prevEpisodeA11y)

                Button {
                    guard canGoNext else { return }
                    Haptics.selection()
                    let next = min(maxEp, clampedEp + 1)
                    selectedEpisode = next
                    triggerEpisodeSelect(season: selectedSeason, episode: next)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(canGoNext ? AppTheme.textPrimary : AppTheme.textTertiary)
                        .frame(width: 28, height: 28)
                        .background(AppTheme.surfaceElevated, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canGoNext)
                .accessibilityLabel(L10n.nextEpisodeA11y)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    private func clampSelectedEpisodeIfNeeded() {
        guard mediaType == .tv else { return }
        if !regularSeasons.contains(where: { $0.number == selectedSeason }),
           let firstSeason = regularSeasons.first?.number {
            selectedSeason = firstSeason
        }
        let maxEp = max(1, maxEpisodesForSelectedSeason)
        let clamped = min(max(1, selectedEpisode), maxEp)
        if selectedEpisode != clamped {
            selectedEpisode = clamped
        }
    }

    private func triggerEpisodeSelect(season: Int, episode: Int) {
        episodeFetchTask?.cancel()
        episodeFetchTask = Task { @MainActor in
            guard !Task.isCancelled else { return }
            if let onSelectEpisode {
                await onSelectEpisode(season, episode)
            } else if let onReload {
                await onReload(season, episode)
            }
        }
    }

    // MARK: - Single Torrent Result Row (3 Action Buttons, Pre-Parsed Specs)
    private func torrentRow(_ link: MagnetLinkItem, specs: ReleaseSpecs) -> some View {
        let isExpanded = expandedLinkIDs.contains(link.id)
        let isCopied = copiedLinkID == link.id
        let isDownloadingTorrent = downloadingTorrentID == link.id

        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 7) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        if specs.badges.isEmpty {
                            if !link.quality.isEmpty {
                                SpecPill(label: link.quality, isHighlight: link.quality.contains("4K"))
                            } else {
                                SpecPill(label: "Magnet")
                            }
                        } else {
                            ForEach(specs.badges) { badge in
                                SpecPill(
                                    label: badge.label,
                                    isHighlight: isHighlightedBadge(badge)
                                )
                            }
                        }
                    }
                }

                HStack(spacing: 10) {
                    if !link.sizeFormatted.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "internaldrive")
                                .font(.system(size: 10, weight: .medium))
                            Text(link.sizeFormatted)
                                .monospacedDigit()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    if let seeders = link.seeders {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(seederColor(seeders))
                                .frame(width: 7, height: 7)
                            Text(L10n.seeders(seeders))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(seeders == 0 ? AppTheme.red : AppTheme.textSecondary)
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    Spacer(minLength: 4)

                    Text(link.addedManually == true ? L10n.manual : link.displaySourceBadge)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.textTertiary)
                        .lineLimit(1)
                }
            }

            // Release Name (2-line clean preview, expandable on tap)
            Button {
                Haptics.selection()
                withAnimation(.snappy(duration: 0.18)) {
                    if isExpanded {
                        expandedLinkIDs.remove(link.id)
                    } else {
                        expandedLinkIDs.insert(link.id)
                    }
                }
            } label: {
                HStack(alignment: .top, spacing: 6) {
                    Text(link.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(isExpanded ? nil : 2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(AppTheme.textTertiary)
                        .padding(.top, 3)
                }
            }
            .buttonStyle(.plain)

            // 3 Crisp, Non-Wrapping Actions (fits 375pt–430pt iPhones in DE & EN)
            HStack(spacing: 7) {
                // 1. Copy Magnet
                Button {
                    copyMagnet(link)
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(isCopied ? L10n.copied : L10n.copy)
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(isCopied ? Color.black : AppTheme.textPrimary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(
                        isCopied ? AppTheme.accent : AppTheme.surfaceElevated,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)

                // 2. Download & Share .torrent File
                Button {
                    downloadAndShareTorrent(link)
                } label: {
                    HStack(spacing: 4.5) {
                        if isDownloadingTorrent {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(AppTheme.textPrimary)
                        } else {
                            Image(systemName: "arrow.down.doc")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        Text(L10n.torrentFileButton)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(AppTheme.textPrimary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(
                        AppTheme.surfaceElevated,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
                .disabled(downloadingTorrentID != nil)

                // 3. Open in iTorrent (falls back to clipboard copy + localized notice if iTorrent is not installed)
                if URL(string: link.magnetURI) != nil {
                    Button {
                        openInITorrent(link)
                    } label: {
                        HStack(spacing: 4.5) {
                            Image(systemName: "arrow.up.right.square")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(L10n.openInITorrentButton)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(AppTheme.textPrimary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(
                            AppTheme.surfaceElevated,
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
        .contextMenu {
            Button {
                copyMagnet(link)
            } label: {
                Label(L10n.copyMagnetURI, systemImage: "doc.on.doc")
            }

            Button {
                downloadAndShareTorrent(link)
            } label: {
                Label(L10n.downloadTorrentFile, systemImage: "arrow.down.doc")
            }
            .disabled(downloadingTorrentID != nil)

            if URL(string: link.magnetURI) != nil {
                Button {
                    openInITorrent(link)
                } label: {
                    Label(L10n.openInITorrentMenu, systemImage: "arrow.up.right.square")
                }
            }

            Divider()

            Button(role: .destructive) {
                removeMagnet(link)
            } label: {
                Label(L10n.deleteMagnetLink, systemImage: "trash")
            }
        }
    }

    private var emptyMagnetsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "link")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AppTheme.textTertiary)
                Text(magnetLinks.isEmpty ? L10n.noMagnetsTitle : L10n.noMagnetsFilteredTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)
            }

            Text(magnetLinks.isEmpty ? L10n.noMagnetsSubtitle : L10n.noMagnetsFilteredSubtitle)
                .font(.caption)
                .foregroundStyle(AppTheme.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    private func isHighlightedBadge(_ badge: SpecBadge) -> Bool {
        switch badge.category {
        case .resolution:
            return badge.label.contains("4K")
        case .hdr:
            return true
        default:
            return false
        }
    }

    private func seederColor(_ seeders: Int) -> Color {
        if seeders >= 20 { return AppTheme.seederGreen }
        if seeders >= 5 { return AppTheme.amber }
        return AppTheme.red
    }

    private func openInITorrent(_ link: MagnetLinkItem) {
        guard let url = URL(string: link.magnetURI) else { return }
        Haptics.light()
        openURL(url) { accepted in
            if !accepted {
                copyMagnet(link)
                isShowingITorrentMissingAlert = true
            }
        }
    }

    private func copyMagnet(_ link: MagnetLinkItem) {
        UIPasteboard.general.string = link.magnetURI
        copyFeedbackTick += 1
        withAnimation(.snappy(duration: 0.18)) {
            copiedLinkID = link.id
        }
        let targetID = link.id
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1600))
            if copiedLinkID == targetID {
                withAnimation(.snappy(duration: 0.2)) {
                    copiedLinkID = nil
                }
            }
        }
    }

    private func downloadAndShareTorrent(_ link: MagnetLinkItem) {
        guard downloadingTorrentID == nil else { return }
        Haptics.light()
        downloadingTorrentID = link.id
        let endpointURL = AppSettings.shared.torznabEndpointURL
        let apiKey = AppSettings.shared.torznabAPIKey

        Task { @MainActor in
            defer { downloadingTorrentID = nil }
            do {
                let fileURL = try await TorrentFileDownloader().downloadTorrentFile(
                    for: link,
                    torznabEndpointURL: endpointURL,
                    torznabAPIKey: apiKey
                )
                Haptics.success()
                sharedTorrentFile = ShareableTorrentFile(url: fileURL)
            } catch {
                Haptics.medium()
                unavailableTorrentLink = link
            }
        }
    }

    private func removeMagnet(_ link: MagnetLinkItem) {
        Haptics.medium()
        withAnimation(.snappy(duration: 0.2)) {
            if let onDelete {
                onDelete(link)
            } else {
                magnetLinks.removeAll { $0.id == link.id }
            }
        }
    }
}

// MARK: - Native UIKit Share Sheet Wrapper for .torrent Files
private struct ActivityShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Manual Magnet Entry Sheet
private struct ManualMagnetSheet: View {
    let onSave: (MagnetLinkItem) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var magnetInput: String = ""
    @State private var customTitle: String = ""
    @State private var sizeInput: String = ""
    @State private var errorMessage: String?

    private var extractedName: String? {
        MagnetURIBuilder.extractDisplayName(from: magnetInput)
    }

    private var canSave: Bool {
        !magnetInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(L10n.magnetInputHeader)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)

                            Spacer()

                            Button {
                                if let clip = UIPasteboard.general.string, !clip.isEmpty {
                                    Haptics.light()
                                    magnetInput = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                                    if customTitle.isEmpty, let dn = MagnetURIBuilder.extractDisplayName(from: magnetInput) {
                                        customTitle = dn
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "doc.on.clipboard")
                                    Text(L10n.paste)
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(.plain)
                        }

                        TextField("magnet:?xt=urn:btih:...", text: $magnetInput, axis: .vertical)
                            .lineLimit(2...5)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundStyle(AppTheme.textPrimary)
                            .padding(12)
                            .background(
                                AppTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .onChange(of: magnetInput) { _, newValue in
                                errorMessage = nil
                                if customTitle.isEmpty,
                                   let dn = MagnetURIBuilder.extractDisplayName(from: newValue) {
                                    customTitle = dn
                                }
                            }
                    }
                    .padding(16)
                    .background(
                        AppTheme.surface,
                        in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                    )

                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L10n.releaseNameOptional)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)

                            TextField(
                                extractedName ?? "Movie.2024.2160p.UHD.BluRay.x265",
                                text: $customTitle
                            )
                            .foregroundStyle(AppTheme.textPrimary)
                            .padding(12)
                            .background(
                                AppTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text(L10n.fileSizeOptional)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)

                            TextField("24.8 GB", text: $sizeInput)
                                .foregroundStyle(AppTheme.textPrimary)
                                .padding(12)
                                .background(
                                    AppTheme.surfaceElevated,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                        }
                    }
                    .padding(16)
                    .background(
                        AppTheme.surface,
                        in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                    )

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.red)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(16)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle(L10n.addMagnetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.close) {
                        dismiss()
                    }
                    .foregroundStyle(AppTheme.textSecondary)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.save) {
                        saveManualMagnet()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
        .tint(AppTheme.accent)
    }

    private func saveManualMagnet() {
        let raw = magnetInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleCandidate = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = !titleCandidate.isEmpty
            ? titleCandidate
            : (MagnetURIBuilder.extractDisplayName(from: raw) ?? L10n.manualMagnetFallbackTitle)

        let directURI = raw.lowercased().hasPrefix("magnet:?") ? raw : nil
        let hashCandidate = directURI == nil ? raw : nil

        guard let normalizedURI = MagnetURIBuilder.normalizeOrBuild(
            directURI: directURI,
            infoHash: hashCandidate,
            displayName: resolvedTitle
        ) else {
            Haptics.medium()
            errorMessage = L10n.invalidMagnetError
            return
        }

        let cleanSize = sizeInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsedBytes = MagnetURIBuilder.parseSize(cleanSize)
        let formattedSize = parsedBytes > 0 ? MagnetURIBuilder.formatBytes(parsedBytes) : cleanSize

        let item = MagnetLinkItem(
            title: resolvedTitle,
            magnetURI: normalizedURI,
            quality: MagnetURIBuilder.detectQuality(in: resolvedTitle),
            sizeFormatted: formattedSize,
            seeders: nil,
            sourceName: L10n.manual,
            peers: nil,
            sizeBytes: parsedBytes > 0 ? parsedBytes : nil,
            addedManually: true,
            providerOrigin: "Manual"
        )

        Haptics.success()
        onSave(item)
        dismiss()
    }
}
