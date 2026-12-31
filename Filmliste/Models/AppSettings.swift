import CryptoKit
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
        let cleanKey = torznabAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyDigest: String
        if cleanKey.isEmpty {
            keyDigest = "nokey"
        } else {
            let digest = SHA256.hash(data: Data(cleanKey.utf8))
            keyDigest = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        }
        return "\(isStremioActive)|\(cleanStremio)|\(isTorznabActive)|\(cleanTorznab)|\(keyDigest)|\(maxResults)"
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
        didSet {
            UserDefaults.standard.set(stremioEnabled, forKey: Keys.stremioEnabled)
            TorrentCacheService.shared.invalidateAll()
        }
    }

    var stremioAddonURL: String {
        didSet {
            UserDefaults.standard.set(stremioAddonURL, forKey: Keys.stremioAddonURL)
            if stremioAddonURL != oldValue {
                let inferred = Self.inferAddonDisplayName(from: stremioAddonURL)
                if stremioAddonName != inferred {
                    stremioAddonName = inferred
                }
            }
            TorrentCacheService.shared.invalidateAll()
        }
    }

    var stremioAddonName: String {
        didSet {
            UserDefaults.standard.set(stremioAddonName, forKey: Keys.stremioAddonName)
        }
    }

    var torznabEnabled: Bool {
        didSet {
            UserDefaults.standard.set(torznabEnabled, forKey: Keys.torznabEnabled)
            let mirroredMode: MagnetProviderMode = torznabEnabled ? .torznab : .disabled
            if magnetMode != mirroredMode {
                magnetMode = mirroredMode
            }
            TorrentCacheService.shared.invalidateAll()
        }
    }

    var torznabEndpointURL: String {
        didSet {
            UserDefaults.standard.set(torznabEndpointURL, forKey: Keys.torznabEndpointURL)
            UserDefaults.standard.set(torznabEndpointURL, forKey: Keys.magnetEndpointURL)
            if magnetEndpointURL != torznabEndpointURL {
                magnetEndpointURL = torznabEndpointURL
            }
            TorrentCacheService.shared.invalidateAll()
        }
    }

    var torznabAPIKey: String {
        didSet {
            UserDefaults.standard.set(torznabAPIKey, forKey: Keys.torznabAPIKey)
            UserDefaults.standard.set(torznabAPIKey, forKey: Keys.magnetAPIKey)
            if magnetAPIKey != torznabAPIKey {
                magnetAPIKey = torznabAPIKey
            }
            TorrentCacheService.shared.invalidateAll()
        }
    }

    var torrentMaxResults: Int {
        didSet {
            // Swift does NOT re-enter didSet on self-assignment, so always persist clamped directly here!
            let clamped = min(50, max(5, torrentMaxResults))
            if torrentMaxResults != clamped {
                torrentMaxResults = clamped
            }
            UserDefaults.standard.set(clamped, forKey: Keys.torrentMaxResults)
            UserDefaults.standard.set(clamped, forKey: Keys.magnetMaxResults)
            if magnetMaxResults != clamped {
                magnetMaxResults = clamped
            }
            TorrentCacheService.shared.invalidateAll()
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
            let clamped = min(50, max(5, magnetMaxResults))
            if magnetMaxResults != clamped {
                magnetMaxResults = clamped
            }
            UserDefaults.standard.set(clamped, forKey: Keys.magnetMaxResults)
            if torrentMaxResults != clamped {
                torrentMaxResults = clamped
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

        // Stremio addon defaults to enabled with Torrentio base URL
        if defaults.object(forKey: Keys.stremioEnabled) != nil {
            self.stremioEnabled = defaults.bool(forKey: Keys.stremioEnabled)
        } else {
            self.stremioEnabled = true
        }

        let storedStremioURL = defaults.string(forKey: Keys.stremioAddonURL)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let resolvedStremioURL = storedStremioURL.isEmpty ? Self.defaultTorrentioURL : storedStremioURL
        self.stremioAddonURL = resolvedStremioURL

        let storedStremioName = defaults.string(forKey: Keys.stremioAddonName)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.stremioAddonName = storedStremioName.isEmpty
            ? Self.inferAddonDisplayName(from: resolvedStremioURL)
            : storedStremioName

        // Migrate legacy Torznab settings seamlessly
        let resolvedTorznabEnabled: Bool
        if defaults.object(forKey: Keys.torznabEnabled) != nil {
            resolvedTorznabEnabled = defaults.bool(forKey: Keys.torznabEnabled)
        } else {
            resolvedTorznabEnabled = (legacyMode == .torznab && !legacyURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        self.torznabEnabled = resolvedTorznabEnabled

        let resolvedTorznabURL = defaults.string(forKey: Keys.torznabEndpointURL) ?? legacyURL
        let resolvedTorznabKey = defaults.string(forKey: Keys.torznabAPIKey) ?? legacyAPIKey
        self.torznabEndpointURL = resolvedTorznabURL
        self.torznabAPIKey = resolvedTorznabKey

        // Keep legacy mirrors strictly synchronized with resolved Torznab settings
        self.magnetMode = resolvedTorznabEnabled ? .torznab : .disabled
        self.magnetEndpointURL = resolvedTorznabURL
        self.magnetAPIKey = resolvedTorznabKey

        let storedMax = defaults.integer(forKey: Keys.torrentMaxResults)
        let resolvedMax: Int
        if storedMax >= 5 {
            resolvedMax = min(50, max(5, storedMax))
        } else if legacyMax >= 5 {
            resolvedMax = min(50, max(5, legacyMax))
        } else {
            resolvedMax = 30
        }
        self.torrentMaxResults = resolvedMax
        self.magnetMaxResults = resolvedMax
        self.hasSeededInitialCatalog = defaults.bool(forKey: Keys.hasSeededInitialCatalog)
    }

    static func inferAddonDisplayName(from rawURL: String) -> String {
        let normalized = StremioAddonService.normalizeAddonBaseURL(rawURL)
        guard let host = URLComponents(string: normalized)?.host?.lowercased(), !host.isEmpty else {
            return "Torrentio"
        }
        if host.contains("torrentio") { return "Torrentio" }
        if host.contains("comet") { return "Comet" }
        if host.contains("mediafusion") { return "MediaFusion" }
        if host.contains("knightcrawler") { return "KnightCrawler" }
        if host.contains("annatar") { return "Annatar" }
        if host.contains("jackettio") { return "Jackettio" }

        let parts = host.split(separator: ".").map(String.init)
        if let meaningful = parts.first(where: { $0 != "www" && $0 != "stremio" && $0 != "addon" && $0.count >= 2 }) {
            return meaningful.prefix(1).uppercased() + meaningful.dropFirst()
        }
        return "Stremio"
    }

    var dualTorrentConfiguration: DualTorrentConfiguration {
        let trimmedURL = stremioAddonURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = stremioAddonName.trimmingCharacters(in: .whitespacesAndNewlines)
        return DualTorrentConfiguration(
            stremioEnabled: stremioEnabled,
            stremioAddonURL: trimmedURL,
            stremioAddonName: trimmedName.isEmpty ? Self.inferAddonDisplayName(from: trimmedURL) : trimmedName,
            torznabEnabled: torznabEnabled,
            torznabEndpointURL: torznabEndpointURL.trimmingCharacters(in: .whitespacesAndNewlines),
            torznabAPIKey: torznabAPIKey.trimmingCharacters(in: .whitespacesAndNewlines),
            maxResults: torrentMaxResults
        )
    }

    var magnetConfiguration: MagnetIndexerConfiguration {
        MagnetIndexerConfiguration(
            mode: torznabEnabled ? .torznab : .disabled,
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
