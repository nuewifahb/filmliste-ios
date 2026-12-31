import Foundation

/// Maps TMDB genre names (German & English, movie & TV variants) to canonical filterable keys,
/// while preserving composite TV genres ("Sci-Fi & Fantasy", "Action & Abenteuer") instead of mislabeling Fantasy as Sci-Fi.
enum GenreCatalog {
    static let sciFiFantasyComposite = "Sci-Fi & Fantasy"
    static let actionAdventureComposite = "Action & Abenteuer"

    static let canonical: [String] = [
        "Action", "Abenteuer", "Sci-Fi", "Fantasy", "Drama", "Komödie",
        "Thriller", "Horror", "Krimi", "Mystery", "Romantik", "Animation",
        "Dokumentation", "Familie", "Historie", "Krieg", "Western", "Musik"
    ]

    private static let phraseRules: [(String, String)] = [
        ("sci-fi & fantasy", "Sci-Fi & Fantasy"),
        ("science-fiction & fantasy", "Sci-Fi & Fantasy"),
        ("science fiction & fantasy", "Sci-Fi & Fantasy"),
        ("action & adventure", "Action & Abenteuer"),
        ("action & abenteuer", "Action & Abenteuer"),
        ("science fiction", "Sci-Fi"),
        ("science-fiction", "Sci-Fi"),
        ("sci-fi", "Sci-Fi"),
        ("scifi", "Sci-Fi"),
        ("tv-film", ""),
        ("tv film", ""),
        ("tv movie", "")
    ]

    private static let tokenRules: [String: String] = [
        "action": "Action",
        "abenteuer": "Abenteuer",
        "adventure": "Abenteuer",
        "fantasy": "Fantasy",
        "drama": "Drama",
        "komödie": "Komödie",
        "comedy": "Komödie",
        "krimi": "Krimi",
        "crime": "Krimi",
        "thriller": "Thriller",
        "horror": "Horror",
        "mystery": "Mystery",
        "liebesfilm": "Romantik",
        "romance": "Romantik",
        "romantik": "Romantik",
        "animation": "Animation",
        "dokumentarfilm": "Dokumentation",
        "dokumentation": "Dokumentation",
        "documentary": "Dokumentation",
        "familie": "Familie",
        "family": "Familie",
        "kids": "Familie",
        "kinder": "Familie",
        "historie": "Historie",
        "history": "Historie",
        "kriegsfilm": "Krieg",
        "krieg": "Krieg",
        "war": "Krieg",
        "western": "Western",
        "musik": "Musik",
        "music": "Musik"
    ]

    // Strictly whole-word token sets so "elf" never matches "helfen"/"zwölf", "rings" != "brings", "mars" != "Marshal", "curse" != "excursion"
    private static let fantasyWordCues: Set<String> = [
        "hogwarts", "magic", "magical", "magie", "magisch", "zauber", "zauberer", "zauberei",
        "wizard", "wizards", "witch", "witches", "hexe", "hexen", "dragon", "dragons",
        "drache", "drachen", "throne", "rings", "mittelerde", "elf", "elfen", "elves",
        "sword", "swords", "kingdom", "kingdoms", "königreich", "curse", "cursed", "fluch",
        "myth", "mythology", "mythos", "vampire", "vampires", "vampir", "vampire", "witcher",
        "narnia", "fantasy", "märchen", "fairy", "sorcerer", "sorcery", "dumbledore",
        "voldemort", "fabel", "prophecy", "prophezeiung", "goblin", "goblins", "daemon",
        "demon", "demons", "dämon", "dämonen"
    ]

    private static let sciFiWordCues: Set<String> = [
        "space", "weltraum", "planet", "planets", "planeten", "alien", "aliens", "galaxy",
        "galaxies", "galaxie", "galaxien", "cyber", "cyberpunk", "robot", "robots", "roboter",
        "android", "androids", "androiden", "zukunft", "future", "zeitreise", "zeitreisen",
        "mars", "raumschiff", "spaceship", "starship", "dystopie", "dystopia", "dystopian",
        "dystopisch", "scifi", "multiverse", "multiversum", "quantum", "quanten", "clone",
        "clones", "klon", "klone", "apokalypse", "apocalypse", "postapokalyptisch"
    ]

    private static let fantasyPhraseRegexes: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: #"\bharry\s+potter\b"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\bmiddle[- ]earth\b"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\bpercy\s+jackson\b"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\blord\s+of\s+the\s+rings\b"#, options: [.caseInsensitive])
    ]

    private static let sciFiPhraseRegexes: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: #"\bstar\s+trek\b"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\bstar\s+wars\b"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\btime[- ]travel\b"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\bsci[- ]fi\b"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\bscience[- ]fiction\b"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\bpost[- ]apocalyp(?:se|tic)\b"#, options: [.caseInsensitive])
    ]

    static func normalize(_ raw: [String]) -> [String] {
        var output: [String] = []
        for genre in raw {
            for mapped in map(genre) where !output.contains(mapped) {
                output.append(mapped)
            }
        }
        return output
    }

    static func map(_ raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if canonical.contains(trimmed) { return [trimmed] }
        if trimmed == sciFiFantasyComposite || trimmed == actionAdventureComposite {
            return [trimmed]
        }

        let lower = trimmed.lowercased()

        // Preserve TMDB TV composite genres verbatim so Fantasy series (e.g. Harry Potter) are never forced to "Sci-Fi".
        if lower.contains("sci-fi & fantasy")
            || lower.contains("science-fiction & fantasy")
            || lower.contains("science fiction & fantasy")
            || (lower.contains("sci-fi") && lower.contains("fantasy")) {
            return [sciFiFantasyComposite]
        }
        if lower.contains("action & adventure") || lower.contains("action & abenteuer") {
            return [actionAdventureComposite]
        }

        var results: [String] = []
        var matchedPhrase = false

        for (phrase, mapped) in phraseRules where lower.contains(phrase) {
            matchedPhrase = true
            if !mapped.isEmpty && !results.contains(mapped) {
                results.append(mapped)
            }
        }

        let tokens = lower
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty }
        for token in tokens {
            if let mapped = tokenRules[token], !results.contains(mapped) {
                results.append(mapped)
            }
        }

        if results.isEmpty && !matchedPhrase {
            return [trimmed]
        }
        return results
    }

    /// Resolves TMDB TV composite genre "Sci-Fi & Fantasy" into "Fantasy" or "Sci-Fi" using strict whole-word boundary matching.
    static func disambiguateCompositeGenres(
        _ genres: [String],
        title: String,
        originalTitle: String,
        overview: String
    ) -> [String] {
        let normalized = normalize(genres)
        guard normalized.contains(sciFiFantasyComposite) else {
            return normalized
        }

        let corpus = "\(title) \(originalTitle) \(overview)".lowercased()
        let words = Set(
            corpus
                .components(separatedBy: CharacterSet.letters.inverted)
                .filter { !$0.isEmpty }
        )
        let nsRange = NSRange(corpus.startIndex..<corpus.endIndex, in: corpus)

        var fantasyScore = words.intersection(fantasyWordCues).count
        for regex in fantasyPhraseRegexes where regex.firstMatch(in: corpus, options: [], range: nsRange) != nil {
            fantasyScore += 2
        }

        var sciFiScore = words.intersection(sciFiWordCues).count
        for regex in sciFiPhraseRegexes where regex.firstMatch(in: corpus, options: [], range: nsRange) != nil {
            sciFiScore += 2
        }

        let replacement: String
        if normalized.contains("Fantasy") && !normalized.contains("Sci-Fi") {
            replacement = "Fantasy"
        } else if fantasyScore > sciFiScore && fantasyScore > 0 {
            replacement = "Fantasy"
        } else if sciFiScore > fantasyScore && sciFiScore > 0 {
            replacement = "Sci-Fi"
        } else {
            return normalized
        }

        var output: [String] = []
        for g in normalized {
            let value = (g == sciFiFantasyComposite) ? replacement : g
            if !output.contains(value) {
                output.append(value)
            }
        }
        return output
    }
}
