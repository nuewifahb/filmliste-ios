import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Parsed Markdown Checklist Entry
struct ParsedMarkdownEntry: Sendable, Hashable {
    var title: String
    var yearHint: Int?
    var isWatched: Bool
    var userRating: Double?
    var userComment: String

    init(
        title: String,
        yearHint: Int? = nil,
        isWatched: Bool,
        userRating: Double? = nil,
        userComment: String = ""
    ) {
        self.title = title
        self.yearHint = yearHint
        self.isWatched = isWatched
        self.userRating = userRating
        self.userComment = userComment
    }
}

// MARK: - Import Summary Report
struct MarkdownImportReport: Sendable, Hashable {
    var added: Int
    var updated: Int
    var skipped: Int

    init(added: Int = 0, updated: Int = 0, skipped: Int = 0) {
        self.added = added
        self.updated = updated
        self.skipped = skipped
    }

    var totalProcessed: Int {
        added + updated + skipped
    }
}

// MARK: - Full JSON Backup Document & DTO
struct LibraryBackupDocument: Codable, Sendable {
    var version: Int = 2
    var exportedAt: Date
    var items: [MovieBackupDTO]

    init(version: Int = 2, exportedAt: Date = .now, items: [MovieBackupDTO]) {
        self.version = version
        self.exportedAt = exportedAt
        self.items = items
    }
}

struct MovieBackupDTO: Codable, Hashable, Sendable, Identifiable {
    var id: UUID
    var mediaType: MediaType
    var tmdbID: Int?
    var imdbID: String?
    var title: String
    var originalTitle: String
    var releaseYear: Int
    var endYear: Int?
    var runtimeMinutes: Int
    var overview: String
    var posterURL: String
    var backdropURL: String
    var director: String
    var creators: [String]
    var imdbRating: Double?
    var imdbIsEstimated: Bool
    var tmdbRatingPercent: Int?
    var isWatchlist: Bool
    var isWatched: Bool
    var watchedDate: Date?
    var isRewatch: Bool
    var userRating: Double?
    var ratingScaleVersion: Int
    var userComment: String
    var isFavorite: Bool
    var addedAt: Date
    var genres: [String]
    var cast: [String]
    var numberOfSeasons: Int
    var numberOfEpisodes: Int
    var seriesStatus: String
    var seasons: [SeasonInfo]
    var watchedSeasons: [Int]
    var trailerKey: String?
    var streamingProviders: [StreamingProvider]
    var magnetLinks: [MagnetLinkItem]
    var lastIndexedAt: Date?

    @MainActor
    init(movie: Movie) {
        self.id = movie.id
        self.mediaType = movie.mediaType
        self.tmdbID = movie.tmdbID
        self.imdbID = movie.imdbID
        self.title = movie.title
        self.originalTitle = movie.originalTitle
        self.releaseYear = movie.releaseYear
        self.endYear = movie.endYear
        self.runtimeMinutes = movie.runtimeMinutes
        self.overview = movie.overview
        self.posterURL = movie.posterURL
        self.backdropURL = movie.backdropURL
        self.director = movie.director
        self.creators = movie.creators
        self.imdbRating = movie.imdbRating
        self.imdbIsEstimated = movie.imdbIsEstimated
        self.tmdbRatingPercent = movie.tmdbRatingPercent
        self.isWatchlist = movie.isWatchlist
        self.isWatched = movie.isWatched
        self.watchedDate = movie.watchedDate
        self.isRewatch = movie.isRewatch
        self.userRating = movie.userRating
        self.ratingScaleVersion = movie.ratingScaleVersion
        self.userComment = movie.userComment
        self.isFavorite = movie.isFavorite
        self.addedAt = movie.addedAt
        self.genres = movie.genres
        self.cast = movie.cast
        self.numberOfSeasons = movie.numberOfSeasons
        self.numberOfEpisodes = movie.numberOfEpisodes
        self.seriesStatus = movie.seriesStatus
        self.seasons = movie.seasons
        self.watchedSeasons = movie.watchedSeasons.sorted()
        self.trailerKey = movie.trailerKey
        self.streamingProviders = movie.streamingProviders
        self.magnetLinks = movie.magnetLinks
        self.lastIndexedAt = movie.lastIndexedAt
    }

    @MainActor
    func toMovie() -> Movie {
        let normalizedRating: Double?
        if let rawRating = userRating {
            let scaled = ratingScaleVersion < 2 ? (rawRating * 2.0) : rawRating
            normalizedRating = RatingFormatter.snap(scaled)
        } else {
            normalizedRating = nil
        }

        let movie = Movie(
            id: id,
            mediaType: mediaType,
            tmdbID: tmdbID,
            imdbID: imdbID,
            title: title,
            originalTitle: originalTitle,
            releaseYear: releaseYear,
            runtimeMinutes: runtimeMinutes,
            overview: overview,
            posterURL: posterURL,
            backdropURL: backdropURL,
            director: director,
            imdbRating: imdbRating,
            imdbIsEstimated: imdbIsEstimated,
            tmdbRatingPercent: tmdbRatingPercent,
            genres: genres,
            cast: cast,
            streamingProviders: streamingProviders,
            magnetLinks: magnetLinks,
            isWatchlist: isWatchlist,
            isWatched: isWatched,
            watchedDate: watchedDate,
            userRating: normalizedRating,
            userComment: userComment,
            isFavorite: isFavorite,
            addedAt: addedAt
        )
        movie.endYear = endYear
        movie.creators = creators
        movie.isRewatch = isRewatch
        movie.numberOfSeasons = numberOfSeasons
        movie.numberOfEpisodes = numberOfEpisodes
        movie.seriesStatus = seriesStatus
        movie.seasons = seasons
        movie.watchedSeasons = Set(watchedSeasons)
        movie.trailerKey = trailerKey
        movie.lastIndexedAt = lastIndexedAt
        movie.ratingScaleVersion = 2
        return movie
    }

    @MainActor
    func apply(to existing: Movie) {
        existing.mediaType = mediaType
        existing.tmdbID = tmdbID ?? existing.tmdbID
        existing.imdbID = imdbID ?? existing.imdbID
        existing.title = title
        existing.originalTitle = originalTitle.isEmpty ? title : originalTitle
        existing.releaseYear = releaseYear > 0 ? releaseYear : existing.releaseYear
        existing.endYear = endYear ?? existing.endYear
        if runtimeMinutes > 0 { existing.runtimeMinutes = runtimeMinutes }
        if !overview.isEmpty { existing.overview = overview }
        if !posterURL.isEmpty { existing.posterURL = posterURL }
        if !backdropURL.isEmpty { existing.backdropURL = backdropURL }
        if !director.isEmpty { existing.director = director }
        if !creators.isEmpty { existing.creators = creators }
        if let imdbRating {
            existing.imdbRating = imdbRating
            existing.imdbIsEstimated = imdbIsEstimated
        }
        if let tmdbRatingPercent {
            existing.tmdbRatingPercent = tmdbRatingPercent
        }
        existing.isWatchlist = isWatchlist
        existing.isWatched = isWatched
        existing.watchedDate = watchedDate ?? existing.watchedDate
        existing.isRewatch = isRewatch
        if let rawRating = userRating {
            let scaled = ratingScaleVersion < 2 ? (rawRating * 2.0) : rawRating
            existing.userRating = RatingFormatter.snap(scaled)
        }
        existing.ratingScaleVersion = 2
        if !userComment.isEmpty {
            existing.userComment = userComment
        }
        existing.isFavorite = isFavorite
        if !genres.isEmpty { existing.genres = genres }
        if !cast.isEmpty { existing.cast = cast }
        if numberOfSeasons > 0 { existing.numberOfSeasons = numberOfSeasons }
        if numberOfEpisodes > 0 { existing.numberOfEpisodes = numberOfEpisodes }
        if !seriesStatus.isEmpty { existing.seriesStatus = seriesStatus }
        if !seasons.isEmpty { existing.seasons = seasons }
        if !watchedSeasons.isEmpty {
            existing.watchedSeasons = existing.watchedSeasons.union(watchedSeasons)
        }
        if let trailerKey, !trailerKey.isEmpty {
            existing.trailerKey = trailerKey
        }
        if !streamingProviders.isEmpty {
            existing.streamingProviders = streamingProviders
        }
        if !magnetLinks.isEmpty {
            var merged = existing.magnetLinks
            var seen = Set(merged.map { ($0.infoHash ?? $0.id).lowercased() })
            for m in magnetLinks where m.isValidMagnet {
                let k = (m.infoHash ?? m.id).lowercased()
                if seen.insert(k).inserted {
                    merged.append(m)
                }
            }
            existing.magnetLinks = merged
        }
        if let lastIndexedAt {
            existing.lastIndexedAt = lastIndexedAt
        }
    }
}

// MARK: - SwiftUI FileDocument Wrappers (.fileExporter / .fileImporter)
struct TextFileDocument: FileDocument {
    static var readableContentTypes: [UTType] {
        var types: [UTType] = [.plainText, .utf8PlainText]
        if let md = UTType(filenameExtension: "md") {
            types.insert(md, at: 0)
        }
        return types
    }

    static var writableContentTypes: [UTType] {
        if let md = UTType(filenameExtension: "md") {
            return [md, .plainText]
        }
        return [.plainText]
    }

    var text: String

    init(text: String = "") {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let decoded = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.text = decoded
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let data = Data(text.utf8)
        return FileWrapper(regularFileWithContents: data)
    }
}

struct JSONBackupFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    static var writableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - Backup & Markdown Checklist Service
enum BackupAndMarkdownService {
    // MARK: - Markdown Checklist Export
    /// Exports library items in the exact checklist format:
    /// `- [ ] Thor: Ragnarok`
    /// `- [x] Dune: Part Two 8.5/10 war gut`
    @MainActor
    static func exportMarkdown(items: [Movie]) -> String {
        let unwatched = items
            .filter { !$0.isWatched }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        let watched = items
            .filter { $0.isWatched }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }

        let ordered = unwatched + watched
        var lines: [String] = []
        lines.reserveCapacity(ordered.count)

        for item in ordered {
            let cleanTitle = item.title
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanTitle.isEmpty else { continue }

            if item.isWatched {
                var parts: [String] = ["- [x]", cleanTitle]
                if let rating = item.userRating {
                    parts.append(RatingFormatter.outOfTen(rating))
                }
                let singleLineComment = item.userComment
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
                if !singleLineComment.isEmpty {
                    parts.append(singleLineComment)
                }
                lines.append(parts.joined(separator: " "))
            } else {
                lines.append("- [ ] \(cleanTitle)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Markdown Checklist Parser
    /// Parses lines matching `^\s*[-*]\s*\[([ xX])\]\s*(.+)$` with optional `<1..10>/10` rating and trailing comment.
    static func parseMarkdown(_ text: String) -> [ParsedMarkdownEntry] {
        guard let lineRegex = try? NSRegularExpression(
            pattern: #"^\s*[-*]\s*\[([ xX])\]\s*(.+)$"#,
            options: []
        ),
        let ratingRegex = try? NSRegularExpression(
            pattern: #"(?:^|\s)(10(?:[.,]0)?|[1-9](?:[.,][05])?)\s*/\s*10(?=\s|$)"#,
            options: []
        ) else {
            return []
        }

        var entries: [ParsedMarkdownEntry] = []
        let rawLines = text.components(separatedBy: .newlines)

        for rawLine in rawLines {
            let nsLine = NSRange(rawLine.startIndex..<rawLine.endIndex, in: rawLine)
            guard let lineMatch = lineRegex.firstMatch(in: rawLine, options: [], range: nsLine),
                  lineMatch.numberOfRanges >= 3,
                  let checkRange = Range(lineMatch.range(at: 1), in: rawLine),
                  let bodyRange = Range(lineMatch.range(at: 2), in: rawLine) else {
                continue
            }

            let checkChar = rawLine[checkRange].lowercased()
            let isWatched = (checkChar == "x")
            let body = String(rawLine[bodyRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { continue }

            var rawTitlePart = body
            var parsedRating: Double? = nil
            var parsedComment = ""

            let nsBody = NSRange(body.startIndex..<body.endIndex, in: body)
            let ratingMatches = ratingRegex.matches(in: body, options: [], range: nsBody)

            // Use the first rating token that leaves a non-empty title before it
            if let validMatch = ratingMatches.first(where: { m in
                guard let fullRange = Range(m.range(at: 0), in: body) else { return false }
                let prefix = body[..<fullRange.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
                return !prefix.isEmpty
            }),
               let fullTokenRange = Range(validMatch.range(at: 0), in: body),
               let numberTokenRange = Range(validMatch.range(at: 1), in: body) {
                rawTitlePart = String(body[..<fullTokenRange.lowerBound])
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                let numericString = String(body[numberTokenRange])
                    .replacingOccurrences(of: ",", with: ".")
                if let value = Double(numericString) {
                    parsedRating = RatingFormatter.snap(value)
                }

                parsedComment = String(body[fullTokenRange.upperBound...])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }

            let (cleanTitle, yearHint) = extractTrailingYearHint(from: rawTitlePart)
            guard !cleanTitle.isEmpty else { continue }

            entries.append(
                ParsedMarkdownEntry(
                    title: cleanTitle,
                    yearHint: yearHint,
                    isWatched: isWatched,
                    userRating: parsedRating,
                    userComment: parsedComment
                )
            )
        }

        return entries
    }

    private static func extractTrailingYearHint(from rawTitle: String) -> (String, Int?) {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let regex = try? NSRegularExpression(
            pattern: #"^(.+?)\s*\(((?:19|20)\d{2})\)\s*$"#,
            options: []
        ) else {
            return (trimmed, nil)
        }

        let nsRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        guard let match = regex.firstMatch(in: trimmed, options: [], range: nsRange),
              match.numberOfRanges == 3,
              let titleRange = Range(match.range(at: 1), in: trimmed),
              let yearRange = Range(match.range(at: 2), in: trimmed),
              let year = Int(trimmed[yearRange]) else {
            return (trimmed, nil)
        }

        let strippedTitle = String(trimmed[titleRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        return strippedTitle.isEmpty ? (trimmed, nil) : (strippedTitle, year)
    }

    // MARK: - Markdown Checklist Import (TMDB Auto-Index + Offline Fallback)
    @MainActor
    static func importMarkdown(
        _ text: String,
        into context: ModelContext,
        onProgress: ((Int, Int) -> Void)? = nil
    ) async -> MarkdownImportReport {
        let parsedEntries = parseMarkdown(text)
        guard !parsedEntries.isEmpty else {
            return MarkdownImportReport()
        }

        let settings = AppSettings.shared
        let tmdbKey = settings.cleanTMDBKey
        let omdbKey = settings.cleanOMDbKey
        let region = settings.watchRegion
        let language = settings.languageCode
        let magnetConfig = settings.magnetConfiguration

        let tmdbService = TMDBService()
        let magnetProvider: any MagnetLinkProvider = ConfigurableMagnetService()

        var existingMovies = (try? context.fetch(FetchDescriptor<Movie>())) ?? []
        var report = MarkdownImportReport()
        let total = parsedEntries.count

        for (index, entry) in parsedEntries.enumerated() {
            onProgress?(index + 1, total)

            let resolvedDraft = await resolveDraft(
                for: entry,
                tmdbService: tmdbService,
                tmdbKey: tmdbKey,
                omdbKey: omdbKey,
                region: region,
                language: language
            )

            // Match existing item by (tmdbID + mediaType) or case-insensitive title / originalTitle
            let matchingExisting: Movie? = {
                if let draft = resolvedDraft, draft.id > 0 {
                    if let byID = existingMovies.first(where: {
                        $0.tmdbID == draft.id && $0.mediaType == draft.mediaType
                    }) {
                        return byID
                    }
                }
                let lowerParsed = entry.title.lowercased()
                let lowerResolved = resolvedDraft?.title.lowercased()
                return existingMovies.first(where: { item in
                    let itemTitle = item.title.lowercased()
                    let itemOrig = item.originalTitle.lowercased()
                    if itemTitle == lowerParsed || itemOrig == lowerParsed {
                        return true
                    }
                    if let lowerResolved, (itemTitle == lowerResolved || itemOrig == lowerResolved) {
                        return true
                    }
                    return false
                })
            }()

            if let existing = matchingExisting {
                if let draft = resolvedDraft {
                    draft.apply(to: existing)
                }
                if entry.isWatched {
                    existing.isWatched = true
                    if existing.watchedDate == nil {
                        existing.watchedDate = .now
                    }
                    existing.isWatchlist = false
                } else if !existing.isWatched {
                    existing.isWatchlist = true
                }
                if let rating = entry.userRating {
                    existing.userRating = RatingFormatter.snap(rating)
                }
                if !entry.userComment.isEmpty {
                    existing.userComment = entry.userComment
                }
                existing.lastIndexedAt = .now
                report.updated += 1
            } else {
                let newMovie: Movie
                if let draft = resolvedDraft {
                    newMovie = draft.toMovie(
                        isWatchlist: !entry.isWatched,
                        isWatched: entry.isWatched,
                        watchedDate: entry.isWatched ? .now : nil,
                        userRating: entry.userRating,
                        userComment: entry.userComment
                    )
                    newMovie.lastIndexedAt = .now
                } else {
                    newMovie = Movie(
                        mediaType: .movie,
                        tmdbID: nil,
                        imdbID: nil,
                        title: entry.title,
                        originalTitle: entry.title,
                        releaseYear: entry.yearHint ?? Calendar.current.component(.year, from: .now),
                        isWatchlist: !entry.isWatched,
                        isWatched: entry.isWatched,
                        watchedDate: entry.isWatched ? .now : nil,
                        userRating: entry.userRating,
                        userComment: entry.userComment
                    )
                }

                if magnetConfig.isEnabled && newMovie.magnetLinks.isEmpty {
                    let query = MagnetSearchQuery(
                        mediaType: newMovie.mediaType,
                        title: newMovie.title,
                        originalTitle: newMovie.originalTitle,
                        releaseYear: newMovie.releaseYear,
                        imdbID: newMovie.imdbID,
                        tmdbID: newMovie.tmdbID
                    )
                    if let magnets = try? await magnetProvider.searchMagnets(for: query, config: magnetConfig),
                       !magnets.isEmpty {
                        newMovie.magnetLinks = magnets
                    }
                }

                context.insert(newMovie)
                existingMovies.append(newMovie)
                report.added += 1
            }
        }

        try? context.save()
        return report
    }

    private static func resolveDraft(
        for entry: ParsedMarkdownEntry,
        tmdbService: TMDBService,
        tmdbKey: String,
        omdbKey: String,
        region: String,
        language: String
    ) async -> IndexedMediaDraft? {
        // Offline mode: match SampleMovies.fallbackCatalog cleanly without forcing unrelated fallback[0]
        if tmdbKey.isEmpty {
            return matchOfflineCatalog(title: entry.title, yearHint: entry.yearHint)
        }

        guard let hits = try? await tmdbService.searchMulti(
            query: entry.title,
            filter: .all,
            apiKey: tmdbKey,
            language: language
        ), !hits.isEmpty else {
            return matchOfflineCatalog(title: entry.title, yearHint: entry.yearHint)
        }

        let bestHit = selectBestHit(from: hits, targetTitle: entry.title, yearHint: entry.yearHint)
        if let complete = try? await tmdbService.fetchCompleteMedia(
            tmdbID: bestHit.tmdbID,
            mediaType: bestHit.mediaType,
            apiKey: tmdbKey,
            omdbKey: omdbKey,
            region: region,
            language: language
        ) {
            return complete
        }
        return bestHit.toMinimalDraft()
    }

    private static func selectBestHit(
        from hits: [TMDBSearchHit],
        targetTitle: String,
        yearHint: Int?
    ) -> TMDBSearchHit {
        let lowerTarget = targetTitle.lowercased()

        if let yearHint {
            if let exactTitleAndYear = hits.first(where: {
                $0.releaseYear == yearHint
                    && ($0.title.lowercased() == lowerTarget || $0.originalTitle.lowercased() == lowerTarget)
            }) {
                return exactTitleAndYear
            }
            if let sameYear = hits.first(where: { $0.releaseYear == yearHint }) {
                return sameYear
            }
        }

        if let exactTitle = hits.first(where: {
            $0.title.lowercased() == lowerTarget || $0.originalTitle.lowercased() == lowerTarget
        }) {
            return exactTitle
        }

        return hits[0]
    }

    private static func matchOfflineCatalog(title: String, yearHint: Int?) -> IndexedMediaDraft? {
        let q = title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return nil }

        if let exact = SampleMovies.fallbackCatalog.first(where: { draft in
            let titleMatch = draft.title.lowercased() == q || draft.originalTitle.lowercased() == q
            if let yearHint {
                return titleMatch && draft.releaseYear == yearHint
            }
            return titleMatch
        }) {
            return exact
        }

        return SampleMovies.fallbackCatalog.first(where: { draft in
            draft.title.lowercased().contains(q) || draft.originalTitle.lowercased().contains(q)
        })
    }

    // MARK: - Full JSON Backup Export & Import
    @MainActor
    static func exportJSONData(items: [Movie]) throws -> Data {
        let sortedItems = items.sorted { lhs, rhs in
            if lhs.addedAt != rhs.addedAt {
                return lhs.addedAt > rhs.addedAt
            }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
        let dtos = sortedItems.map { MovieBackupDTO(movie: $0) }
        let document = LibraryBackupDocument(version: 2, exportedAt: .now, items: dtos)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(document)
    }

    @MainActor
    static func importJSONData(
        _ data: Data,
        into context: ModelContext
    ) throws -> MarkdownImportReport {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let document: LibraryBackupDocument
        if let decodedDoc = try? decoder.decode(LibraryBackupDocument.self, from: data) {
            document = decodedDoc
        } else {
            // Also accept a top-level array of MovieBackupDTOs
            let bareItems = try decoder.decode([MovieBackupDTO].self, from: data)
            document = LibraryBackupDocument(version: 2, exportedAt: .now, items: bareItems)
        }

        var existingMovies = (try? context.fetch(FetchDescriptor<Movie>())) ?? []
        var report = MarkdownImportReport()

        for dto in document.items {
            let cleanTitle = dto.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanTitle.isEmpty else {
                report.skipped += 1
                continue
            }

            let match: Movie? = {
                if let byUUID = existingMovies.first(where: { $0.id == dto.id }) {
                    return byUUID
                }
                if let tmdbID = dto.tmdbID, tmdbID > 0 {
                    if let byTMDB = existingMovies.first(where: {
                        $0.tmdbID == tmdbID && $0.mediaType == dto.mediaType
                    }) {
                        return byTMDB
                    }
                }
                let lower = cleanTitle.lowercased()
                return existingMovies.first(where: {
                    $0.mediaType == dto.mediaType
                        && $0.releaseYear == dto.releaseYear
                        && $0.title.lowercased() == lower
                })
            }()

            if let existing = match {
                dto.apply(to: existing)
                report.updated += 1
            } else {
                let inserted = dto.toMovie()
                context.insert(inserted)
                existingMovies.append(inserted)
                report.added += 1
            }
        }

        try context.save()
        return report
    }
}
