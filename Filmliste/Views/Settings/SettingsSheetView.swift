import SwiftData
import SwiftUI

struct SettingsSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Bindable private var settings: AppSettings

    @State private var tmdbTestResult: String?
    @State private var isTestingTMDB = false
    @State private var magnetTestResult: String?
    @State private var isTestingMagnet = false
    @State private var showClearAlert = false

    private let tmdbService = TMDBService()
    private let magnetService = ConfigurableMagnetService()

    @MainActor
    init() {
        self._settings = Bindable(wrappedValue: AppSettings.shared)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                CinemaTheme.ambientBackground

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        tmdbSection
                        magnetSection
                        storageSection
                    }
                    .padding(16)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("Einstellungen & APIs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(CinemaTheme.warmBronze)
                }
            }
        }
        .preferredColorScheme(.dark)
        .alert("Alle Filme löschen?", isPresented: $showClearAlert) {
            Button("Abbrechen", role: .cancel) {}
            Button("Alle löschen", role: .destructive) {
                try? modelContext.delete(model: Movie.self)
                try? modelContext.save()
                Haptics.success()
            }
        } message: {
            Text("Deine gesamte lokale Filmliste wird unwiderruflich gelöscht.")
        }
    }

    // MARK: - TMDB & Streaming Config
    private var tmdbSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "film.circle.fill")
                    .foregroundStyle(CinemaTheme.gold)
                Text("TMDB Metadaten & Streaming")
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(.white)
            }

            Text("Unterstützt sowohl TMDB API-Key (v3) als auch Read-Access-Bearer-Token (v4). Ohne Key nutzt die App den integrierten Offline-Katalog.")
                .font(.system(size: 12))
                .foregroundStyle(CinemaTheme.textSecondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("TMDB API-Key / Bearer Token")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.textSecondary)

                SecureField("TMDB API-Key einfügen...", text: $settings.tmdbAPIKey)
                    .font(.system(size: 13.5))
                    .foregroundStyle(.white)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(CinemaTheme.inputSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Optional: OMDb API-Key (für exakte IMDb-Wertung)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.textSecondary)

                SecureField("Optionaler OMDb-Key...", text: $settings.omdbAPIKey)
                    .font(.system(size: 13.5))
                    .foregroundStyle(.white)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(CinemaTheme.inputSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            HStack {
                Text("Streaming-Region")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white)
                Spacer()
                Picker("Region", selection: $settings.watchRegion) {
                    Text("Schweiz (CH)").tag("CH")
                    Text("Deutschland (DE)").tag("DE")
                    Text("Österreich (AT)").tag("AT")
                    Text("USA (US)").tag("US")
                }
                .tint(CinemaTheme.warmBronze)
            }

            HStack {
                Button {
                    testTMDBConnection()
                } label: {
                    HStack(spacing: 6) {
                        if isTestingTMDB {
                            ProgressView().controlSize(.mini).tint(.white)
                        } else {
                            Image(systemName: "checkmark.shield")
                        }
                        Text("TMDB-Abfrage testen")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(CinemaTheme.ctaTop, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Spacer()
            }

            if let tmdbTestResult {
                Text(tmdbTestResult)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(tmdbTestResult.hasPrefix("✓") ? CinemaTheme.gold : .red.opacity(0.9))
            }
        }
        .padding(15)
        .cinemaCard(cornerRadius: 18)
    }

    // MARK: - Configurable Magnet-Link Indexer
    private var magnetSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "link.circle.fill")
                    .foregroundStyle(CinemaTheme.warmBronze)
                Text("Magnet-Link-Schnittstelle (CH)")
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(.white)
            }

            Text("Modulare Schnittstelle für deinen eigenen Indexer (z. B. Prowlarr / Jackett Torznab oder eigene JSON-API). Es werden ausschliesslich Magnet-URIs (magnet:?xt=urn:btih:...) verarbeitet und lokal gespeichert.")
                .font(.system(size: 12))
                .foregroundStyle(CinemaTheme.textSecondary)

            Picker("Modus", selection: $settings.magnetMode) {
                ForEach(MagnetProviderMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.menu)
            .tint(CinemaTheme.warmBronze)

            if settings.magnetMode != .disabled {
                VStack(alignment: .leading, spacing: 6) {
                    Text(settings.magnetMode == .torznab
                         ? "Torznab Endpoint-URL"
                         : "Custom JSON Endpoint-URL")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.textSecondary)

                    TextField(
                        settings.magnetMode == .torznab
                            ? "http://192.168.1.10:9696/1/api"
                            : "https://mein-indexer.ch/api/search?q={query}&imdb={imdb_id}",
                        text: $settings.magnetEndpointURL
                    )
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(CinemaTheme.inputSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Indexer API-Key / Token (optional)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.textSecondary)

                    SecureField("API-Key...", text: $settings.magnetAPIKey)
                        .font(.system(size: 13))
                        .foregroundStyle(.white)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(CinemaTheme.inputSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                Stepper(
                    "Max. Magnet-Links pro Film: \(settings.magnetMaxResults)",
                    value: $settings.magnetMaxResults,
                    in: 1...15
                )
                .font(.system(size: 13.5))
                .foregroundStyle(.white)

                Button {
                    testMagnetIndexer()
                } label: {
                    HStack(spacing: 6) {
                        if isTestingMagnet {
                            ProgressView().controlSize(.mini).tint(.white)
                        } else {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                        }
                        Text("Indexer testen")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(CinemaTheme.ctaTop, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(settings.magnetEndpointURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if let magnetTestResult {
                    Text(magnetTestResult)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(magnetTestResult.hasPrefix("✓") ? CinemaTheme.gold : .red.opacity(0.9))
                }
            }
        }
        .padding(15)
        .cinemaCard(cornerRadius: 18)
    }

    // MARK: - Local SwiftData & Image Cache Controls
    private var storageSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lokaler Speicher & Cache")
                .font(.system(size: 15.5, weight: .bold))
                .foregroundStyle(.white)

            Button {
                Task {
                    await ImageCacheService.shared.clearDiskCache()
                    Haptics.success()
                }
            } label: {
                HStack {
                    Image(systemName: "photo.badge.arrow.down")
                    Text("Poster-Bildcache leeren")
                    Spacer()
                }
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(CinemaTheme.warmBronze)
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)

            Divider().overlay(CinemaTheme.borderSubtle)

            Button(role: .destructive) {
                showClearAlert = true
            } label: {
                HStack {
                    Image(systemName: "trash")
                    Text("Gesamte Filmliste zurücksetzen")
                    Spacer()
                }
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.red.opacity(0.9))
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
        }
        .padding(15)
        .cinemaCard(cornerRadius: 18)
    }

    // MARK: - Live Connectivity Tests
    private func testTMDBConnection() {
        isTestingTMDB = true
        tmdbTestResult = nil
        Task {
            do {
                let results = try await tmdbService.searchMovies(
                    query: "Gladiator",
                    apiKey: settings.tmdbAPIKey,
                    language: settings.languageCode
                )
                isTestingTMDB = false
                if settings.hasTMDBKey {
                    tmdbTestResult = "✓ TMDB Live verbunden (\(results.count) Treffer geladen)."
                } else {
                    tmdbTestResult = "✓ Offline-Katalog aktiv (\(results.count) Demo-Treffer). Für alle Filme TMDB-Key eintragen."
                }
            } catch {
                isTestingTMDB = false
                tmdbTestResult = "Fehler: \(error.localizedDescription)"
            }
        }
    }

    private func testMagnetIndexer() {
        isTestingMagnet = true
        magnetTestResult = nil
        let cfg = settings.magnetConfiguration
        Task {
            do {
                let items = try await magnetService.searchMagnets(
                    for: MagnetSearchQuery(
                        title: "Dune Part Two",
                        originalTitle: "Dune Part Two",
                        releaseYear: 2024,
                        imdbID: "tt15239678",
                        tmdbID: 693134
                    ),
                    config: cfg
                )
                isTestingMagnet = false
                magnetTestResult = "✓ Verbindung erfolgreich (\(items.count) gültige Magnet-Links empfangen)."
            } catch {
                isTestingMagnet = false
                magnetTestResult = "Fehler: \(error.localizedDescription)"
            }
        }
    }
}
