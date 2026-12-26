# Filmliste v2 (iOS 17+ • SwiftUI & SwiftData)

Native, ultraschnelle iOS-App im rahmenlosen **OLED-Dark-Design** (`#000000` / `#141416`) zur Verwaltung deiner persönlichen **Film- und Serien-Bibliothek** mit Schweizer Streaming-Verfügbarkeit (`CH`), einheitlicher 10er-Bewertungsskala und Magnet-Link-Integration.

---

## Highlights in v2

1. **Filme & TV-Serien in einer Bibliothek (`LibraryView`)**
   - Flüssiges **2-Spalten-Poster-Raster** oder kompakte **Listenansicht** mit lokalem Memory- & SHA-256-Disk-Cache (`ImageCacheService`).
   - Kombinierbare Facetten-Filter für **Medientyp** (*Alle*, *Filme*, *Serien*), **Status** (*Watchlist*, *Gesehen*, *Favoriten*), **Schweizer Streaming-Dienste** (*Netflix*, *Prime Video*, *Disney+*, *Apple TV+*, *blue TV*, *HBO Max*, *Sky/WOW*, *Paramount+*) und **Genres**.
   - Serien-Unterstützung mit Staffel- & Episodenanzahl, Serienstatus (*Laufend*, *Beendet*) sowie interaktivem **Staffel-Fortschritt**.

2. **Live-Suche & Entdecken (`SearchView`)**
   - **3-Spalten-Discovery-Grid** mit ~300 ms Debounce über TMDB (`/search/multi`, `/trending/all/week`) sowie Offline-Fallback-Katalog.
   - Sofortiges **1-Tap-Hinzufügen (`+`)**: Speichert den Titel direkt in SwiftData und indexiert im Hintergrund automatisch deutsche Metadaten, IMDb-/TMDB-Wertung, CH-Streaming-Anbieter und Magnet-Links.
   - Detailansicht (`MediaDetailView`) lässt sich bereits vor dem Speichern direkt aus der Suche öffnen.

3. **Einheitliches Bewertungssystem (1.0 – 10.0 in 0.5-Schritten)**
   - Taktile 20-Stufen-Bewertung (`RatingControlView`) mit kompakter Darstellung ohne unnötige Nachkommastellen (`8/10`, `8.5/10`).
   - Markantes goldenes **IMDb-Badge** (`#F5C518`) – exakt via optionalem OMDb-Key oder als TMDB-Schätzung.
   - Chronologisches Tagebuch aller gesehenen Titel nach Monat gruppiert (`WatchedView`).

4. **Magnet-Links & Release-Spec-Parser (CH Eigengebrauch)**
   - Unterstützt selbstgehostete **Torznab-Endpoints** (*Prowlarr / Jackett*) für Filme (`cat=2000`) und Serien/Staffel-Pakete (`cat=5000`), **Custom-JSON-APIs** sowie manuelles Einfügen.
   - `ReleaseNameParser` erkennt automatisch technische Qualitätsmerkmale aus Release-Namen (*4K UHD*, *1080p*, *BluRay Remux*, *WEB-DL*, *Dolby Vision*, *HDR10+*, *HEVC / x265*, *TrueHD Atmos*, *DTS-HD MA*, *MULTI / DE / EN*, *S01 / Komplett*) und sortiert nach **Beste Qualität**, **Meiste Seeder** oder **Kleinste Grösse**.
   - Verarbeitet ausschliesslich reine `magnet:?xt=urn:btih:…`-URIs (keine `.torrent`-Dateien).

5. **Profil, Statistiken, Markdown-Checklisten & JSON-Vollbackup (`ProfileView`)**
   - Übersicht über Gesamtbibliothek, Abschlussquote, gesamte **Schauzeit** (Tage & Stunden), Bewertungsdurchschnitt, Top-Genres und **CH-Streaming-Abdeckung**.
   - **Markdown-Checklisten-Export & -Import** (Datei oder Zwischenablage) mit automatischer TMDB-Titelauflösung:
     ```markdown
     - [ ] Thor: Ragnarok
     - [x] Dune: Part Two 8.5/10 Bildgewaltiges Meisterwerk
     - [x] Severance 9/10
     ```
   - Verlustfreies **JSON-Vollbackup** (`Filmliste-Backup.json`) inklusive Staffelfortschritt, Streams, Magnet-Links, Bewertungen und Notizen.

---

## Projektstruktur

```text
Filmliste/
├── App/          # FilmlisteApp (@main SwiftData Container) & RootTabView (4 native Tabs)
├── Models/       # Movie (@Model für Film & Serie), RatingFormatter, GenreCatalog, LibraryFilter, AppSettings
├── SampleData/   # IndexedMediaDraft & Offline-Starterkatalog (Filme & Serien)
├── Services/
│   ├── TMDBService.swift               # Multi-Search, Weekly Trending, Film/TV-Details, CH Watch Providers, OMDb
│   ├── LibraryIndexer.swift            # Nicht-blockierende Hintergrund-Indexierung
│   ├── ReleaseNameParser.swift         # Strukturierte Video-/Audio-/HDR-Badges & Qualitäts-Score
│   ├── MagnetLinkProvider.swift        # Protokoll, Sortierung & Suchabfragen (Film & Serie)
│   ├── ConfigurableMagnetService.swift # Torznab XML & Custom JSON (strikt magnet:?xt=urn:btih:…)
│   ├── BackupAndMarkdownService.swift  # Markdown-Checklisten-Parser/Exporter & JSON-Vollbackup
│   └── ImageCacheService.swift         # 120fps NSCache + SHA-256 Disk-Cache
├── Theme/        # AppTheme (OLED #000000 / #141416) & Haptics
└── Views/        # Library, Search, Watched, Profile, Detail, Settings & Components
```

---

## `.ipa` erstellen

### Option A: Ad-Hoc / Sideloading `.ipa` (AltStore, SideStore, Feather, Sideloadly)
Auf macOS mit Xcode 16+:
```bash
chmod +x scripts/build_ipa.sh
./scripts/build_ipa.sh unsigned
# Ergebnis: build/Filmliste.ipa
```

### Option B: Signierte `.ipa` (Apple Developer Team-ID)
```bash
./scripts/build_ipa.sh signed DEINE_TEAM_ID
# Ergebnis: build/Export/Filmliste.ipa
```

### Option C: Automatischer Cloud-Build via GitHub Actions
Bei jedem Push baut `.github/workflows/build-ipa.yml` auf `macos-15` automatisch das Release-Paket `Filmliste.ipa` und veröffentlicht es als Artifact sowie unter GitHub Releases.
