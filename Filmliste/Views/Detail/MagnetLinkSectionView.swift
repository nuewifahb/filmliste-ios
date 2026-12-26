import SwiftUI
import UIKit

struct MagnetLinkSectionView: View {
    @Binding var magnetLinks: [MagnetLinkItem]
    let mediaType: MediaType
    let seasons: [SeasonInfo]
    var isRefreshing: Bool = false
    var onReload: ((Int?) async -> Void)? = nil
    var onAddManual: ((MagnetLinkItem) -> Void)? = nil
    var onDelete: ((MagnetLinkItem) -> Void)? = nil

    @Environment(\.openURL) private var openURL

    @State private var sortOption: MagnetSortOption = .bestQuality
    @State private var packFilter: PackFilter = .all
    @State private var expandedLinkIDs: Set<String> = []
    @State private var copiedLinkID: String?
    @State private var isShowingManualSheet = false

    enum PackFilter: Hashable, Identifiable {
        case all
        case complete
        case season(Int)

        var id: String {
            switch self {
            case .all: return "all"
            case .complete: return "complete"
            case .season(let s): return "s-\(s)"
            }
        }

        var label: String {
            switch self {
            case .all: return "Alle"
            case .complete: return "Komplett"
            case .season(let s): return String(format: "S%02d", s)
            }
        }

        var seasonNumberForFetch: Int? {
            if case .season(let s) = self { return s }
            return nil
        }
    }

    private var availablePackFilters: [PackFilter] {
        guard mediaType == .tv else { return [] }
        var filters: [PackFilter] = [.all, .complete]
        let regularSeasons = seasons.filter { $0.number > 0 }.sorted { $0.number < $1.number }
        if regularSeasons.isEmpty {
            filters.append(.season(1))
        } else {
            for s in regularSeasons {
                filters.append(.season(s.number))
            }
        }
        return filters
    }

    private var displayedLinks: [MagnetLinkItem] {
        let filtered = magnetLinks.filter { item in
            guard mediaType == .tv else { return true }
            switch packFilter {
            case .all:
                return true
            case .complete:
                let specs = ReleaseNameParser.parse(item.title)
                if let pack = specs.seasonPackLabel {
                    return pack == "Komplett" || pack.contains("–") || pack.contains("-")
                }
                let lower = item.title.lowercased()
                return lower.contains("complete") || lower.contains("komplett")
            case .season(let number):
                let tag = String(format: "S%02d", number)
                let specs = ReleaseNameParser.parse(item.title)
                if let pack = specs.seasonPackLabel, pack.uppercased().contains(tag) {
                    return true
                }
                let upper = item.title.uppercased()
                return upper.contains(tag) || upper.contains("SEASON \(number)") || upper.contains("STAFFEL \(number)")
            }
        }
        return sortOption.sort(filtered)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header Row
            HStack(spacing: 10) {
                Text("Magnet-Links (CH)")
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(1)

                if !magnetLinks.isEmpty {
                    Text("\(displayedLinks.count)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(AppTheme.surfaceElevated, in: Capsule())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Spacer(minLength: 4)

                // Sort Menu
                if magnetLinks.count > 1 {
                    Menu {
                        Picker("Sortierung", selection: $sortOption) {
                            ForEach(MagnetSortOption.allCases) { option in
                                Label(option.rawValue, systemImage: option.symbol)
                                    .tag(option)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 11, weight: .semibold))
                            Text(sortOption.rawValue)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(AppTheme.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6.5)
                        .background(AppTheme.surfaceElevated, in: Capsule(style: .continuous))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }

                // Reload Button
                if let onReload {
                    Button {
                        Haptics.light()
                        Task {
                            await onReload(packFilter.seasonNumberForFetch)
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
                    .accessibilityLabel("Magnet-Links neu laden")
                }

                // + Manuell Button
                Button {
                    Haptics.light()
                    isShowingManualSheet = true
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                        Text("Manuell")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(AppTheme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6.5)
                    .background(AppTheme.surfaceElevated, in: Capsule(style: .continuous))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
            }

            // TV Series Season Pack Chips
            if mediaType == .tv {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(availablePackFilters) { chip in
                            let isSelected = packFilter == chip
                            Button {
                                Haptics.selection()
                                withAnimation(.snappy(duration: 0.18)) {
                                    packFilter = chip
                                }
                                if case .season(let sNum) = chip {
                                    let hasMatches = magnetLinks.contains { item in
                                        let tag = String(format: "S%02d", sNum)
                                        return item.title.uppercased().contains(tag)
                                    }
                                    if !hasMatches, let onReload {
                                        Task { await onReload(sNum) }
                                    }
                                }
                            } label: {
                                Text(chip.label)
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(isSelected ? Color.black : AppTheme.textPrimary)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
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
                }
            }

            // Magnet Rows or Empty State
            if displayedLinks.isEmpty {
                emptyMagnetsCard
            } else {
                VStack(spacing: 10) {
                    ForEach(displayedLinks) { link in
                        magnetRow(link)
                    }
                }
            }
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
    }

    // MARK: - Single Magnet Row
    private func magnetRow(_ link: MagnetLinkItem) -> some View {
        let specs = ReleaseNameParser.parse(link.title)
        let isExpanded = expandedLinkIDs.contains(link.id)
        let isCopied = copiedLinkID == link.id

        return VStack(alignment: .leading, spacing: 10) {
            // Top Row: SpecPills + File Size + Seeders Dot + Indexer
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
                            Text("\(seeders) Seeder")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    Spacer(minLength: 4)

                    Text(link.addedManually == true ? "Manuell" : link.sourceName)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AppTheme.textTertiary)
                        .lineLimit(1)
                }
            }

            // Middle: Release Name (2-line clean preview, expandable on tap)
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

            // Bottom Actions: Non-wrapping Kopieren & Öffnen
            HStack(spacing: 8) {
                Button {
                    copyMagnet(link)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 12, weight: .semibold))
                        Text(isCopied ? "Kopiert ✓" : "Kopieren")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(isCopied ? Color.black : AppTheme.textPrimary)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(
                        isCopied ? AppTheme.accent : AppTheme.surfaceElevated,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)

                if let url = URL(string: link.magnetURI) {
                    Button {
                        Haptics.light()
                        openURL(url)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.up.right.square")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Öffnen")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(AppTheme.textPrimary)
                        .padding(.horizontal, 13)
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

                Spacer(minLength: 4)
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
                Label("Magnet-URI kopieren", systemImage: "doc.on.doc")
            }

            if let url = URL(string: link.magnetURI) {
                Button {
                    openURL(url)
                } label: {
                    Label("Magnet-Link öffnen", systemImage: "arrow.up.right.square")
                }
            }

            Divider()

            Button(role: .destructive) {
                removeMagnet(link)
            } label: {
                Label("Magnet-Link löschen", systemImage: "trash")
            }
        }
    }

    private var emptyMagnetsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "link")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AppTheme.textTertiary)
                Text(magnetLinks.isEmpty ? "Keine Magnet-Links hinterlegt" : "Keine Treffer für diesen Staffel-Filter")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)
            }

            Text(
                magnetLinks.isEmpty
                    ? "Füge über «+ Manuell» eine Magnet-URI ein oder lade Releases über deinen konfigurierten Indexer."
                    : "Wähle «Alle» oder tippe auf Neu laden, um gezielt nach dieser Staffel zu suchen."
            )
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
        if seeders >= 20 { return AppTheme.green }
        if seeders >= 5 { return AppTheme.amber }
        return AppTheme.red
    }

    private func copyMagnet(_ link: MagnetLinkItem) {
        UIPasteboard.general.string = link.magnetURI
        Haptics.success()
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
                            Text("Magnet-URI oder Info-Hash")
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
                                    Text("Einfügen")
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
                            Text("Release-Name (optional)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)

                            TextField(
                                extractedName ?? "z. B. Movie.2024.2160p.UHD.BluRay.x265",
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
                            Text("Dateigrösse (optional)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)

                            TextField("z. B. 24.8 GB", text: $sizeInput)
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
            .navigationTitle("Magnet-Link hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Schliessen") {
                        dismiss()
                    }
                    .foregroundStyle(AppTheme.textSecondary)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Speichern") {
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
    }

    private func saveManualMagnet() {
        let raw = magnetInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleCandidate = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = !titleCandidate.isEmpty
            ? titleCandidate
            : (MagnetURIBuilder.extractDisplayName(from: raw) ?? "Manueller Magnet-Link")

        let directURI = raw.lowercased().hasPrefix("magnet:?") ? raw : nil
        let hashCandidate = directURI == nil ? raw : nil

        guard let normalizedURI = MagnetURIBuilder.normalizeOrBuild(
            directURI: directURI,
            infoHash: hashCandidate,
            displayName: resolvedTitle
        ) else {
            Haptics.medium()
            errorMessage = "Bitte gib eine gültige magnet:?xt=urn:btih:... URI oder einen 40-stelligen Info-Hash ein."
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
            sourceName: "Manuell",
            peers: nil,
            sizeBytes: parsedBytes > 0 ? parsedBytes : nil,
            addedManually: true
        )

        Haptics.success()
        onSave(item)
        dismiss()
    }
}
