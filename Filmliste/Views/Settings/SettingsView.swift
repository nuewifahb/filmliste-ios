import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private enum ActiveFileImportKind {
    case markdown
    case json
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Movie.addedAt, order: .reverse) private var libraryItems: [Movie]

    @Bindable private var settings = AppSettings.shared
    @AppStorage(AppSettings.StorageKeys.libraryViewMode)
    private var libraryViewModeRaw: String = LibraryViewMode.grid.rawValue

    // API key visibility
    @State private var showTMDBKey: Bool = false
    @State private var showOMDbKey: Bool = false
    @State private var showMagnetKey: Bool = false

    // Connection tests & batch refresh
    @State private var isTestingTMDB: Bool = false
    @State private var tmdbTestMessage: String?
    @State private var tmdbTestSucceeded: Bool = false

    @State private var isTestingMagnet: Bool = false
    @State private var magnetTestMessage: String?
    @State private var magnetTestSucceeded: Bool = false

    @State private var isBatchRefreshing: Bool = false
    @State private var batchProgressCurrent: Int = 0
    @State private var batchProgressTotal: Int = 0
    @State private var batchFinishedMessage: String?

    // Data & Backup state (moved back into Settings)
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
    @State private var dataBannerMessage: String?
    @State private var dataBannerSucceeded: Bool = true
    @State private var copiedMarkdownFeedback: Bool = false

    // Cache & Reset
    @State private var cacheSizeBytes: Int64 = 0
    @State private var showResetConfirmation: Bool = false

    private let tmdbService = TMDBService()
    private let magnetService = ConfigurableMagnetService()

    private var selectedViewMode: Binding<LibraryViewMode> {
        Binding(
            get: { LibraryViewMode(rawValue: libraryViewModeRaw) ?? .grid },
            set: { libraryViewModeRaw = $0.rawValue }
        )
    }

    private var currentMarkdownString: String {
        BackupAndMarkdownService.exportMarkdown(items: libraryItems)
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
            Form {
                languageAndDisplaySection
                dataAndBackupSection
                metadataAPIsSection
                magnetIndexerSection
                storageSection
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle(L10n.settings)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.light()
                        dismiss()
                    } label: {
                        Text(L10n.done)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
            .task {
                await reloadCacheSize()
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
                    showDataBanner("Filmliste.md ✓", succeeded: true)
                case .failure(let error):
                    showDataBanner(error.localizedDescription, succeeded: false)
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
                    showDataBanner("Filmliste-Backup.json ✓", succeeded: true)
                case .failure(let error):
                    showDataBanner(error.localizedDescription, succeeded: false)
                }
            }
            .confirmationDialog(
                L10n.resetLibraryConfirmTitle,
                isPresented: $showResetConfirmation,
                titleVisibility: .visible
            ) {
                Button(L10n.resetLibrary, role: .destructive) {
                    resetLibrary()
                }
                Button(L10n.cancel, role: .cancel) {}
            } message: {
                Text(L10n.resetLibraryConfirmMessage)
            }
        }
        .preferredColorScheme(.dark)
        .tint(AppTheme.accent)
        .environment(\.locale, settings.appLanguage.locale)
    }

    // MARK: - 1. Language (Deutsch / English) & Display
    private var languageAndDisplaySection: some View {
        Section {
            Picker(L10n.languageLabel, selection: $settings.appLanguage) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(lang.displayName).tag(lang)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: settings.appLanguage) { _, _ in
                Haptics.selection()
            }

            Toggle(L10n.syncTMDBLanguage, isOn: $settings.syncMetadataWithAppLanguage)
                .tint(AppTheme.accent)

            if !settings.syncMetadataWithAppLanguage {
                Picker(L10n.metadataLanguage, selection: $settings.languageCode) {
                    ForEach(MetadataLanguage.all) { lang in
                        Text(L10n.metadataLanguageName(code: lang.code, fallback: lang.name))
                            .tag(lang.code)
                    }
                }
            }

            Picker(L10n.streamingRegion, selection: $settings.watchRegion) {
                ForEach(WatchRegion.all) { region in
                    Text("\(L10n.regionName(code: region.code, fallback: region.name)) (\(region.code))")
                        .tag(region.code)
                }
            }

            Picker(L10n.defaultView, selection: selectedViewMode) {
                ForEach(LibraryViewMode.allCases) { mode in
                    Label(mode.localizedTitle, systemImage: mode.symbol)
                        .tag(mode)
                }
            }
        } header: {
            Text(L10n.sectionLanguageAndDisplay)
        } footer: {
            Text(L10n.displayFooter)
        }
        .listRowBackground(AppTheme.surface)
    }

    // MARK: - 2. Data & Backup (Moved Back Into Settings!)
    private var dataAndBackupSection: some View {
        let mdString = currentMarkdownString

        return Section {
            if let dataBannerMessage {
                statusRow(message: dataBannerMessage, succeeded: dataBannerSucceeded)
            }

            if isImportingFile {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        ProgressView()
                            .controlSize(.small)
                        Text(L10n.importingProgress)
                            .font(.subheadline.weight(.medium))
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
            }

            // Markdown Import
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.markdownImport)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)

                HStack(spacing: 8) {
                    actionChipButton(title: L10n.pasteText, symbol: "doc.on.clipboard") {
                        showingMarkdownPasteSheet = true
                    }
                    actionChipButton(title: L10n.pickFile, symbol: "folder") {
                        activeFileImportKind = .markdown
                        showingFileImporter = true
                    }
                }
            }
            .padding(.vertical, 2)

            // Markdown Export
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.markdownExport)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)

                HStack(spacing: 8) {
                    actionChipButton(title: L10n.saveFile, symbol: "arrow.down.doc", disabled: libraryItems.isEmpty) {
                        markdownExportDocument = TextFileDocument(text: mdString)
                        showingMarkdownExporter = true
                    }

                    actionChipButton(
                        title: copiedMarkdownFeedback ? L10n.copiedClipboard : L10n.copyChecklist,
                        symbol: copiedMarkdownFeedback ? "checkmark" : "doc.on.doc",
                        highlighted: copiedMarkdownFeedback,
                        disabled: libraryItems.isEmpty
                    ) {
                        UIPasteboard.general.string = mdString
                        Haptics.success()
                        withAnimation(.snappy(duration: 0.18)) {
                            copiedMarkdownFeedback = true
                        }
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(1600))
                            withAnimation(.snappy(duration: 0.2)) {
                                copiedMarkdownFeedback = false
                            }
                        }
                    }

                    if !libraryItems.isEmpty {
                        ShareLink(item: mdString, preview: SharePreview("Filmliste.md")) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(AppTheme.textPrimary)
                                .frame(width: 38, height: 34)
                                .background(
                                    AppTheme.surfaceElevated,
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 2)

            // JSON Full Backup
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.jsonBackup)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)

                HStack(spacing: 8) {
                    actionChipButton(title: L10n.saveBackup, symbol: "externaldrive.badge.checkmark", disabled: libraryItems.isEmpty) {
                        exportFullJSONBackup()
                    }

                    actionChipButton(title: L10n.restoreBackup, symbol: "arrow.clockwise.circle") {
                        activeFileImportKind = .json
                        showingFileImporter = true
                    }

                    if let jsonData = try? BackupAndMarkdownService.exportJSONData(items: libraryItems),
                       let jsonText = String(data: jsonData, encoding: .utf8),
                       !libraryItems.isEmpty {
                        ShareLink(item: jsonText, preview: SharePreview("Filmliste-Backup.json")) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(AppTheme.textPrimary)
                                .frame(width: 38, height: 34)
                                .background(
                                    AppTheme.surfaceElevated,
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 2)
        } header: {
            Text(L10n.sectionDataBackup)
        } footer: {
            Text(L10n.markdownFooter)
        }
        .listRowBackground(AppTheme.surface)
    }

    private func actionChipButton(
        title: String,
        symbol: String,
        highlighted: Bool = false,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(.footnote.weight(.semibold))
            }
            .foregroundStyle(highlighted ? Color.black : (disabled ? AppTheme.textTertiary : AppTheme.textPrimary))
            .frame(maxWidth: .infinity)
            .frame(height: 34)
            .background(
                highlighted ? AppTheme.accent : AppTheme.surfaceElevated,
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .lineLimit(1)
            .minimumScaleFactor(0.82)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    // MARK: - 3. Metadata APIs
    private var metadataAPIsSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.tmdbKeyLabel)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)

                HStack(spacing: 8) {
                    Group {
                        if showTMDBKey {
                            TextField(L10n.tmdbKeyPlaceholder, text: $settings.tmdbAPIKey)
                        } else {
                            SecureField(L10n.tmdbKeyPlaceholder, text: $settings.tmdbAPIKey)
                        }
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.subheadline.monospaced())

                    Button {
                        showTMDBKey.toggle()
                    } label: {
                        Image(systemName: showTMDBKey ? "eye.slash" : "eye")
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            Button {
                Task { await testTMDBConnection() }
            } label: {
                HStack(spacing: 8) {
                    if isTestingTMDB {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "network")
                    }
                    Text(L10n.testTMDB)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer()
                }
            }
            .disabled(isTestingTMDB || !settings.hasTMDBKey)

            if let tmdbTestMessage {
                statusRow(message: tmdbTestMessage, succeeded: tmdbTestSucceeded)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.omdbKeyLabel)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)

                HStack(spacing: 8) {
                    Group {
                        if showOMDbKey {
                            TextField(L10n.omdbKeyPlaceholder, text: $settings.omdbAPIKey)
                        } else {
                            SecureField(L10n.omdbKeyPlaceholder, text: $settings.omdbAPIKey)
                        }
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.subheadline.monospaced())

                    Button {
                        showOMDbKey.toggle()
                    } label: {
                        Image(systemName: showOMDbKey ? "eye.slash" : "eye")
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        } header: {
            Text(L10n.sectionMetadataAPIs)
        } footer: {
            Text(L10n.omdbFooter)
        }
        .listRowBackground(AppTheme.surface)
    }

    // MARK: - 4. Magnet Indexer
    private var magnetIndexerSection: some View {
        Section {
            Picker(L10n.modeLabel, selection: $settings.magnetMode) {
                ForEach(MagnetProviderMode.allCases) { mode in
                    Text(mode.localizedTitle)
                        .tag(mode)
                }
            }

            if settings.magnetMode != .disabled {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.endpointLabel)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.textSecondary)

                    TextField(
                        settings.magnetMode == .torznab
                            ? "http://192.168.1.50:9696/1/api"
                            : "https://indexer.local/api/magnets",
                        text: $settings.magnetEndpointURL
                    )
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.subheadline.monospaced())
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.apiKeyOptional)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.textSecondary)

                    HStack(spacing: 8) {
                        Group {
                            if showMagnetKey {
                                TextField("API-Key", text: $settings.magnetAPIKey)
                            } else {
                                SecureField("API-Key", text: $settings.magnetAPIKey)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.subheadline.monospaced())

                        Button {
                            showMagnetKey.toggle()
                        } label: {
                            Image(systemName: showMagnetKey ? "eye.slash" : "eye")
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Stepper(value: $settings.magnetMaxResults, in: 3...25) {
                    HStack {
                        Text(L10n.maxResults)
                        Spacer()
                        Text("\(settings.magnetMaxResults)")
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }

                Button {
                    Task { await testMagnetIndexer() }
                } label: {
                    HStack(spacing: 8) {
                        if isTestingMagnet {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "bolt.horizontal.circle")
                        }
                        Text(L10n.testIndexer)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Spacer()
                    }
                }
                .disabled(isTestingMagnet || !settings.magnetConfiguration.isEnabled)

                if let magnetTestMessage {
                    statusRow(message: magnetTestMessage, succeeded: magnetTestSucceeded)
                }
            }

            Button {
                Task { await refreshAllLibraryMetadata() }
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        if isBatchRefreshing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text(L10n.refreshAllLibrary)
                            .lineLimit(1)

                        Spacer()

                        if isBatchRefreshing && batchProgressTotal > 0 {
                            Text("\(batchProgressCurrent)/\(batchProgressTotal)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                    }

                    if isBatchRefreshing && batchProgressTotal > 0 {
                        ProgressView(
                            value: Double(batchProgressCurrent),
                            total: Double(max(1, batchProgressTotal))
                        )
                        .tint(AppTheme.accent)
                    }
                }
            }
            .disabled(isBatchRefreshing || libraryItems.isEmpty)

            if let batchFinishedMessage {
                statusRow(message: batchFinishedMessage, succeeded: true)
            }
        } header: {
            Text(L10n.sectionMagnetIndexer)
        } footer: {
            Text(L10n.indexerFooter)
        }
        .listRowBackground(AppTheme.surface)
    }

    // MARK: - 5. Storage
    private var storageSection: some View {
        Section {
            HStack {
                Text(L10n.posterCache)
                Spacer()
                Text(ImageCacheService.formattedByteCount(cacheSizeBytes))
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.textSecondary)
            }

            Button {
                Task {
                    Haptics.medium()
                    await ImageCacheService.shared.clearDiskCache()
                    await reloadCacheSize()
                }
            } label: {
                Label(L10n.clearCache, systemImage: "trash.slash")
            }

            Button(role: .destructive) {
                Haptics.medium()
                showResetConfirmation = true
            } label: {
                Label(L10n.resetLibrary, systemImage: "trash")
                    .foregroundStyle(AppTheme.red)
            }
            .disabled(libraryItems.isEmpty)
        } header: {
            Text(L10n.sectionStorage)
        } footer: {
            Text(L10n.entries(libraryItems.count))
        }
        .listRowBackground(AppTheme.surface)
    }

    private func statusRow(message: String, succeeded: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(succeeded ? AppTheme.seederGreen : AppTheme.amber)
            Text(message)
                .font(.caption)
                .foregroundStyle(AppTheme.textSecondary)
        }
    }

    // MARK: - Data & Backup Helpers
    private func exportFullJSONBackup() {
        do {
            let data = try BackupAndMarkdownService.exportJSONData(items: libraryItems)
            jsonExportDocument = JSONBackupFileDocument(data: data)
            showingJSONExporter = true
        } catch {
            showDataBanner(error.localizedDescription, succeeded: false)
        }
    }

    private func handleImportedFile(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            showDataBanner(error.localizedDescription, succeeded: false)
        case .success(let urls):
            guard let url = urls.first else { return }
            let kind = activeFileImportKind

            let accessed = url.startAccessingSecurityScopedResource()
            let data: Data
            do {
                data = try Data(contentsOf: url)
            } catch {
                if accessed { url.stopAccessingSecurityScopedResource() }
                showDataBanner(error.localizedDescription, succeeded: false)
                return
            }
            if accessed { url.stopAccessingSecurityScopedResource() }

            switch kind {
            case .json:
                do {
                    let report = try BackupAndMarkdownService.importJSONData(data, into: modelContext)
                    presentImportSummary(report: report, sourceLabel: "Backup")
                } catch {
                    showDataBanner(error.localizedDescription, succeeded: false)
                }

            case .markdown:
                let text = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .isoLatin1)
                    ?? ""
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    showDataBanner("Empty Markdown file.", succeeded: false)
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
        let msg = L10n.importSummary(
            source: sourceLabel,
            added: report.added,
            updated: report.updated,
            skipped: report.skipped
        )
        showDataBanner(msg, succeeded: true)
    }

    private func showDataBanner(_ message: String, succeeded: Bool) {
        withAnimation(.snappy(duration: 0.2)) {
            dataBannerMessage = message
            dataBannerSucceeded = succeeded
        }
    }

    // MARK: - Actions
    private func reloadCacheSize() async {
        cacheSizeBytes = await ImageCacheService.shared.diskCacheSizeBytes()
    }

    private func testTMDBConnection() async {
        let key = settings.cleanTMDBKey
        guard !key.isEmpty else { return }

        isTestingTMDB = true
        tmdbTestMessage = nil

        do {
            let hits = try await tmdbService.searchMulti(
                query: "Dune",
                filter: .all,
                apiKey: key,
                language: settings.languageCode
            )
            isTestingTMDB = false
            if hits.isEmpty {
                tmdbTestSucceeded = false
                tmdbTestMessage = "0 results."
            } else {
                Haptics.success()
                tmdbTestSucceeded = true
                tmdbTestMessage = "TMDB OK (\(hits.count))"
            }
        } catch {
            isTestingTMDB = false
            tmdbTestSucceeded = false
            tmdbTestMessage = error.localizedDescription
        }
    }

    private func testMagnetIndexer() async {
        let config = settings.magnetConfiguration
        guard config.isEnabled else { return }

        isTestingMagnet = true
        magnetTestMessage = nil

        let testQuery = MagnetSearchQuery(
            mediaType: .movie,
            title: "Dune: Part Two",
            originalTitle: "Dune: Part Two",
            releaseYear: 2024,
            imdbID: "tt15239678",
            tmdbID: 693134
        )

        do {
            let links = try await magnetService.searchMagnets(for: testQuery, config: config)
            isTestingMagnet = false
            Haptics.success()
            magnetTestSucceeded = true
            magnetTestMessage = "OK (\(links.count))"
        } catch {
            isTestingMagnet = false
            magnetTestSucceeded = false
            magnetTestMessage = error.localizedDescription
        }
    }

    private func refreshAllLibraryMetadata() async {
        let items = libraryItems
        guard !items.isEmpty else { return }

        isBatchRefreshing = true
        batchFinishedMessage = nil
        batchProgressTotal = items.count
        batchProgressCurrent = 0

        for (index, item) in items.enumerated() {
            batchProgressCurrent = index + 1
            await LibraryIndexer.shared.refreshMetadata(
                for: item,
                includeMagnets: settings.magnetConfiguration.isEnabled,
                in: modelContext
            )
        }

        isBatchRefreshing = false
        Haptics.success()
        batchFinishedMessage = "✓ \(L10n.titles(items.count))"
        await reloadCacheSize()
    }

    private func resetLibrary() {
        for item in libraryItems {
            modelContext.delete(item)
        }
        try? modelContext.save()
        Haptics.success()
    }
}
