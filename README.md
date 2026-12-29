# Filmliste v2.0 (iOS 18+ / iOS 26 Liquid Glass • SwiftUI & SwiftData)

Native, ultraschnelle iOS-App im rahmenlosen **OLED-Dark-Design** (`#000000` / `#121214` / `#1C1C1E`) mit **iOS 26 Liquid Glass**, **Cinema-Yellow-Akzent** (`#F5C518`), Live-Sprachumschaltung (**Deutsch / English**), Schweizer Streaming-Verfügbarkeit (`CH`), taktiler **10-Sterne-Bewertungsskala** und Magnet-Link-Integration.

---

## Highlights in v2.0

1. **iOS 26 Liquid Glass & Kino-Atmosphäre (`RootTabView`, `LiquidGlassModifiers`)**
   - Native SwiftUI `TabView` / `Tab`-Navigation mit `.tabBarMinimizeBehavior(.onScrollDown)`: **Bibliothek**, **Gesehen**, **Profil** sowie abgesetztem **Suche**-Tab (`role: .search`), der sich als Liquid-Glass-Suchleiste entfaltet.
   - `GlassEffectContainer` & `.glassEffect(...)` ausschliesslich auf schwebenden Navigations- und Steuerelementen (inkl. `#available(iOS 26.0, *)`-Fallbacks für iOS 18+).
   - **Poster-adaptive Hintergrundstimmung** (`PosterPaletteService`) und native **Zoom-Posterübergänge** (`.navigationTransition(.zoom)`) in die Detailansicht.
   - Einheitliches **Cinema Yellow** (`#F5C518` / `#FFD60A`) als App-Tint ohne störende Rahmenlinien.

2. **Deutsch / English Live-Umschaltung (`AppLocalization`)**
   - Umschaltbar direkt in den **Einstellungen** (**Deutsch** | **English**) – sofort ohne Neustart inklusive singular-/plural-korrekter Texte, Datumsformate und optionaler Synchronisation der TMDB-Metadatensprache (`de-DE` / `en-US`).

3. **Bibliothek & Live-Suche (`LibraryView`, `SearchView`)**
   - Pixelgenaues **2-Spalten-Poster-Raster** oder kompakte **Listenansicht** mit kombiniertem Status-, Medientyp-, Genre- und **CH-Streaming**-Filter.
   - Einheitliche `#141414`-hinterlegte **Streaming-App-Logos** (`18×18` / `22×22`) inklusive angeglichenem `+N`-Badge und sauberem horizontalen Padding in der Detailansicht.
   - **3-Spalten-Discovery-Grid** mit ~300 ms Debounce (`/search/multi`, `/trending/all/week`), kontraststarken Dark-Glass `+` / Cinema-Yellow `✓`-Badges, korrekter TV-Genre-Zuordnung (`10765` *Sci-Fi & Fantasy*, `10759` *Action & Abenteuer*) und konsistenten Zeilenhöhen.

4. **Taktile 10.0-Sterne-Bewertung & ehrliche IMDb-/TMDB-Werte**
   - Klassische **10 Cinema-Yellow-Sterne** in **0.5-Schritten** (`0.5`–`10.0`) mit Tippen (linke/rechte Hälfte), horizontalem Scrubbing, `-0.5`/`+0.5`-Feinjustierung, Löschen-Button und Haptik (`RatingControlView`).
   - Gelbe **IMDb-Badges** erscheinen ausschliesslich bei echt verifizierten OMDb-Scores; sonst werden ehrliche neutrale **TMDB-Werte** angezeigt (keine falschen Labels auf unbewerteten Titeln).

5. **Magnet-Links & Upgrade des Release-Parsers (CH Eigengebrauch)**
   - Zweizeiliger Header mit Sortierung (**Beste Qualität**, **Meiste Seeder**, **Grösse**) und Filter **Ohne 0 Seeder**; tote `0 Seeder`-Torrents werden in der Qualitätssortierung automatisch stark abgewertet.
   - `ReleaseNameParser` erkennt präzise Video-, HDR- und Audio-Codecs (u. a. *4K UHD*, *BluRay Remux*, *Dolby Vision*, *HDR10+*, *HEVC / x265*, *TrueHD Atmos 7.1*, *LPCM 5.1*, *DTS-HD MA 5.1*, *DDP 5.1*, *FLAC*, *Opus*).
   - Verarbeitet ausschliesslich reine `magnet:?xt=urn:btih:…`-URIs.

6. **Profil, Tagebuch, einheitliche Statistiken & Backup (`ProfileView`, `WatchedView`, `SettingsView`)**
   - Zentralisierter **`LibraryStatsService`** als Single Source of Truth für identische Zahlen, Schauzeiten und Quoten in `Profil` und `Gesehen`.
   - Optionales **`watchedDate: Date?`**: Undatierte `[x]`-Markdown-Importe landen sauber unter **Ohne Datum** / **No Date** und sind in der Detailansicht editier- oder löschbar.
   - Reduziertes `Gesehen`-Tagebuch mit einzeiliger Zusammenfassung, Sortiermenü und 1-Zeilen-Notizvorschau.
   - Vertikales **`Swift Charts`-Bewertungshistogramm** (`≤2`, `2.5–4`, `4.5–6`, `6.5–8`, `8.5–10`) in Cinema Yellow und `Alle` / `Gesehen`-Umschalter bei Lieblings-Genres.
   - **Markdown-Checklisten-Import/-Export** (inkl. Film-Priorisierung & `Auto`/`Film`/`Serie`-Umschalter) sowie **JSON-Vollbackup** übersichtlich in den **Einstellungen**.

---

## Projektstruktur

```text
Filmliste/
├── App/          # FilmlisteApp (@main SwiftData Container) & RootTabView (Liquid Glass Tabs)
├── Models/       # Movie, AppLocalization (DE/EN), RatingFormatter, GenreCatalog, LibraryFilter, AppSettings
├── SampleData/   # IndexedMediaDraft, Migration & Offline-Starterkatalog (Filme & Serien)
├── Services/
│   ├── TMDBService.swift               # Multi-Search, Trending, Film/TV-Details, CH Watch Providers, OMDb
│   ├── LibraryStatsService.swift       # Zentrale Statistik- & Histogramm-Berechnung
│   ├── PosterPaletteService.swift      # Poster-adaptive Hintergrundfarben
│   ├── LibraryIndexer.swift            # Nicht-blockierende Hintergrund-Indexierung
│   ├── ReleaseNameParser.swift         # Video-/Audio-/HDR-Codec-Parser & Qualitäts-Score
│   ├── MagnetLinkProvider.swift        # Protokoll, Sortierung (0-Seeder-Penalty) & Suchabfragen
│   ├── ConfigurableMagnetService.swift # Torznab XML & Custom JSON (strikt magnet:?xt=urn:btih:…)
│   ├── BackupAndMarkdownService.swift  # Markdown-Checklisten-Parser/Exporter & JSON-Vollbackup
│   └── ImageCacheService.swift         # NSCache + SHA-256 Disk-Cache
├── Theme/        # AppTheme (OLED #000000 / Cinema Yellow #F5C518), LiquidGlassModifiers & Haptics
└── Views/        # Library, Search, Watched, Profile, Detail, Settings & Components
```

---

## `.ipa` erstellen

### Option A: Automatischer Cloud-Build via GitHub Actions (Xcode 26)
`.github/workflows/build-ipa.yml` kompiliert und paketiert `Filmliste.ipa` automatisch auf `macos-26` (Xcode 26) und veröffentlicht auf `main` das fertige Release unter `v2.0.<run_number>`.

### Option B: Lokal auf macOS mit Xcode 26+
```bash
chmod +x scripts/build_ipa.sh
./scripts/build_ipa.sh unsigned
# Ergebnis: build/Filmliste.ipa (für AltStore, SideStore, Feather, Sideloadly)
```

### Option C: Signierte `.ipa` (Apple Developer Team-ID)
```bash
./scripts/build_ipa.sh signed DEINE_TEAM_ID
# Ergebnis: build/Export/Filmliste.ipa
```
