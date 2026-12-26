import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private enum ActiveFileImportKind {
    case markdown
    case json
}

struct ProfileView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Movie.addedAt, order: .reverse) private var items: [Movie]

    @State private var showingSettings: Bool = false
    @State private var showingMarkdownPasteSheet: Bool = false

    @State private var activeFileImportKind: ActiveFileImportKind = .markdown
    @State private var showingFileImporter: Bool = false

    @State private var markdownExportDocument = TextFileDocument(text: "")
    @State private var showingMarkdownExporter: Bool = false

    @State private var jsonExportDocument = JSONBackupFileDocument(data: Data())
    @State private var showingJSONExporter: Bool = false

    @State private var isImportingFile: Bool = false
    @State private var importProgressCurrent: Int = 0
    @State private var importProgressTotal: Int = 0

    @State private var statusBannerMessage: String?
    @State private var statusBannerIsError: Bool = false
    @State private var copiedMarkdownFeedback: Bool = false

    // MARK: - Computed Statistics
    private var totalCount: Int { items.count }
    private var movieCount: Int { items.filter { !$0.isSeries }.count }
    private var seriesCount: Int { items.filter { $0.isSeries }.count }
    private var watchedCount: Int { items.filter { $0.isWatched }.count }
    private var openWatchlistCount: Int { items.filter { $0.isWatchlist && !$0.isWatched }.count }

    private var completionPercent: Int {
        guard totalCount > 0 else { return 0 }
        return Int((Double(watchedCount) / Double(totalCount) * 100.0).rounded())
    }

    private var totalWatchedMinutes: Int {
        items.reduce(0) { $0 + $1.watchedMinutes }
    }

    private var formattedWatchDuration: String {
        let totalMins = totalWatchedMinutes
        guard totalMins > 0 else { return "0 Std." }
        let totalHours = totalMins / 60
        let remMinutes = totalMins % 60
        let days = totalHours / 24
        let remHours = totalHours % 24

        if days > 0 {
            return "\(days) Tg. \(remHours) Std."
        } else if totalHours > 0 && remMinutes > 0 {
            return "\(totalHours) Std. \(remMinutes) Min."
        } else if totalHours > 0 {
            return "\(totalHours) Std."
        }
        return "\(remMinutes) Min."
    }

    private var ratedValues: [Double] {
        items.compactMap { $0.userRating }
    }

    private var averageUserRating: Double? {
        let vals = ratedValues
        guard !vals.isEmpty else { return nil }
        return vals.reduce(0.0, +) / Double(vals.count)
    }

    /// 5 buckets across 1–10: 1–2.5, 3–4.5, 5–6.5, 7–8.5, 9–10
    private var ratingBuckets: [(label: String, count: Int)] {
        let vals = ratedValues
        let b1 = vals.filter { $0 < 3.0 }.count
        let b2 = vals.filter { $0 >= 3.0 && $0 < 5.0 }.count
        let b3 = vals.filter { $0 >= 5.0 && $0 < 7.0 }.count
        let b4 = vals.filter { $0 >= 7.0 && $0 < 9.0 }.count
        let b5 = vals.filter { $0 >= 9.0 }.count
        return [
            ("1–2", b1),
            ("3–4", b2),
            ("5–6", b3),
            ("7–8", b4),
            ("9–10", b5)
        ]
    }

    private struct GenreStat: Identifiable {
        let name: String
        let count: Int
        let ratio: Double
        var id: String { name }
    }

    private var topGenres: [GenreStat] {
        guard !items.isEmpty else { return [] }
        var counts: [String: Int] = [:]
        for item in items {
            for genre in item.genres {
                counts[genre, default: 0] += 1
            }
        }
        let sorted = counts.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key < rhs.key
        }
        let top = Array(sorted.prefix(6))
        let denom = Double(max(1, items.count))
        return top.map { pair in
            GenreStat(name: pair.key, count: pair.value, ratio: min(1.0, Double(pair.value) / denom))
        }
    }

    private struct ProviderCoverageStat: Identifiable {
        let name: String
        let count: Int
        let percent: Int
        let ratio: Double
        var id: String { name }
    }

    private var swissProviderCoverage: [ProviderCoverageStat] {
        let coreProviders = [
            "Netflix",
            "Prime Video",
            "Disney+",
            "Apple TV+",
            "Sky/WOW",
            "blue TV",
            "HBO Max",
            "Paramount+"
        ]
        let denom = max(1, items.count)

        let stats = coreProviders.map { provider -> ProviderCoverageStat in
            let token = "|\(provider)|"
            let matching = items.filter { $0.providerKey.contains(token) }.count
            let ratio = items.isEmpty ? 0.0 : Double(matching) / Double(denom)
            let pct = items.isEmpty ? 0 : Int((ratio * 100.0).rounded())
            return ProviderCoverageStat(name: provider, count: matching, percent: pct, ratio: min(1.0, ratio))
        }

        return stats.sorted { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            return coreProviders.firstIndex(of: lhs.name) ?? 0 < coreProviders.firstIndex(of: rhs.name) ?? 0
        }
    }

    private var currentMarkdownString: String {
        BackupAndMarkdownService.exportMarkdown(items: items)
    }

    private var importerAllowedTypes: [UTType] {
        switch activeFileImportKind {
        case .markdown:
            var types: [UTType] = [.plainText, .utf8PlainText]
            if let md = UTType(filenameExtension: "md") {
                types.insert(md, at: 0)
            }
            return types
        case .json:
            return [.json]
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let statusBannerMessage {
                        feedbackBanner(message: statusBannerMessage, isError: statusBannerIsError)
                    }

                    if isImportingFile {
                        importProgressCard
                    }

                    summaryStatsGrid
                    averageRatingCard
                    favoriteGenresCard
                    streamingCoverageCard
                    dataAndBackupSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Profil")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.light()
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(AppTheme.textPrimary)
                    }
                    .accessibilityLabel("Einstellungen")
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showingMarkdownPasteSheet) {
                MarkdownImportSheet { report in
                    presentImportSummary(report: report, sourceLabel: "Markdown")
                }
            }
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: importerAllowedTypes,
                allowsMultipleSelection: false
            ) { result in
                handleImportedFile(result)
            }
            .fileExporter(
                isPresented: $showingMarkdownExporter,
                document: markdownExportDocument,
                contentType: .plainText,
                defaultFilename: "Filmliste.md"
            ) { result in
                switch result {
                case .success:
                    Haptics.success()
                    showBanner("Filmliste.md erfolgreich exportiert.", isError: false)
                case .failure(let error):
                    showBanner("Export fehlgeschlagen: \(error.localizedDescription)", isError: true)
                }
            }
            .fileExporter(
                isPresented: $showingJSONExporter,
                document: jsonExportDocument,
                contentType: .json,
                defaultFilename: "Filmliste-Backup.json"
            ) { result in
                switch result {
                case .success:
                    Haptics.success()
                    showBanner("JSON-Vollbackup erfolgreich gespeichert.", isError: false)
                case .failure(let error):
                    showBanner("Backup fehlgeschlagen: \(error.localizedDescription)", isError: true)
                }
            }
        }
    }

    // MARK: - 1. 2x2 Summary Stat Cards
    private var summaryStatsGrid: some View {
        let columns = [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12)
        ]

        return LazyVGrid(columns: columns, spacing: 12) {
            statCard(
                title: "Bibliothek",
                symbol: "square.grid.2x2.fill",
                symbolColor: AppTheme.accent,
                value: "\(totalCount)",
                subtitle: "\(movieCount) \(movieCount == 1 ? "Film" : "Filme") • \(seriesCount) \(seriesCount == 1 ? "Serie" : "Serien")"
            )

            statCard(
                title: "Gesehen",
                symbol: "checkmark.circle.fill",
                symbolColor: AppTheme.green,
                value: "\(watchedCount)",
                subtitle: "\(completionPercent) % abgeschlossen"
            )

            statCard(
                title: "Watchlist",
                symbol: "bookmark.fill",
                symbolColor: AppTheme.imdbGold,
                value: "\(openWatchlistCount)",
                subtitle: "Noch offen"
            )

            statCard(
                title: "Schauzeit",
                symbol: "clock.fill",
                symbolColor: Color(red: 100.0 / 255.0, green: 210.0 / 255.0, blue: 255.0 / 255.0),
                value: formattedWatchDuration,
                subtitle: watchedCount == 1 ? "1 gesehener Titel" : "\(watchedCount) gesehene Titel"
            )
        }
    }

    private func statCard(
        title: String,
        symbol: String,
        symbolColor: Color,
        value: String,
        subtitle: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(symbolColor)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AppTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(AppTheme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    // MARK: - 2. Average Personal Rating Card
    private var averageRatingCard: some View {
        let count = ratedValues.count
        let buckets = ratingBuckets
        let maxBucket = max(1, buckets.map { $0.count }.max() ?? 1)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Durchschnittliche Bewertung")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.textSecondary)

                    if let avg = averageUserRating {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("Ø \(RatingFormatter.average(avg)) / 10")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.textPrimary)
                        }
                    } else {
                        Text("Noch keine Bewertungen")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }

                Spacer()

                Text(count == 1 ? "aus 1 Bewertung" : "aus \(count) Bewertungen")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if count > 0 {
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(buckets, id: \.label) { bucket in
                        VStack(spacing: 5) {
                            ZStack(alignment: .bottom) {
                                Capsule(style: .continuous)
                                    .fill(AppTheme.surfaceElevated)
                                    .frame(height: 36)

                                Capsule(style: .continuous)
                                    .fill(bucket.count > 0 ? AppTheme.accent : Color.clear)
                                    .frame(height: max(bucket.count > 0 ? 6 : 0, 36.0 * CGFloat(bucket.count) / CGFloat(maxBucket)))
                            }

                            Text(bucket.label)
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.textTertiary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(16)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    // MARK: - 3. Lieblings-Genres
    private var favoriteGenresCard: some View {
        let genres = topGenres

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Lieblings-Genres")
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)
                Spacer()
                if !genres.isEmpty {
                    Text("Top \(genres.count)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.textSecondary)
                }
            }

            if genres.isEmpty {
                Text("Füge Filme oder Serien hinzu, um deine meistgesehenen Genres zu sehen.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textSecondary)
            } else {
                VStack(spacing: 11) {
                    ForEach(genres) { stat in
                        let pct = Int((stat.ratio * 100.0).rounded())
                        VStack(spacing: 5) {
                            HStack {
                                Text(stat.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(stat.count) • \(pct) %")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(AppTheme.textSecondary)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }

                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule(style: .continuous)
                                        .fill(AppTheme.surfaceElevated)
                                    Capsule(style: .continuous)
                                        .fill(AppTheme.accent)
                                        .frame(width: max(6, proxy.size.width * stat.ratio))
                                }
                            }
                            .frame(height: 7)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    // MARK: - 4. Streaming-Abdeckung (CH)
    private var streamingCoverageCard: some View {
        let coverage = swissProviderCoverage

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Streaming-Abdeckung (CH)")
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)
                Spacer()
                Text("Bibliothek")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)
            }

            VStack(spacing: 11) {
                ForEach(coverage) { stat in
                    HStack(spacing: 10) {
                        ProviderIconBadge(
                            provider: StreamingProvider(id: stat.name, name: stat.name),
                            size: 22
                        )

                        VStack(spacing: 5) {
                            HStack {
                                Text(stat.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(stat.count) • \(stat.percent) %")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(AppTheme.textSecondary)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }

                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule(style: .continuous)
                                        .fill(AppTheme.surfaceElevated)
                                    if stat.count > 0 {
                                        Capsule(style: .continuous)
                                            .fill(AppTheme.providerColor(for: stat.name))
                                            .frame(width: max(6, proxy.size.width * stat.ratio))
                                    }
                                }
                            }
                            .frame(height: 7)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    // MARK: - 5. Daten & Backup Section
    private var dataAndBackupSection: some View {
        let mdString = currentMarkdownString

        return VStack(alignment: .leading, spacing: 14) {
            Text("Daten & Backup")
                .font(.headline)
                .foregroundStyle(AppTheme.textPrimary)

            // Markdown Import Card
            VStack(alignment: .leading, spacing: 10) {
                Label("Markdown importieren", systemImage: "square.and.arrow.down")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)

                Text("Importiere Checklisten im Format `- [ ] Titel` oder `- [x] Titel 8.5/10 Kommentar` inklusive automatischer TMDB-Auflösung.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textSecondary)

                HStack(spacing: 10) {
                    Button {
                        Haptics.light()
                        showingMarkdownPasteSheet = true
                    } label: {
                        Label("Text einfügen", systemImage: "doc.on.clipboard")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                AppTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        Haptics.light()
                        activeFileImportKind = .markdown
                        showingFileImporter = true
                    } label: {
                        Label("Datei (.md / .txt)", systemImage: "folder")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                AppTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
            )

            // Markdown Export Card
            VStack(alignment: .leading, spacing: 10) {
                Label("Markdown exportieren", systemImage: "checklist")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)

                Text("Exportiert alle Filme und Serien als saubere Markdown-Checkliste (`Filmliste.md`).")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textSecondary)

                HStack(spacing: 8) {
                    Button {
                        Haptics.light()
                        markdownExportDocument = TextFileDocument(text: mdString)
                        showingMarkdownExporter = true
                    } label: {
                        Label("Speichern", systemImage: "arrow.down.doc")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                AppTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(items.isEmpty)

                    ShareLink(item: mdString, preview: SharePreview("Filmliste.md")) {
                        Label("Teilen", systemImage: "square.and.arrow.up")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                AppTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(items.isEmpty)
                }

                Button {
                    UIPasteboard.general.string = mdString
                    Haptics.success()
                    withAnimation(.snappy(duration: 0.2)) {
                        copiedMarkdownFeedback = true
                    }
                    Task {
                        try? await Task.sleep(for: .milliseconds(1600))
                        withAnimation(.snappy(duration: 0.2)) {
                            copiedMarkdownFeedback = false
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: copiedMarkdownFeedback ? "checkmark.circle.fill" : "doc.on.doc")
                            .foregroundStyle(copiedMarkdownFeedback ? AppTheme.green : AppTheme.textPrimary)
                        Text(copiedMarkdownFeedback ? "In Zwischenablage kopiert ✓" : "In Zwischenablage kopieren")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        AppTheme.surfaceElevated,
                        in: RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .disabled(items.isEmpty)
            }
            .padding(14)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
            )

            // Full JSON Backup Card
            VStack(alignment: .leading, spacing: 10) {
                Label("JSON-Vollbackup", systemImage: "externaldrive.badge.checkmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)

                Text("Sichert alle Metadaten, Serien-Staffeln, CH-Streams, Magnet-Links, Bewertungen und Kommentare verlustfrei.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textSecondary)

                HStack(spacing: 8) {
                    Button {
                        exportFullJSONBackup()
                    } label: {
                        Label("Backup speichern", systemImage: "arrow.down.doc.fill")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                AppTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(items.isEmpty)

                    if let jsonData = try? BackupAndMarkdownService.exportJSONData(items: items),
                       let jsonText = String(data: jsonData, encoding: .utf8),
                       !items.isEmpty {
                        ShareLink(item: jsonText, preview: SharePreview("Filmliste-Backup.json")) {
                            Label("Teilen", systemImage: "square.and.arrow.up")
                                .font(.footnote.weight(.semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(
                                    AppTheme.surfaceElevated,
                                    in: RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button {
                    Haptics.light()
                    activeFileImportKind = .json
                    showingFileImporter = true
                } label: {
                    Label("JSON-Backup wiederherstellen", systemImage: "arrow.clockwise.circle")
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            AppTheme.surfaceElevated,
                            in: RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(14)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
            )
        }
    }

    // MARK: - Status & Progress Banners
    private func feedbackBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? AppTheme.amber : AppTheme.green)

            Text(message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AppTheme.textPrimary)

            Spacer()

            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    statusBannerMessage = nil
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.textTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(
            AppTheme.surfaceElevated,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    private var importProgressCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ProgressView()
                    .controlSize(.small)
                Text("Importiere & indexiere Titel …")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                Spacer()
                if importProgressTotal > 0 {
                    Text("\(importProgressCurrent)/\(importProgressTotal)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.textSecondary)
                }
            }

            if importProgressTotal > 0 {
                ProgressView(
                    value: Double(importProgressCurrent),
                    total: Double(max(1, importProgressTotal))
                )
                .tint(AppTheme.accent)
            }
        }
        .padding(14)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    // MARK: - File Import & Export Handlers
    private func exportFullJSONBackup() {
        do {
            let data = try BackupAndMarkdownService.exportJSONData(items: items)
            jsonExportDocument = JSONBackupFileDocument(data: data)
            Haptics.light()
            showingJSONExporter = true
        } catch {
            showBanner("JSON-Export fehlgeschlagen: \(error.localizedDescription)", isError: true)
        }
    }

    private func handleImportedFile(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            showBanner("Datei konnte nicht geöffnet werden: \(error.localizedDescription)", isError: true)
        case .success(let urls):
            guard let url = urls.first else { return }
            let kind = activeFileImportKind

            let accessed = url.startAccessingSecurityScopedResource()
            let data: Data
            do {
                data = try Data(contentsOf: url)
            } catch {
                if accessed { url.stopAccessingSecurityScopedResource() }
                showBanner("Datei konnte nicht gelesen werden: \(error.localizedDescription)", isError: true)
                return
            }
            if accessed { url.stopAccessingSecurityScopedResource() }

            switch kind {
            case .json:
                do {
                    let report = try BackupAndMarkdownService.importJSONData(data, into: modelContext)
                    presentImportSummary(report: report, sourceLabel: "Backup")
                } catch {
                    showBanner("JSON-Wiederherstellung fehlgeschlagen: \(error.localizedDescription)", isError: true)
                }

            case .markdown:
                let text = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .isoLatin1)
                    ?? ""
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    showBanner("Die gewählte Markdown-Datei ist leer.", isError: true)
                    return
                }

                isImportingFile = true
                importProgressCurrent = 0
                importProgressTotal = 0

                Task {
                    let report = await BackupAndMarkdownService.importMarkdown(
                        text,
                        into: modelContext,
                        onProgress: { current, total in
                            Task { @MainActor in
                                importProgressCurrent = current
                                importProgressTotal = total
                            }
                        }
                    )
                    isImportingFile = false
                    presentImportSummary(report: report, sourceLabel: "Markdown")
                }
            }
        }
    }

    private func presentImportSummary(report: MarkdownImportReport, sourceLabel: String) {
        Haptics.success()
        var summary = "\(sourceLabel): \(report.added) hinzugefügt, \(report.updated) aktualisiert"
        if report.skipped > 0 {
            summary += " (\(report.skipped) übersprungen)"
        }
        showBanner(summary, isError: false)
    }

    private func showBanner(_ message: String, isError: Bool) {
        withAnimation(.snappy(duration: 0.22)) {
            statusBannerMessage = message
            statusBannerIsError = isError
        }
    }
}

// MARK: - Markdown Checklist Paste & Live Preview Sheet
struct MarkdownImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let onCompleted: (MarkdownImportReport) -> Void

    @State private var markdownText: String = ""
    @State private var isImporting: Bool = false
    @State private var progressCurrent: Int = 0
    @State private var progressTotal: Int = 0

    private let placeholderExample = """
    - [ ] Thor: Ragnarok
    - [x] Dune: Part Two 8.5/10 Bildgewaltiges Meisterwerk
    - [x] Severance 9/10
    """

    private var parsedEntries: [ParsedMarkdownEntry] {
        BackupAndMarkdownService.parseMarkdown(markdownText)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Markdown-Checkliste")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)

                            Spacer()

                            Button {
                                if let clip = UIPasteboard.general.string, !clip.isEmpty {
                                    Haptics.light()
                                    markdownText = clip
                                }
                            } label: {
                                Label("Aus Zwischenablage", systemImage: "doc.on.clipboard")
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(AppTheme.accent)
                        }

                        ZStack(alignment: .topLeading) {
                            if markdownText.isEmpty {
                                Text(placeholderExample)
                                    .font(.subheadline.monospaced())
                                    .foregroundStyle(AppTheme.textTertiary)
                                    .padding(12)
                            }

                            TextEditor(text: $markdownText)
                                .scrollContentBackground(.hidden)
                                .font(.subheadline.monospaced())
                                .foregroundStyle(AppTheme.textPrimary)
                                .frame(minHeight: 190)
                                .padding(8)
                        }
                        .background(
                            AppTheme.surface,
                            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                        )
                    }

                    // Live Preview
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Erkannte Einträge")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)
                            Spacer()
                            Text("\(parsedEntries.count)")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(parsedEntries.isEmpty ? AppTheme.textTertiary : AppTheme.accent)
                        }

                        if parsedEntries.isEmpty {
                            Text("Jede Zeile mit `- [ ] Titel` (Watchlist) oder `- [x] Titel 8.5/10 Kommentar` (Gesehen) wird automatisch erkannt.")
                                .font(.caption)
                                .foregroundStyle(AppTheme.textSecondary)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    AppTheme.surface,
                                    in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                                )
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(Array(parsedEntries.prefix(8).enumerated()), id: \.offset) { _, entry in
                                    HStack(spacing: 8) {
                                        Image(systemName: entry.isWatched ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(entry.isWatched ? AppTheme.green : AppTheme.textTertiary)

                                        Text(entry.title)
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(AppTheme.textPrimary)
                                            .lineLimit(1)

                                        if let yearHint = entry.yearHint {
                                            Text("(\(String(yearHint)))")
                                                .font(.caption2)
                                                .foregroundStyle(AppTheme.textTertiary)
                                                .lineLimit(1)
                                        }

                                        Spacer(minLength: 4)

                                        if let rating = entry.userRating {
                                            PersonalRatingBadge(rating: rating, compact: true)
                                        }
                                    }
                                }

                                if parsedEntries.count > 8 {
                                    Text("+ \(parsedEntries.count - 8) weitere Einträge")
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(AppTheme.textSecondary)
                                }
                            }
                            .padding(12)
                            .background(
                                AppTheme.surface,
                                in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                            )
                        }
                    }

                    if isImporting {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Löse Titel & Metadaten auf …")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                Spacer()
                                if progressTotal > 0 {
                                    Text("\(progressCurrent)/\(progressTotal)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(AppTheme.textSecondary)
                                }
                            }

                            if progressTotal > 0 {
                                ProgressView(
                                    value: Double(progressCurrent),
                                    total: Double(max(1, progressTotal))
                                )
                                .tint(AppTheme.accent)
                            }
                        }
                        .padding(12)
                        .background(
                            AppTheme.surface,
                            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                        )
                    }
                }
                .padding(16)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Markdown importieren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Abbrechen") {
                        dismiss()
                    }
                    .disabled(isImporting)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await runImport() }
                    } label: {
                        Text("Importieren")
                            .fontWeight(.semibold)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .disabled(parsedEntries.isEmpty || isImporting)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func runImport() async {
        isImporting = true
        progressCurrent = 0
        progressTotal = parsedEntries.count

        let report = await BackupAndMarkdownService.importMarkdown(
            markdownText,
            into: modelContext,
            onProgress: { current, total in
                Task { @MainActor in
                    progressCurrent = current
                    progressTotal = total
                }
            }
        )

        isImporting = false
        onCompleted(report)
        dismiss()
    }
}
