import Foundation
import Observation

enum MagnetProviderMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case customJSON = "Custom JSON API"
    case torznab = "Torznab (Prowlarr / Jackett)"
    case disabled = "Deaktiviert (Nur Manuell)"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .customJSON: return "JSON-API"
        case .torznab: return "Torznab"
        case .disabled: return "Aus"
        }
    }
}

struct MagnetIndexerConfiguration: Codable, Hashable, Sendable {
    var mode: MagnetProviderMode
    var endpointURL: String
    var apiKey: String
    var maxResults: Int

    var isEnabled: Bool {
        mode != .disabled && !endpointURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct WatchRegion: Identifiable, Hashable {
    let code: String
    let name: String
    var id: String { code }

    static let all: [WatchRegion] = [
        WatchRegion(code: "CH", name: "Schweiz"),
        WatchRegion(code: "DE", name: "Deutschland"),
        WatchRegion(code: "AT", name: "Österreich"),
        WatchRegion(code: "FR", name: "Frankreich"),
        WatchRegion(code: "IT", name: "Italien"),
        WatchRegion(code: "GB", name: "Grossbritannien"),
        WatchRegion(code: "US", name: "USA")
    ]
}

struct MetadataLanguage: Identifiable, Hashable {
    let code: String
    let name: String
    var id: String { code }

    static let all: [MetadataLanguage] = [
        MetadataLanguage(code: "de-DE", name: "Deutsch"),
        MetadataLanguage(code: "en-US", name: "Englisch"),
        MetadataLanguage(code: "fr-FR", name: "Französisch"),
        MetadataLanguage(code: "it-IT", name: "Italienisch")
    ]
}

@MainActor
@Observable
final class AppSettings {
    static let shared = AppSettings()

    var tmdbAPIKey: String {
        didSet { UserDefaults.standard.set(tmdbAPIKey, forKey: Keys.tmdbAPIKey) }
    }

    var omdbAPIKey: String {
        didSet { UserDefaults.standard.set(omdbAPIKey, forKey: Keys.omdbAPIKey) }
    }

    var watchRegion: String {
        didSet { UserDefaults.standard.set(watchRegion, forKey: Keys.watchRegion) }
    }

    var languageCode: String {
        didSet { UserDefaults.standard.set(languageCode, forKey: Keys.languageCode) }
    }

    var magnetMode: MagnetProviderMode {
        didSet { UserDefaults.standard.set(magnetMode.rawValue, forKey: Keys.magnetMode) }
    }

    var magnetEndpointURL: String {
        didSet { UserDefaults.standard.set(magnetEndpointURL, forKey: Keys.magnetEndpointURL) }
    }

    var magnetAPIKey: String {
        didSet { UserDefaults.standard.set(magnetAPIKey, forKey: Keys.magnetAPIKey) }
    }

    var magnetMaxResults: Int {
        didSet { UserDefaults.standard.set(magnetMaxResults, forKey: Keys.magnetMaxResults) }
    }

    var hasSeededInitialCatalog: Bool {
        didSet { UserDefaults.standard.set(hasSeededInitialCatalog, forKey: Keys.hasSeededInitialCatalog) }
    }

    private enum Keys {
        static let tmdbAPIKey = "filmliste.tmdbAPIKey"
        static let omdbAPIKey = "filmliste.omdbAPIKey"
        static let watchRegion = "filmliste.watchRegion"
        static let languageCode = "filmliste.languageCode"
        static let magnetMode = "filmliste.magnetMode"
        static let magnetEndpointURL = "filmliste.magnetEndpointURL"
        static let magnetAPIKey = "filmliste.magnetAPIKey"
        static let magnetMaxResults = "filmliste.magnetMaxResults"
        static let hasSeededInitialCatalog = "filmliste.hasSeededInitialCatalog"
    }

    /// Shared @AppStorage keys used by views.
    enum StorageKeys {
        static let libraryViewMode = "filmliste.libraryViewMode"
        static let librarySort = "filmliste.librarySort"
        static let recentSearches = "filmliste.recentSearches"
    }

    private init() {
        let defaults = UserDefaults.standard
        self.tmdbAPIKey = defaults.string(forKey: Keys.tmdbAPIKey) ?? ""
        self.omdbAPIKey = defaults.string(forKey: Keys.omdbAPIKey) ?? ""
        self.watchRegion = defaults.string(forKey: Keys.watchRegion) ?? "CH"

        // TMDB has almost no de-CH translations (empty overviews) – use de-DE instead.
        let storedLanguage = defaults.string(forKey: Keys.languageCode) ?? "de-DE"
        self.languageCode = storedLanguage == "de-CH" ? "de-DE" : storedLanguage

        if let rawMode = defaults.string(forKey: Keys.magnetMode),
           let parsed = MagnetProviderMode(rawValue: rawMode) {
            self.magnetMode = parsed
        } else {
            self.magnetMode = .torznab
        }
        self.magnetEndpointURL = defaults.string(forKey: Keys.magnetEndpointURL) ?? ""
        self.magnetAPIKey = defaults.string(forKey: Keys.magnetAPIKey) ?? ""
        let storedMax = defaults.integer(forKey: Keys.magnetMaxResults)
        self.magnetMaxResults = storedMax > 0 ? storedMax : 10
        self.hasSeededInitialCatalog = defaults.bool(forKey: Keys.hasSeededInitialCatalog)
    }

    var magnetConfiguration: MagnetIndexerConfiguration {
        MagnetIndexerConfiguration(
            mode: magnetMode,
            endpointURL: magnetEndpointURL.trimmingCharacters(in: .whitespacesAndNewlines),
            apiKey: magnetAPIKey.trimmingCharacters(in: .whitespacesAndNewlines),
            maxResults: magnetMaxResults
        )
    }

    var cleanTMDBKey: String {
        tmdbAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var cleanOMDbKey: String {
        omdbAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasTMDBKey: Bool { !cleanTMDBKey.isEmpty }

    var regionName: String {
        WatchRegion.all.first(where: { $0.code == watchRegion })?.name ?? watchRegion
    }
}
