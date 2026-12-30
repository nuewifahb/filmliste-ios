import Foundation
import Observation

enum MagnetProviderMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case customJSON = "Custom JSON API"
    case torznab = "Torznab (Prowlarr / Jackett)"
    case disabled = "Deaktiviert (Nur Manuell)"

    var id: String { rawValue }

    @MainActor
    var localizedTitle: String {
        let isEN = AppSettings.shared.appLanguage == .en
        switch self {
        case .customJSON: return "Custom JSON API"
        case .torznab: return "Torznab (Prowlarr / Jackett)"
        case .disabled: return isEN ? "Disabled (Manual Only)" : "Deaktiviert (Manuell)"
        }
    }

    @MainActor
    var shortLabel: String {
        let isEN = AppSettings.shared.appLanguage == .en
        switch self {
        case .customJSON: return "JSON-API"
        case .torznab: return "Torznab"
        case .disabled: return isEN ? "Off" : "Aus"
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

struct DualTorrentConfiguration: Hashable, Sendable {
    var stremioEnabled: Bool
    var stremioAddonURL: String
    var stremioAddonName: String
    var torznabEnabled: Bool
    var torznabEndpointURL: String
    var torznabAPIKey: String
    var maxResults: Int

    var isStremioActive: Bool {
        stremioEnabled && !stremioAddonURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isTorznabActive: Bool {
        torznabEnabled && !torznabEndpointURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasAnyEnabled: Bool {
        isStremioActive || isTorznabActive
    }

    var cacheFingerprint: String {
        let cleanStremio = stremioAddonURL.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanTorznab = torznabEndpointURL.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(isStremioActive)|\(cleanStremio)|\(isTorznabActive)|\(cleanTorznab)|\(maxResults)"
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
    static let defaultTorrentioURL = "https://torrentio.strem.fun"

    var appLanguage: AppLanguage {
        didSet {
            UserDefaults.standard.set(appLanguage.rawValue, forKey: Keys.appLanguage)
            if syncMetadataWithAppLanguage {
                let target = appLanguage.defaultTMDBLanguageCode
                if languageCode != target {
                    languageCode = target
                }
            }
        }
    }

    var syncMetadataWithAppLanguage: Bool {
        didSet {
            UserDefaults.standard.set(syncMetadataWithAppLanguage, forKey: Keys.syncMetadataLanguage)
            if syncMetadataWithAppLanguage {
                let target = appLanguage.defaultTMDBLanguageCode
                if languageCode != target {
                    languageCode = target
                }
            }
        }
    }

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

    // MARK: Dual Torrent Engine (Stremio Addon + Torznab)
    var stremioEnabled: Bool {
        didSet { UserDefaults.standard.set(stremioEnabled, forKey: Keys.stremioEnabled) }
    }

    var stremioAddonURL: String {
        didSet { UserDefaults.standard.set(stremioAddonURL, forKey: Keys.stremioAddonURL) }
    }

    var stremioAddonName: String {
        didSet { UserDefaults.standard.set(stremioAddonName, forKey: Keys.stremioAddonName) }
    }

    var torznabEnabled: Bool {
        didSet { UserDefaults.standard.set(torznabEnabled, forKey: Keys.torznabEnabled) }
    }

    var torznabEndpointURL: String {
        didSet {
            UserDefaults.standard.set(torznabEndpointURL, forKey: Keys.torznabEndpointURL)
            UserDefaults.standard.set(torznabEndpointURL, forKey: Keys.magnetEndpointURL)
        }
    }

    var torznabAPIKey: String {
        didSet {
            UserDefaults.standard.set(torznabAPIKey, forKey: Keys.torznabAPIKey)
            UserDefaults.standard.set(torznabAPIKey, forKey: Keys.magnetAPIKey)
        }
    }

    var torrentMaxResults: Int {
        didSet {
            let clamped = min(50, max(5, torrentMaxResults))
            if clamped != torrentMaxResults {
                torrentMaxResults = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Keys.torrentMaxResults)
            UserDefaults.standard.set(clamped, forKey: Keys.magnetMaxResults)
        }
    }

    // Legacy compatibility mirrors
    var magnetMode: MagnetProviderMode {
        didSet { UserDefaults.standard.set(magnetMode.rawValue, forKey: Keys.magnetMode) }
    }

    var magnetEndpointURL: String {
        didSet {
            UserDefaults.standard.set(magnetEndpointURL, forKey: Keys.magnetEndpointURL)
            if torznabEndpointURL != magnetEndpointURL {
                torznabEndpointURL = magnetEndpointURL
            }
        }
    }

    var magnetAPIKey: String {
        didSet {
            UserDefaults.standard.set(magnetAPIKey, forKey: Keys.magnetAPIKey)
            if torznabAPIKey != magnetAPIKey {
                torznabAPIKey = magnetAPIKey
            }
        }
    }

    var magnetMaxResults: Int {
        didSet {
            UserDefaults.standard.set(magnetMaxResults, forKey: Keys.magnetMaxResults)
            if torrentMaxResults != magnetMaxResults {
                torrentMaxResults = magnetMaxResults
            }
        }
    }

    var hasSeededInitialCatalog: Bool {
        didSet { UserDefaults.standard.set(hasSeededInitialCatalog, forKey: Keys.hasSeededInitialCatalog) }
    }

    private enum Keys {
        static let appLanguage = "filmliste.appLanguage"
        static let syncMetadataLanguage = "filmliste.syncMetadataLanguage"
        static let tmdbAPIKey = "filmliste.tmdbAPIKey"
        static let omdbAPIKey = "filmliste.omdbAPIKey"
        static let watchRegion = "filmliste.watchRegion"
        static let languageCode = "filmliste.languageCode"
        static let magnetMode = "filmliste.magnetMode"
        static let magnetEndpointURL = "filmliste.magnetEndpointURL"
        static let magnetAPIKey = "filmliste.magnetAPIKey"
        static let magnetMaxResults = "filmliste.magnetMaxResults"
        static let hasSeededInitialCatalog = "filmliste.hasSeededInitialCatalog"

        static let stremioEnabled = "ftw.stremioEnabled"
        static let stremioAddonURL = "ftw.stremioAddonURL"
        static let stremioAddonName = "ftw.stremioAddonName"
        static let torznabEnabled = "ftw.torznabEnabled"
        static let torznabEndpointURL = "ftw.torznabEndpointURL"
        static let torznabAPIKey = "ftw.torznabAPIKey"
        static let torrentMaxResults = "ftw.torrentMaxResults"
    }

    /// Shared @AppStorage keys used by views (preserving existing keys so updates keep preferences).
    enum StorageKeys {
        static let libraryViewMode = "filmliste.libraryViewMode"
        static let librarySort = "filmliste.librarySort"
        static let librarySelectedStatusFilter = "librarySelectedStatusFilter"
        static let libraryMediaTypeFilter = "libraryMediaTypeFilter"
        static let watchedSort = "filmliste.watchedSort"
        static let recentSearches = "filmliste.recentSearches"
        static let appLanguage = "filmliste.appLanguage"
    }

    private init() {
        let defaults = UserDefaults.standard

        let storedAppLang = defaults.string(forKey: Keys.appLanguage)
        let resolvedAppLang = storedAppLang.flatMap { AppLanguage(rawValue: $0) } ?? .de
        self.appLanguage = resolvedAppLang

        if defaults.object(forKey: Keys.syncMetadataLanguage) != nil {
            self.syncMetadataWithAppLanguage = defaults.bool(forKey: Keys.syncMetadataLanguage)
        } else {
            self.syncMetadataWithAppLanguage = true
        }

        self.tmdbAPIKey = defaults.string(forKey: Keys.tmdbAPIKey) ?? ""
        self.omdbAPIKey = defaults.string(forKey: Keys.omdbAPIKey) ?? ""
        self.watchRegion = defaults.string(forKey: Keys.watchRegion) ?? "CH"

        let storedLanguage = defaults.string(forKey: Keys.languageCode) ?? resolvedAppLang.defaultTMDBLanguageCode
        self.languageCode = storedLanguage == "de-CH" ? "de-DE" : storedLanguage

        let legacyMode: MagnetProviderMode
        if let rawMode = defaults.string(forKey: Keys.magnetMode),
           let parsed = MagnetProviderMode(rawValue: rawMode) {
            legacyMode = parsed
        } else {
            legacyMode = .torznab
        }
        let legacyURL = defaults.string(forKey: Keys.magnetEndpointURL) ?? ""
        let legacyAPIKey = defaults.string(forKey: Keys.magnetAPIKey) ?? ""
        let legacyMax = defaults.integer(forKey: Keys.magnetMaxResults)

        self.magnetMode = legacyMode
        self.magnetEndpointURL = legacyURL
        self.magnetAPIKey = legacyAPIKey

        // Stremio addon defaults to enabled with Torrentio base URL
        if defaults.object(forKey: Keys.stremioEnabled) != nil {
            self.stremioEnabled = defaults.bool(forKey: Keys.stremioEnabled)
        } else {
            self.stremioEnabled = true
        }

        let storedStremioURL = defaults.string(forKey: Keys.stremioAddonURL)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.stremioAddonURL = storedStremioURL.isEmpty ? Self.defaultTorrentioURL : storedStremioURL

        let storedStremioName = defaults.string(forKey: Keys.stremioAddonName)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.stremioAddonName = storedStremioName.isEmpty ? "Torrentio" : storedStremioName

        // Migrate legacy Torznab settings seamlessly
        if defaults.object(forKey: Keys.torznabEnabled) != nil {
            self.torznabEnabled = defaults.bool(forKey: Keys.torznabEnabled)
        } else {
            self.torznabEnabled = (legacyMode == .torznab && !legacyURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }

        self.torznabEndpointURL = defaults.string(forKey: Keys.torznabEndpointURL) ?? legacyURL
        self.torznabAPIKey = defaults.string(forKey: Keys.torznabAPIKey) ?? legacyAPIKey

        let storedMax = defaults.integer(forKey: Keys.torrentMaxResults)
        let resolvedMax: Int
        if storedMax > 0 {
            resolvedMax = min(50, max(5, storedMax))
        } else if legacyMax > 10 {
            resolvedMax = min(50, max(25, legacyMax))
        } else {
            resolvedMax = 30
        }
        self.torrentMaxResults = resolvedMax
        self.magnetMaxResults = resolvedMax
        self.hasSeededInitialCatalog = defaults.bool(forKey: Keys.hasSeededInitialCatalog)
    }

    var dualTorrentConfiguration: DualTorrentConfiguration {
        DualTorrentConfiguration(
            stremioEnabled: stremioEnabled,
            stremioAddonURL: stremioAddonURL.trimmingCharacters(in: .whitespacesAndNewlines),
            stremioAddonName: stremioAddonName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Torrentio" : stremioAddonName.trimmingCharacters(in: .whitespacesAndNewlines),
            torznabEnabled: torznabEnabled,
            torznabEndpointURL: torznabEndpointURL.trimmingCharacters(in: .whitespacesAndNewlines),
            torznabAPIKey: torznabAPIKey.trimmingCharacters(in: .whitespacesAndNewlines),
            maxResults: torrentMaxResults
        )
    }

    var magnetConfiguration: MagnetIndexerConfiguration {
        MagnetIndexerConfiguration(
            mode: torznabEnabled ? .torznab : (magnetMode == .customJSON ? .customJSON : .disabled),
            endpointURL: torznabEndpointURL.trimmingCharacters(in: .whitespacesAndNewlines),
            apiKey: torznabAPIKey.trimmingCharacters(in: .whitespacesAndNewlines),
            maxResults: torrentMaxResults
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
        let base = WatchRegion.all.first(where: { $0.code == watchRegion })?.name ?? watchRegion
        return L10n.regionName(code: watchRegion, fallback: base)
    }
}
