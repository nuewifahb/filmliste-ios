import Foundation

// MARK: - App Display Language (Strictly Deutsch / English)
enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case de = "de"
    case en = "en"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .de: return "Deutsch"
        case .en: return "English"
        }
    }

    var locale: Locale {
        switch self {
        case .de: return Locale(identifier: "de_CH")
        case .en: return Locale(identifier: "en_US")
        }
    }

    var defaultTMDBLanguageCode: String {
        switch self {
        case .de: return "de-DE"
        case .en: return "en-US"
        }
    }
}

// MARK: - Reactive DE / EN Localization Table
/// Reads `AppSettings.shared.appLanguage` (`@Observable`), so every SwiftUI View updates immediately when toggled.
@MainActor
enum L10n {
    private static var isEN: Bool {
        AppSettings.shared.appLanguage == .en
    }

    private static func t(_ de: String, _ en: String) -> String {
        isEN ? en : de
    }

    // MARK: Tabs
    static var tabLibrary: String { t("Bibliothek", "Library") }
    static var tabWatched: String { t("Gesehen", "Watched") }
    static var tabProfile: String { t("Profil", "Profile") }
    static var tabSearch: String { t("Suche", "Search") }

    // MARK: Common Actions & Labels
    static var all: String { t("Alle", "All") }
    static var cancel: String { t("Abbrechen", "Cancel") }
    static var done: String { t("Fertig", "Done") }
    static var close: String { t("Schliessen", "Close") }
    static var save: String { t("Speichern", "Save") }
    static var delete: String { t("Löschen", "Delete") }
    static var reset: String { t("Zurücksetzen", "Reset") }
    static var share: String { t("Teilen", "Share") }
    static var copy: String { t("Kopieren", "Copy") }
    static var copied: String { t("Kopiert ✓", "Copied ✓") }
    static var open: String { t("Öffnen", "Open") }
    static var manual: String { t("Manuell", "Manual") }
    static var paste: String { t("Einfügen", "Paste") }
    static var clear: String { t("Löschen", "Clear") }
    static var showMore: String { t("Mehr", "More") }
    static var showLess: String { t("Weniger", "Less") }
    static var watchlist: String { "Watchlist" }
    static var watched: String { t("Gesehen", "Watched") }
    static var watchedLower: String { t("gesehen", "watched") }
    static var favorite: String { t("Favorit", "Favorite") }
    static var favorites: String { t("Favoriten", "Favorites") }
    static var movie: String { t("Film", "Movie") }
    static var moviesWord: String { t("Filme", "Movies") }
    static var seriesSingular: String { t("Serie", "Series") }
    static var seriesPlural: String { t("Serien", "Series") }
    static var noMatches: String { t("Keine Treffer", "No Matches") }
    static var sort: String { t("Sortieren", "Sort") }
    static var sorting: String { t("Sortierung", "Sort By") }
    static var filter: String { "Filter" }
    static var filters: String { t("Filter", "Filters") }
    static var resetFilters: String { t("Filter zurücksetzen", "Reset Filters") }
    static var resetAllFilters: String { t("Alle zurücksetzen", "Reset All") }
    static var settings: String { t("Einstellungen", "Settings") }
    static var noDate: String { t("Ohne Datum", "No Date") }
    static var auto: String { "Auto" }

    // MARK: Grammar-Accurate Singular / Plural Formatters
    static func movies(_ count: Int) -> String {
        if isEN {
            return count == 1 ? "1 Movie" : "\(count) Movies"
        }
        return count == 1 ? "1 Film" : "\(count) Filme"
    }

    static func series(_ count: Int) -> String {
        if isEN {
            return count == 1 ? "1 Series" : "\(count) Series"
        }
        return count == 1 ? "1 Serie" : "\(count) Serien"
    }

    static func entries(_ count: Int) -> String {
        if isEN {
            return count == 1 ? "1 Entry" : "\(count) Entries"
        }
        return count == 1 ? "1 Eintrag" : "\(count) Einträge"
    }

    static func titles(_ count: Int) -> String {
        if isEN {
            return count == 1 ? "1 Title" : "\(count) Titles"
        }
        return "\(count) Titel"
    }

    static func watchedTitles(_ count: Int) -> String {
        if isEN {
            return count == 1 ? "1 watched title" : "\(count) watched titles"
        }
        return count == 1 ? "1 gesehener Titel" : "\(count) gesehene Titel"
    }

    static func fromRatings(_ count: Int) -> String {
        if isEN {
            return count == 1 ? "1 rating" : "\(count) ratings"
        }
        return count == 1 ? "1 Bewertung" : "\(count) Bewertungen"
    }

    static func seasons(_ count: Int) -> String {
        if isEN {
            return count == 1 ? "1 Season" : "\(count) Seasons"
        }
        return count == 1 ? "1 Staffel" : "\(count) Staffeln"
    }

    static func episodes(_ count: Int) -> String {
        if isEN {
            return count == 1 ? "1 Episode" : "\(count) Episodes"
        }
        return count == 1 ? "1 Episode" : "\(count) Episoden"
    }

    static func seeders(_ count: Int) -> String {
        if isEN {
            return count == 1 ? "1 Seeder" : "\(count) Seeders"
        }
        return "\(count) Seeder"
    }

    static func selectedCount(_ count: Int) -> String {
        isEN ? "\(count) selected" : "\(count) ausgewählt"
    }

    static func showResultsCount(_ count: Int) -> String {
        isEN ? "Show (\(count))" : "Anzeigen (\(count))"
    }

    // MARK: Durations
    static func runtime(minutes: Int) -> String {
        guard minutes > 0 else { return "" }
        let hours = minutes / 60
        let mins = minutes % 60
        if isEN {
            if hours > 0 && mins > 0 { return "\(hours)h \(mins)m" }
            if hours > 0 { return "\(hours)h" }
            return "\(mins)m"
        } else {
            if hours > 0 && mins > 0 { return "\(hours) Std. \(mins) Min." }
            if hours > 0 { return "\(hours) Std." }
            return "\(mins) Min."
        }
    }

    static func episodeRuntime(minutes: Int) -> String {
        guard minutes > 0 else { return "" }
        return isEN ? "Avg \(minutes)m" : "Ø \(minutes) Min."
    }

    static func watchDuration(minutes: Int) -> String {
        guard minutes > 0 else { return isEN ? "0h" : "0 Std." }
        let totalHours = minutes / 60
        let remMinutes = minutes % 60
        let days = totalHours / 24
        let remHours = totalHours % 24
        if isEN {
            if days > 0 {
                return remHours > 0 ? "\(days)d \(remHours)h" : "\(days)d"
            }
            if totalHours > 0 {
                return remMinutes > 0 ? "\(totalHours)h \(remMinutes)m" : "\(totalHours)h"
            }
            return "\(remMinutes)m"
        } else {
            if days > 0 {
                return remHours > 0 ? "\(days) Tg. \(remHours) Std." : "\(days) Tg."
            }
            if totalHours > 0 {
                return remMinutes > 0 ? "\(totalHours) Std. \(remMinutes) Min." : "\(totalHours) Std."
            }
            return "\(remMinutes) Min."
        }
    }

    // MARK: Library
    static var librarySearchPrompt: String { t("Bibliothek durchsuchen", "Search Library") }
    static var switchToList: String { t("Listenansicht", "List View") }
    static var switchToGrid: String { t("Rasteransicht", "Grid View") }
    static var viewGrid: String { t("Raster", "Grid") }
    static var viewList: String { t("Liste", "List") }
    static var emptyLibraryTitle: String { t("Bibliothek ist leer", "Library is Empty") }
    static var emptyLibraryMessage: String {
        t("Tippe rechts unten auf Suche, um Filme und Serien hinzuzufügen.",
          "Tap Search in the bottom right to add movies and series.")
    }
    static var emptyFilterMessage: String {
        t("Passe deine Suche oder Filter an.", "Adjust your search or filters.")
    }
    static var deleteEntryTitle: String { t("Eintrag löschen?", "Delete Entry?") }
    static func deleteEntryAction(_ title: String) -> String {
        isEN ? "Delete \"\(title)\"" : "«\(title)» löschen"
    }
    static var deleteEntryMessage: String {
        t("Dieser Eintrag wird dauerhaft entfernt.", "This entry will be permanently removed.")
    }
    static var markWatched: String { t("Als gesehen", "Mark Watched") }
    static var moveToWatchlist: String { t("Auf Watchlist", "Move to Watchlist") }
    static var addToFavorites: String { t("Zu Favoriten", "Add Favorite") }
    static var removeFromFavorites: String { t("Favorit entfernen", "Remove Favorite") }
    static var refreshMetadata: String { t("Aktualisieren", "Refresh Metadata") }
    static var mediaType: String { t("Medientyp", "Media Type") }
    static var genres: String { "Genres" }

    // MARK: Search
    static var searchPrompt: String { t("Filme & Serien", "Movies & Series") }
    static var searchResults: String { t("Ergebnisse", "Results") }
    static var weeklyTrending: String { t("Trends der Woche", "Trending This Week") }
    static var recentSearches: String { t("Letzte Suchen", "Recent Searches") }
    static var offlineCatalogTitle: String { t("Offline-Katalog aktiv", "Offline Catalog Active") }
    static var offlineCatalogSubtitle: String {
        t("TMDB-Key in Einstellungen hinterlegen", "Add TMDB key in Settings for live search")
    }
    static var searchFailed: String { t("Suche fehlgeschlagen", "Search Failed") }
    static var searchFailedSubtitle: String {
        t("Internetverbindung oder TMDB-Key prüfen.", "Check connection or TMDB API key.")
    }
    static var searchEmptySubtitle: String {
        t("Schreibweise prüfen oder Filter wechseln.", "Check spelling or switch media filter.")
    }
    static var noTrendingTitle: String { t("Keine Trends verfügbar", "No Trending Items") }
    static var noTrendingSubtitle: String {
        t("Suche nach einem Film oder einer Serie.", "Search for a movie or TV series.")
    }
    static var inLibraryA11y: String { t("In Bibliothek", "In Library") }
    static var addToLibraryA11y: String { t("Hinzufügen", "Add to Library") }

    // MARK: Detail View
    static var synopsis: String { t("Handlung", "Overview") }
    static var createdBy: String { t("Idee", "Created by") }
    static var director: String { t("Regie", "Director") }
    static var crewFallback: String { t("Produktion", "Crew") }
    static var cast: String { t("Besetzung", "Cast") }
    static var myRating: String { t("Meine Bewertung", "My Rating") }
    static var notRated: String { t("Nicht bewertet", "Not rated") }
    static var ratingSliderA11y: String { t("10-Sterne-Bewertung", "10-star rating") }
    static var personalNote: String { t("Notiz", "Note") }
    static var notePlaceholder: String { t("Notiz hinzufügen…", "Add a note…") }
    static var addToWatchlist: String { t("Watchlist", "Watchlist") }
    static var watchedOn: String { t("Gesehen am", "Watched on") }
    static var setDate: String { t("Datum setzen", "Set Date") }
    static var seasonProgress: String { t("Staffeln", "Seasons") }
    static var allWatched: String { t("Alle gesehen", "All Watched") }
    static func seasonsCompleted(_ done: Int, of total: Int) -> String {
        isEN ? "\(done) of \(total) seasons watched" : "\(done) von \(total) Staffeln gesehen"
    }
    static func seasonLabel(_ number: Int) -> String {
        isEN ? "Season \(number)" : "Staffel \(number)"
    }
    static func streamingTitle(region: String) -> String {
        "Streaming (\(region))"
    }
    static func noStreaming(region: String) -> String {
        isEN ? "No subscription stream listed in \(region)." : "Kein Streaming-Abo in \(region) gelistet."
    }
    static var bucketStream: String { t("Stream / Abo", "Subscription") }
    static var bucketRent: String { t("Leihen", "Rent") }
    static var bucketBuy: String { t("Kaufen", "Buy") }
    static var bucketCinema: String { t("Kino", "Cinema") }
    static var openTrailer: String { t("Trailer öffnen", "Watch Trailer") }
    static var openOnIMDb: String { t("Auf IMDb öffnen", "Open on IMDb") }
    static var refreshAllDetails: String { t("Metadaten & Streams laden", "Refresh Metadata & Streams") }
    static var deleteFromLibrary: String { t("Aus Bibliothek löschen", "Remove from Library") }
    static var noDescription: String {
        t("Keine Beschreibung auf TMDB hinterlegt.", "No overview available on TMDB.")
    }

    // MARK: Branding
    static var appBrandTitle: String { "FILMS TO WATCH" }
    static var appShortName: String { "FTW" }
    static var appAboutSubtitle: String {
        t("Deine Film- & Serien-Bibliothek", "Your Movie & Series Library")
    }

    // MARK: Magnet & Torrent Links
    static var torrentsHeader: String { "Torrents" }
    static var episodePickerLabel: String { "Episode" }
    static var prevEpisodeA11y: String { t("Vorherige Episode", "Previous Episode") }
    static var nextEpisodeA11y: String { t("Nächste Episode", "Next Episode") }
    static var torrentFileButton: String { ".torrent" }
    static var openInITorrentButton: String { "iTorrent" }
    static var downloadTorrentFile: String { t(".torrent teilen", "Share .torrent") }
    static var openInITorrentMenu: String { t("In iTorrent öffnen", "Open in iTorrent") }
    static var torrentUnavailableTitle: String { t("Nur Magnet-Link verfügbar", "Magnet Link Only") }
    static var torrentUnavailableMessage: String {
        t("Für diesen Release ist keine .torrent-Datei im Cache hinterlegt. Nutze «Kopieren» oder «iTorrent» mit dem Magnet-Link.",
          "No cached .torrent file was found for this release. Use Copy or iTorrent with the Magnet link.")
    }
    static var iTorrentNotInstalledTitle: String { t("iTorrent nicht installiert", "iTorrent Not Installed") }
    static var iTorrentNotInstalledMessage: String {
        t("Keine App für magnet:-Links gefunden. Der Magnet-Link wurde in die Zwischenablage kopiert.",
          "No app is installed to open magnet: links. The Magnet link has been copied to your clipboard.")
    }
    static var hideZeroSeeders: String { t("Ohne 0 Seeder", "Hide 0 Seeders") }
    static var packComplete: String { t("Komplett", "Complete") }
    static var magnetSortDefault: String { t("Standard", "Default") }
    static var magnetSortBest: String { t("Beste Qualität", "Best Quality") }
    static var magnetSortSeeders: String { t("Meiste Seeder", "Most Seeders") }
    static var magnetSortSize: String { t("Grösse", "Size") }
    static var noMagnetsTitle: String { t("Keine Torrents gefunden", "No Torrents Found") }
    static var noMagnetsSubtitle: String {
        t("Quelle in Einstellungen prüfen oder «+ Manuell» nutzen.",
          "Check sources in Settings or add via \"+ Manual\".")
    }
    static var noMagnetsFilteredTitle: String { t("Keine passenden Treffer", "No Matching Releases") }
    static var noMagnetsFilteredSubtitle: String {
        t("Filter anpassen oder neu laden.", "Adjust filters or reload.")
    }
    static var copyMagnetURI: String { t("Magnet-URI kopieren", "Copy Magnet URI") }
    static var deleteMagnetLink: String { t("Torrent löschen", "Delete Torrent") }
    static var addMagnetTitle: String { t("Magnet hinzufügen", "Add Magnet") }
    static var magnetInputHeader: String { t("Magnet-URI / Info-Hash", "Magnet URI / Info Hash") }
    static var releaseNameOptional: String { t("Release-Name (optional)", "Release Name (optional)") }
    static var fileSizeOptional: String { t("Grösse (optional)", "Size (optional)") }
    static var manualMagnetFallbackTitle: String { t("Manueller Magnet-Link", "Manual Magnet Link") }
    static var invalidMagnetError: String {
        t("Bitte gültige magnet:?xt=urn:btih:… URI oder Info-Hash eingeben.",
          "Enter a valid magnet:?xt=urn:btih:… URI or info hash.")
    }

    // MARK: Watched Tab
    static var watchedSearchPrompt: String { t("Verlauf durchsuchen", "Search Watched") }
    static var watchedEmptyTitle: String { t("Noch nichts gesehen", "Nothing Watched Yet") }
    static var watchedEmptySubtitle: String {
        t("Markiere Titel als gesehen, um dein Tagebuch zu füllen.",
          "Mark titles as watched to build your diary.")
    }

    // MARK: Profile Tab
    static var watchTime: String { t("Schauzeit", "Watch Time") }
    static func percentComplete(_ percent: Int) -> String {
        isEN ? "\(percent)% complete" : "\(percent) % fertig"
    }
    static var stillOpen: String { t("Noch offen", "Up next") }
    static var averageRating: String { t("Durchschnitt", "Average Rating") }
    static var noRatingsYet: String { t("Noch keine Bewertungen", "No ratings yet") }
    static var favoriteGenres: String { t("Lieblings-Genres", "Favorite Genres") }
    static var favoriteGenresEmpty: String {
        t("Füge Titel hinzu, um deine Top-Genres zu sehen.", "Add titles to see your top genres.")
    }
    static func streamingCoverage(region: String) -> String {
        isEN ? "Streaming (\(region))" : "Streaming (\(region))"
    }

    // MARK: Settings & Data/Backup
    static var sectionLanguageAndDisplay: String { t("Sprache & Darstellung", "Language & Display") }
    static var languageLabel: String { t("Sprache", "Language") }
    static var syncTMDBLanguage: String { t("TMDB-Sprache koppeln", "Sync TMDB Language") }
    static var metadataLanguage: String { t("Metadaten-Sprache", "Metadata Language") }
    static var streamingRegion: String { t("Streaming-Region", "Streaming Region") }
    static var defaultView: String { t("Standard-Ansicht", "Default View") }
    static var displayFooter: String {
        t("Ändert App-Sprache sofort ohne Neustart. Region steuert Streaming-Anbieter (Standard: CH).",
          "Updates app language immediately. Region controls streaming providers (default: CH).")
    }

    static var sectionDataBackup: String { t("Daten & Backup", "Data & Backup") }
    static var markdownImport: String { t("Markdown importieren", "Import Markdown") }
    static var markdownExport: String { t("Markdown exportieren", "Export Markdown") }
    static var pasteText: String { t("Text einfügen", "Paste Text") }
    static var pickFile: String { t("Datei (.md)", "File (.md)") }
    static var saveFile: String { t("Speichern", "Save") }
    static var copiedClipboard: String { t("Kopiert ✓", "Copied ✓") }
    static var copyChecklist: String { t("Kopieren", "Copy") }
    static var jsonBackup: String { t("JSON-Backup", "JSON Backup") }
    static var saveBackup: String { t("Sichern", "Export") }
    static var restoreBackup: String { t("Wiederherstellen", "Restore") }
    static var markdownFooter: String {
        t("Format: `- [ ] Titel` oder `- [x] Titel 8.5/10 Notiz`. Ohne Datum bleibt das Gesehen-Datum leer.",
          "Format: `- [ ] Title` or `- [x] Title 8.5/10 note`. Imports without dates stay undated.")
    }
    static var importingProgress: String { t("Importiere Titel …", "Importing titles…") }
    static var importChecklistTitle: String { t("Markdown-Import", "Markdown Import") }
    static var detectedEntries: String { t("Erkannte Einträge", "Detected Entries") }
    static var importButton: String { t("Importieren", "Import") }
    static var importTypeHint: String {
        t("Tippe auf Auto / Film / Serie bei mehrdeutigen Titeln.",
          "Tap Auto / Movie / Series for ambiguous titles.")
    }

    static var sectionMetadataAPIs: String { t("Metadaten-APIs", "Metadata APIs") }
    static var tmdbKeyLabel: String { t("TMDB API-Key / v4-Token", "TMDB API Key / v4 Token") }
    static var tmdbKeyPlaceholder: String { t("TMDB-Key eingeben", "Enter TMDB key") }
    static var testTMDB: String { t("TMDB testen", "Test TMDB") }
    static var omdbKeyLabel: String { t("OMDb API-Key (echte IMDb-Werte)", "OMDb API Key (real IMDb scores)") }
    static var omdbKeyPlaceholder: String { t("Optional", "Optional") }
    static var omdbFooter: String {
        t("Nur mit OMDb-Key werden echte IMDb-Badges angezeigt. Sonst nutzt die App ehrliche TMDB-Werte.",
          "Yellow IMDb badges appear only with verified OMDb scores. Otherwise TMDB ratings are shown.")
    }

    static var sectionTorrentSources: String { t("Torrent-Quellen", "Torrent Sources") }
    static var stremioAddonToggle: String { t("Stremio-Addon (Torrentio)", "Stremio Addon (Torrentio)") }
    static var stremioURLFieldLabel: String { t("Addon-URL", "Addon URL") }
    static var stremioDefaultPreset: String { t("Torrentio Standard", "Torrentio Default") }
    static var testStremioAddon: String { t("Addon testen", "Test Addon") }
    static var torznabToggle: String { "Torznab (Prowlarr / Jackett)" }
    static var testTorznabIndexer: String { t("Indexer testen", "Test Indexer") }
    static var torrentSourcesFooter: String {
        t("Stremio-Addons (z. B. Torrentio) und Torznab lassen sich einzeln oder parallel nutzen. Duplikate werden per Info-Hash zusammengeführt.",
          "Use Stremio addons (e.g. Torrentio) and Torznab individually or together. Duplicates are merged by infoHash.")
    }
    static var atsSecureConnectionHint: String {
        t("iOS blockiert unverschlüsseltes HTTP ausserhalb des lokalen LANs (z. B. Tailscale 100.x). Nutze HTTPS (z. B. tailscale serve --https) oder eine lokale LAN-Adresse (192.168.x.x / .local).",
          "iOS blocks plain HTTP outside your local LAN (e.g. Tailscale 100.x). Use HTTPS (e.g. tailscale serve --https) or a local LAN IP (192.168.x.x / .local).")
    }
    static var emptyMarkdownFileMessage: String {
        t("Leere Markdown-Datei.", "Empty Markdown file.")
    }
    static var endpointLabel: String { t("Endpoint-URL", "Endpoint URL") }
    static var apiKeyOptional: String { t("API-Key (optional)", "API Key (optional)") }
    static var maxResults: String { t("Max. Treffer", "Max Results") }
    static var refreshAllLibrary: String { t("Bibliothek aktualisieren", "Refresh All Metadata") }

    static var sectionStorage: String { t("Speicher", "Storage") }
    static var posterCache: String { t("Poster-Cache", "Poster Cache") }
    static var clearCache: String { t("Bild-Cache leeren", "Clear Image Cache") }
    static var resetLibrary: String { t("Bibliothek zurücksetzen", "Reset Library") }
    static var resetLibraryConfirmTitle: String {
        t("Gesamte Bibliothek löschen?", "Delete Entire Library?")
    }
    static var resetLibraryConfirmMessage: String {
        t("Alle Filme, Serien, Bewertungen und Notizen werden gelöscht.",
          "All movies, series, ratings, and notes will be removed.")
    }

    static func importSummary(source: String, added: Int, updated: Int, skipped: Int) -> String {
        if isEN {
            var base = "\(source): \(added) added, \(updated) updated"
            if skipped > 0 { base += " (\(skipped) skipped)" }
            return base
        } else {
            var base = "\(source): \(added) neu, \(updated) aktualisiert"
            if skipped > 0 { base += " (\(skipped) übersprungen)" }
            return base
        }
    }

    // MARK: Canonical Genre Localization (Preserves DB Keys!)
    static func genre(_ canonical: String) -> String {
        guard isEN else { return canonical }
        switch canonical {
        case "Abenteuer": return "Adventure"
        case "Komödie": return "Comedy"
        case "Krimi": return "Crime"
        case "Dokumentation": return "Documentary"
        case "Familie": return "Family"
        case "Historie": return "History"
        case "Krieg": return "War"
        case "Musik": return "Music"
        case "Romantik": return "Romance"
        case "Action & Abenteuer": return "Action & Adventure"
        case "Sci-Fi & Fantasy": return "Sci-Fi & Fantasy"
        case "Krieg & Politik": return "War & Politics"
        default: return canonical
        }
    }

    /// Compact genre name for narrow 3-column search tiles so labels never clip mid-word.
    static func compactGenre(_ canonical: String) -> String {
        switch canonical {
        case "Sci-Fi & Fantasy": return "Sci-Fi/Fantasy"
        case "Action & Abenteuer": return isEN ? "Action/Adv." : "Action"
        case "Dokumentation": return isEN ? "Doc" : "Doku"
        case "Krieg & Politik": return isEN ? "War" : "Krieg"
        default: return genre(canonical)
        }
    }

    // MARK: Series Status Localization
    static func seriesStatus(_ raw: String) -> String {
        switch raw {
        case "Laufend", "Returning Series":
            return isEN ? "Ongoing" : "Laufend"
        case "Beendet", "Ended":
            return isEN ? "Ended" : "Beendet"
        case "Abgesetzt", "Canceled":
            return isEN ? "Canceled" : "Abgesetzt"
        case "In Produktion", "In Production":
            return isEN ? "In Production" : "In Produktion"
        case "Geplant", "Planned":
            return isEN ? "Planned" : "Geplant"
        default:
            return raw
        }
    }

    // MARK: Watch Region Name Localization
    static func regionName(code: String, fallback: String) -> String {
        guard isEN else { return fallback }
        switch code.uppercased() {
        case "CH": return "Switzerland"
        case "DE": return "Germany"
        case "AT": return "Austria"
        case "FR": return "France"
        case "IT": return "Italy"
        case "GB": return "United Kingdom"
        case "US": return "United States"
        default: return fallback
        }
    }

    static func metadataLanguageName(code: String, fallback: String) -> String {
        guard isEN else { return fallback }
        switch code {
        case "de-DE": return "German"
        case "en-US": return "English"
        case "fr-FR": return "French"
        case "it-IT": return "Italian"
        default: return fallback
        }
    }
}
