# Filmliste (iOS • SwiftUI & SwiftData)

Schnelle, native und minimalistische iOS-App im warmen Dark-Cinema-Design zur Verwaltung deiner persönlichen Filmliste.

## Features (3 Kern-Screens)

1. **Meine Filme (`HomeView`)**
   - Flüssiges **2-Spalten-Poster-Grid** mit lokalem Memory- & Disk-Bildcache (`ImageCacheService`).
   - Sofort-Suchleiste & 5 Filter-Chips (**Alle**, **Watchlist**, **Gesehen**, **Streaming**, **Favoriten**).
   - Streaming-Badges direkt auf den Postern (Netflix, Prime Video, Apple TV+, Disney+, Sky/WOW, Paramount+, blue TV) sowie Bewertungs-Pill oben rechts.
2. **Film hinzufügen (`AddMovieView`)**
   - **Live Auto-Indexierung** (250 ms Debounce): Lädt parallel per Single-Request (`append_to_response`) Cover, deutsche Beschreibung, Laufzeit, Cast/Regie, IMDb/TMDB-Ratings, verfügbare **Schweizer Streaming-Anbieter (`CH`)** und Magnet-Links.
   - Direktes Setzen von Watchlist, Gesehen-Status und eigener 5-Sterne-Bewertung (inkl. halber Sterne).
   - Funktioniert dank integriertem Demo-Katalog sofort nach dem ersten Start – auch bevor ein eigener TMDB-Key hinterlegt wurde.
3. **Gesehen (`WatchedView`)**
   - Kompakte **Statistik-Übersicht** oben (Anzahl Filme, gesamte Spielzeit in Stunden, Durchschnitts-Sterne & Top-Genre).
   - Sortier- & Filter-Chips (*Chronologisch*, *Nach Bewertung*, *Dieses Jahr*, *Monatlich*, *Meistgesehen*).
   - Chronologische Monats-Gruppierung (*Diesen Monat*, *Letzter Monat*, usw.) mit Watch-Datum-Badge, eigener Bewertung und Kommentar.

---

## Modulare Architektur

```text
Filmliste/
├── App/          # FilmlisteApp (@main SwiftData Container) & ContentView (Custom Dark TabBar)
├── Models/       # Movie (@Model), StreamingProvider, MagnetLinkItem, AppSettings (@Observable)
├── Services/
│   ├── TMDBService.swift               # TMDB API v3 Key & v4 Bearer Support + CH Watch Providers + OMDb
│   ├── MagnetLinkProvider.swift        # Protokoll für Magnet-Link-Discovery
│   ├── ConfigurableMagnetService.swift # Torznab (Prowlarr/Jackett) & Custom JSON (nur magnet:?xt= URIs)
│   ├── AutoIndexCoordinator.swift      # Parallele Live-Indexierung
│   └── ImageCacheService.swift         # NSCache + SHA-256 Disk-Cache
├── Theme/        # CinemaTheme (Warm Obsidian Palette) & Haptics
└── Views/        # Home, Add, Watched, Detail, Settings & Components
```

---

## Konfiguration (TMDB & Magnet-Links)

Tippe in der App oben rechts auf das Profil-/Einstellungs-Icon:

- **TMDB API-Key**: Kostenlosen API-Key (v3) oder Read-Access-Token (v4) von `themoviedb.org` eintragen. Standard-Region ist **`CH` (Schweiz)**.
- **Magnet-Link-Schnittstelle (CH Eigengebrauch)**:
  - **Torznab (Prowlarr / Jackett)**: Endpoint z. B. `http://192.168.1.50:9696/1/api` + API-Key. Sucht automatisch via `imdbid` bzw. Titel + Jahr.
  - **Custom JSON API**: Eigener JSON-Endpoint mit optionalen Platzhaltern `{query}`, `{title}`, `{year}`, `{imdb_id}`, `{tmdb_id}`. Akzeptiert Root-Arrays oder `{ "results" | "streams" | "torrents": [...] }` mit `magnet`/`magnetURI` oder `infoHash`.
  - Es werden **ausschliesslich `magnet:?xt=urn:btih:...`-Links** verarbeitet und lokal in SwiftData gespeichert.

---

## `.ipa` erstellen

### Option A: Unsignierte `.ipa` (für AltStore, SideStore, Sideloadly, Feather)
Auf einem Mac mit Xcode 15/16+:
```bash
chmod +x scripts/build_ipa.sh
./scripts/build_ipa.sh unsigned
# Ergebnis: build/Filmliste-unsigned.ipa
```

### Option B: Signierte `.ipa` (Apple Developer Account)
```bash
./scripts/build_ipa.sh signed DEINE_TEAM_ID
# Ergebnis: build/Export/Filmliste.ipa
```
Oder direkt in Xcode `Filmliste.xcodeproj` öffnen → Signing Team wählen → **Product → Archive**.

### Option C: Cloud-Build ohne Mac via GitHub Actions
Repository auf GitHub pushen → der Workflow `.github/workflows/build-ipa.yml` baut automatisch auf `macos-15` das Paket `Filmliste-unsigned.ipa` als Download-Artifact.
