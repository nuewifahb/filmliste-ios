# FILMS TO WATCH (`FTW`) v2.1 — iOS 18+ / iOS 26 Liquid Glass

Native, ultraschnelle iOS-App (**Home-Screen-Name: `FTW`**) im rahmenlosen **OLED-Dark-Design** (`#000000` / `#121214` / `#1C1C1E`) mit **iOS 26 Liquid Glass**, **Cinema-Yellow-Akzent** (`#F5C518`), Live-Sprachumschaltung (**Deutsch / English**), **Dual-Torrent-Engine (Stremio Addon Protocol / Torrentio + Torznab)** und taktiler **120fps 10-Sterne-Bewertung**.

---

## Highlights in v2.1

1. **Branding: FILMS TO WATCH (`FTW`) — ohne Datenverlust**
   - Home-Screen-Anzeigename: **`FTW`** (`CFBundleDisplayName`), App-Name: **`FILMS TO WATCH`** (`CFBundleName`).
   - Stabile Bundle-ID (`ch.filmliste.app`), gepinnter SwiftData-Pfad (`Application Support/default.store`) sowie automatische Migration des Poster-Caches (`FTWPosterCache`) sichern sämtliche gespeicherten Filme, Bewertungen und Einstellungen beim Update.
   - Export-Dateien heissen **`FTW-Export.md`** und **`FTW-Backup.json`**.

2. **Dual-Torrent-Engine: Natives Stremio-Addon-Protokoll (Torrentio) + Torznab**
   - **Stremio Addons (`StremioAddonService`):** Unterstützt Torrentio, Comet, MediaFusion u. a. nativ (`/stream/movie/{imdbId}.json` und `/stream/series/{imdbId}:{season}:{episode}.json`) inkl. smarter URL-Normalisierung (`stremio://` → `https://`, entfernt `/manifest.json` & `/configure`), automatischer IMDb-ID-Auflösung über TMDB `/external_ids`, `behaviorHints`-Parsing und Tracker-Magnet-Aufbau (`&tr=`).
   - **Torznab (`ConfigurableMagnetService`):** Prowlarr, Jackett und Bitmagnet parallel oder einzeln zuschaltbar.
   - **Parallele Abfrage & Deduplizierung:** Wenn beide aktiv sind, werden sie gleichzeitig abgefragt, nach `infoHash` zusammengeführt (höchste Seeder-Zahl gewinnt, direkte `.torrent`-URLs bleiben erhalten) und per `TorrentCacheService` pro Titel / `S:E` gecacht.
   - **Serien-Episoden-Picker (`S01 • E01`):** Kompakter Staffel-/Episoden-Umschalter mit `<`/`>`-Steppern im Torrent-Bereich der Serien-Detailansicht.

3. **Drei Aktionen pro Torrent-Ergebnis (`MagnetLinkSectionView`, `TorrentFileDownloader`)**
   - **Kopieren / Copy:** Kopiert die vollständige `magnet:`-URI inkl. Haptik und Checkmark.
   - **`.torrent`:** Lädt die `.torrent`-Datei direkt (Torznab) oder via `itorrents.org` → `torcache.net` (validierter Bencode-Header `d...`) und öffnet das native iOS Share Sheet (inkl. Fallback-Hinweis, falls nur ein Magnet-Link vorliegt).
   - **`iTorrent`:** Übergibt die Magnet-URI direkt via `openURL` (`LSApplicationQueriesSchemes`: `magnet`, `itorrent`).

4. **Kritische iOS-26-Fixes & Performance**
   - **Tab Bar bleibt nach Swipe-Back sichtbar:** Entfernt `.toolbar(.hidden, for: .tabBar)` aus `MediaDetailView`, setzt `.toolbar(.visible, for: .tabBar)` auf allen 4 Root-Tabs und platziert `.navigationTransition(.zoom)` direkt auf dem Ziel-Root-View.
   - **120fps 10-Sterne-Bewertung (`StarRatingView`):** Entkoppelter lokaler Drag-State ohne SwiftData-Writes während des Scrubbens, `onGeometryChange` statt `GeometryReader`, Achs-Sperre gegen Scroll-Konflikte und genau ein `onCommit` am Gesten-Ende.
   - **Persistente Bibliotheks-Filter:** Status-Filter (`librarySelectedStatusFilter`), Medientyp-Filter, Ansicht (Raster/Liste) und Sortierung bleiben über App-Neustarts hinweg erhalten.

---

## Projektstruktur

```text
Filmliste/
├── App/          # FilmlisteApp (gepinnter SwiftData Store) & RootTabView (iOS 26 Liquid Glass Tabs)
├── Models/       # Movie, AppLocalization (DE/EN), RatingFormatter, GenreCatalog, LibraryFilter, AppSettings
├── SampleData/   # IndexedMediaDraft, Migration & Demo-Katalog (ohne Platzhalter-Hashes)
├── Services/
│   ├── StremioAddonService.swift       # Natives Stremio-Addon-Protokoll (Torrentio, Comet, MediaFusion)
│   ├── ConfigurableMagnetService.swift # Parallele Dual-Engine (Stremio + Torznab) & Merge-Deduplizierung
│   ├── TorrentFileDownloader.swift     # .torrent-Download (Direct / iTorrents / Torcache) & TorrentCacheService
│   ├── TMDBService.swift               # Multi-Search, Trending, Details, external_ids, CH Watch Providers, OMDb
│   ├── LibraryStatsService.swift       # Einheitliche Statistik- & Histogramm-Berechnung
│   ├── PosterPaletteService.swift      # Poster-adaptive Hintergrundfarben
│   ├── LibraryIndexer.swift            # Hintergrund-Indexierung & IMDb-ID-Garantie
│   ├── ReleaseNameParser.swift         # Video-/Audio-/HDR-/Sprach-/Flaggen-Parser
│   ├── MagnetLinkProvider.swift        # Protokoll, Sortierung (0-Seeder-Penalty) & Episoden-Queries
│   ├── BackupAndMarkdownService.swift  # Markdown-Checklisten & JSON-Vollbackup
│   └── ImageCacheService.swift         # NSCache + SHA-256 Disk-Cache (FTWPosterCache)
├── Theme/        # AppTheme (OLED #000000 / Cinema Yellow #F5C518), LiquidGlassModifiers & Haptics
└── Views/        # Library, Search, Watched, Profile, Detail, Settings & Components (StarRatingView)
```

---

## `.ipa` erstellen

### Option A: GitHub Actions (Xcode 26 / `macos-26`)
`.github/workflows/build-ipa.yml` baut **`FTW.ipa`** automatisch auf `macos-26` und veröffentlicht auf `main` das Release `v2.1.<run_number>`.

### Option B: Lokal auf macOS
```bash
chmod +x scripts/build_ipa.sh
./scripts/build_ipa.sh unsigned
# Ergebnis: build/FTW.ipa (AltStore, SideStore, Feather, Sideloadly)
```
