import Foundation

/// Maps TMDB genre names (German & English, movie & TV variants) to broad, filterable buckets.
enum GenreCatalog {
    static let canonical: [String] = [
        "Action", "Abenteuer", "Sci-Fi", "Fantasy", "Drama", "Komödie",
        "Thriller", "Horror", "Krimi", "Mystery", "Romantik", "Animation",
        "Dokumentation", "Familie", "Historie", "Krieg", "Western", "Musik"
    ]

    private static let phraseRules: [(String, String)] = [
        ("science fiction", "Sci-Fi"),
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
        "thriller": "Thriller",
        "horror": "Horror",
        "krimi": "Krimi",
        "crime": "Krimi",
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

        let lower = trimmed.lowercased()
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
            // Unknown genre (e.g. "Reality", "Talk") – keep as-is
            return [trimmed]
        }
        return results
    }
}
