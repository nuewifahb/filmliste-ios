import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Movie.addedAt, order: .reverse) private var libraryItems: [Movie]

    @Bindable private var settings = AppSettings.shared
    @AppStorage(AppSettings.StorageKeys.libraryViewMode) private var libraryViewModeRaw: String = LibraryViewMode.grid.rawValue

    @State private var showTMDBKey: Bool = false
    @State private var showOMDbKey: Bool = false
    @State private var showMagnetKey: Bool = false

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

    @State private var cacheSizeBytes: Int64 = 0
    @State private var showResetConfirmation: Bool = false

    private let tmdbService = TMDBService()
    private let magnetService = ConfigurableMagnetService()

    private var selectedViewMode: Binding<LibraryViewMode> {
        Binding(
            get: { LibraryViewMode(rawValue: libraryViewModeRaw) ?? .grid },
            set: { newValue in
                libraryViewModeRaw = newValue.rawValue
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                appearanceAndRegionSection
                metadataAPIsSection
                magnetIndexerSection
                storageAndDataSection
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.light()
                        dismiss()
                    } label: {
                        Text("Fertig")
                            .fontWeight(.semibold)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
            .task {
                await reloadCacheSize()
            }
            .confirmationDialog(
                "Gesamte Bibliothek unwiderruflich löschen?",
                isPresented: $showResetConfirmation,
                titleVisibility: .visible
            ) {
                Button("Bibliothek zurücksetzen", role: .destructive) {
                    resetLibrary()
                }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text("Alle gespeicherten Filme, Serien, Bewertungen und Notizen auf diesem Gerät werden gelöscht. Erstelle vorher ein Backup im Profil-Tab.")
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - 1. Darstellung & Region
    private var appearanceAndRegionSection: some View {
        Section {
            Picker("Streaming-Region", selection: $settings.watchRegion) {
                ForEach(WatchRegion.all) { region in
                    Text("\(region.name) (\(region.code))")
                        .tag(region.code)
                }
            }

            Picker("Metadaten-Sprache", selection: $settings.languageCode) {
                ForEach(MetadataLanguage.all) { lang in
                    Text(lang.name)
                        .tag(lang.code)
                }
            }

            Picker("Standard-Ansicht", selection: selectedViewMode) {
                ForEach(LibraryViewMode.allCases) { mode in
                    Label(mode.label, systemImage: mode.symbol)
                        .tag(mode)
                }
            }
        } header: {
            Text("Darstellung & Region")
        } footer: {
            Text("Bestimmt, für welches Land Streaming-Anbieter (z. B. Schweiz CH) und Beschreibungen geladen werden.")
        }
        .listRowBackground(AppTheme.surface)
    }

    // MARK: - 2. Metadaten-APIs
    private var metadataAPIsSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("TMDB API-Key oder v4 Read-Token")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)

                HStack(spacing: 8) {
                    Group {
                        if showTMDBKey {
                            TextField("TMDB API-Key eingeben", text: $settings.tmdbAPIKey)
                        } else {
                            SecureField("TMDB API-Key eingeben", text: $settings.tmdbAPIKey)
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
                    Text("TMDB-Verbindung testen")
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
                Text("OMDb API-Key (optional für exakte IMDb-Werte)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)

                HStack(spacing: 8) {
                    Group {
                        if showOMDbKey {
                            TextField("OMDb API-Key (optional)", text: $settings.omdbAPIKey)
                        } else {
                            SecureField("OMDb API-Key (optional)", text: $settings.omdbAPIKey)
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
            Text("Metadaten-APIs")
        } footer: {
            Text("Ohne OMDb API-Key nutzt Filmliste automatisch die TMDB-Wertung als IMDb-Schätzung.")
        }
        .listRowBackground(AppTheme.surface)
    }

    // MARK: - 3. Magnet-Indexer (CH Eigengebrauch)
    private var magnetIndexerSection: some View {
        Section {
            Picker("Modus", selection: $settings.magnetMode) {
                ForEach(MagnetProviderMode.allCases) { mode in
                    Text(mode.rawValue)
                        .tag(mode)
                }
            }

            if settings.magnetMode != .disabled {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Endpoint-URL")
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
                    Text("API-Key (optional)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.textSecondary)

                    HStack(spacing: 8) {
                        Group {
                            if showMagnetKey {
                                TextField("Indexer API-Key", text: $settings.magnetAPIKey)
                            } else {
                                SecureField("Indexer API-Key", text: $settings.magnetAPIKey)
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
                        Text("Max. Ergebnisse")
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
                        Text("Indexer testen")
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
                        Text("Alle Metadaten & Streams aktualisieren")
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
            Text("Magnet-Indexer (CH Eigengebrauch)")
        } footer: {
            Text("Unterstützt Prowlarr/Jackett (Torznab) sowie eigene JSON-Endpoints. Es werden ausschliesslich magnet:?xt=urn:btih:… Links gespeichert.")
        }
        .listRowBackground(AppTheme.surface)
    }

    // MARK: - 4. Speicher & Daten
    private var storageAndDataSection: some View {
        Section {
            HStack {
                Text("Poster-Cache")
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
                Label("Bild-Cache leeren", systemImage: "trash.slash")
            }

            Button(role: .destructive) {
                Haptics.medium()
                showResetConfirmation = true
            } label: {
                Label("Bibliothek zurücksetzen", systemImage: "trash")
                    .foregroundStyle(AppTheme.red)
            }
            .disabled(libraryItems.isEmpty)
        } header: {
            Text("Speicher & Daten")
        } footer: {
            Text("\(libraryItems.count) Einträge aktuell in SwiftData gespeichert.")
        }
        .listRowBackground(AppTheme.surface)
    }

    private func statusRow(message: String, succeeded: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(succeeded ? AppTheme.green : AppTheme.amber)
            Text(message)
                .font(.caption)
                .foregroundStyle(AppTheme.textSecondary)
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
                tmdbTestMessage = "Verbindung hergestellt, aber keine Treffer erhalten."
            } else {
                Haptics.success()
                tmdbTestSucceeded = true
                tmdbTestMessage = "TMDB aktiv (\(hits.count) Treffer geladen)."
            }
        } catch {
            isTestingTMDB = false
            tmdbTestSucceeded = false
            tmdbTestMessage = "Fehler: \(error.localizedDescription)"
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
            if links.isEmpty {
                magnetTestMessage = "Erreichbar, keine Magnet-Links für Testabfrage gefunden."
            } else {
                magnetTestMessage = "Erfolgreich: \(links.count) Magnet-Links empfangen."
            }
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
        batchFinishedMessage = "\(items.count) Titel erfolgreich aktualisiert."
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
