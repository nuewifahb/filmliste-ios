import Foundation

// MARK: - Structured Technical Badge
public struct SpecBadge: Hashable, Sendable, Identifiable {
    public enum Category: String, Sendable, Hashable {
        case resolution
        case source
        case hdr
        case video
        case audio
        case edition
        case language
        case pack
    }

    public var id: String { "\(category.rawValue)-\(label)" }
    public let label: String
    public let category: Category

    public init(label: String, category: Category) {
        self.label = label
        self.category = category
    }
}

// MARK: - Parsed Release Technical Metadata
public struct ReleaseSpecs: Hashable, Sendable {
    public let resolution: String?
    public let source: String?
    public let videoCodec: String?
    public let dynamicRange: [String]
    public let audio: [String]
    public let edition: [String]
    public let languages: [String]
    public let seasonPackLabel: String?
    public let badges: [SpecBadge]
    public let qualityScore: Int

    public init(
        resolution: String? = nil,
        source: String? = nil,
        videoCodec: String? = nil,
        dynamicRange: [String] = [],
        audio: [String] = [],
        edition: [String] = [],
        languages: [String] = [],
        seasonPackLabel: String? = nil,
        badges: [SpecBadge] = [],
        qualityScore: Int = 0
    ) {
        self.resolution = resolution
        self.source = source
        self.videoCodec = videoCodec
        self.dynamicRange = dynamicRange
        self.audio = audio
        self.edition = edition
        self.languages = languages
        self.seasonPackLabel = seasonPackLabel
        self.badges = badges
        self.qualityScore = qualityScore
    }
}

// MARK: - Release Name Parser
public enum ReleaseNameParser {
    public static func parse(_ rawTitle: String) -> ReleaseSpecs {
        let normalized = rawTitle
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "[", with: " ")
            .replacingOccurrences(of: "]", with: " ")
            .replacingOccurrences(of: "(", with: " ")
            .replacingOccurrences(of: ")", with: " ")

        let lower = normalized.lowercased()
        let tokens = tokenize(lower)

        let resolution = detectResolution(lower: lower, tokens: tokens)
        let source = detectSource(lower: lower, tokens: tokens)
        let videoCodec = detectVideoCodec(lower: lower, tokens: tokens)
        let dynamicRange = detectDynamicRange(lower: lower, tokens: tokens)
        let audio = detectAudio(lower: lower, tokens: tokens)
        let edition = detectEditions(lower: lower, tokens: tokens)
        let languages = detectLanguages(raw: rawTitle, lower: lower, tokens: tokens)
        let seasonPackLabel = detectSeasonPack(raw: normalized, lower: lower, tokens: tokens)

        var badges: [SpecBadge] = []
        if let seasonPackLabel {
            badges.append(SpecBadge(label: seasonPackLabel, category: .pack))
        }
        if let resolution {
            badges.append(SpecBadge(label: resolution, category: .resolution))
        }
        if let source {
            badges.append(SpecBadge(label: source, category: .source))
        }
        for hdr in dynamicRange {
            badges.append(SpecBadge(label: hdr, category: .hdr))
        }
        if let videoCodec {
            badges.append(SpecBadge(label: videoCodec, category: .video))
        }
        for audioTrack in audio {
            badges.append(SpecBadge(label: audioTrack, category: .audio))
        }
        for ed in edition {
            badges.append(SpecBadge(label: ed, category: .edition))
        }
        for lang in languages {
            badges.append(SpecBadge(label: lang, category: .language))
        }

        let score = computeQualityScore(
            resolution: resolution,
            source: source,
            videoCodec: videoCodec,
            dynamicRange: dynamicRange,
            audio: audio,
            edition: edition,
            languages: languages,
            seasonPackLabel: seasonPackLabel
        )

        return ReleaseSpecs(
            resolution: resolution,
            source: source,
            videoCodec: videoCodec,
            dynamicRange: dynamicRange,
            audio: audio,
            edition: edition,
            languages: languages,
            seasonPackLabel: seasonPackLabel,
            badges: badges,
            qualityScore: score
        )
    }

    // MARK: - Tokenization Helpers
    private static func tokenize(_ lower: String) -> Set<String> {
        let splitChars = CharacterSet(charactersIn: " .-+/,;|:")
        let parts = lower.components(separatedBy: splitChars).filter { !$0.isEmpty }
        return Set(parts)
    }

    private static func matchesRegex(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: - Resolution
    private static func detectResolution(lower: String, tokens: Set<String>) -> String? {
        if tokens.contains("2160p") || tokens.contains("4k") || tokens.contains("uhd")
            || lower.contains("2160p") || matchesRegex(#"\b(4k|uhd)\b"#, in: lower) {
            return "4K UHD"
        }
        if tokens.contains("1080p") || tokens.contains("1080i") || lower.contains("1080p") {
            return "1080p"
        }
        if tokens.contains("720p") || lower.contains("720p") {
            return "720p"
        }
        if tokens.contains("480p") || tokens.contains("576p") || lower.contains("480p") {
            return "480p"
        }
        return nil
    }

    // MARK: - Source
    private static func detectSource(lower: String, tokens: Set<String>) -> String? {
        if tokens.contains("remux") || lower.contains("bdremux") || lower.contains("uhd.remux") || lower.contains("uhd remux") {
            return "BluRay Remux"
        }
        if matchesRegex(#"\bweb[-. ]?dl\b"#, in: lower) || tokens.contains("webdl") {
            return "WEB-DL"
        }
        if matchesRegex(#"\bweb[-. ]?rip\b"#, in: lower) || tokens.contains("webrip") {
            return "WEBRip"
        }
        if tokens.contains("bdrip") || tokens.contains("brrip") {
            return "BDRip"
        }
        if matchesRegex(#"\bblu[-. ]?ray\b"#, in: lower) || tokens.contains("bluray") || tokens.contains("uhdbluray") || tokens.contains("bdmv") {
            return "BluRay"
        }
        if tokens.contains("web") {
            return "WEB-DL"
        }
        if tokens.contains("hdtv") || tokens.contains("pdtv") {
            return "HDTV"
        }
        return nil
    }

    // MARK: - Video Codec
    private static func detectVideoCodec(lower: String, tokens: Set<String>) -> String? {
        if tokens.contains("av1") {
            return "AV1"
        }
        if tokens.contains("hevc") || tokens.contains("x265") || tokens.contains("h265")
            || matchesRegex(#"\bh[. ]?265\b"#, in: lower) {
            return "HEVC / x265"
        }
        if tokens.contains("x264") || tokens.contains("h264") || tokens.contains("avc")
            || matchesRegex(#"\bh[. ]?264\b"#, in: lower) {
            return "x264 / AVC"
        }
        return nil
    }

    // MARK: - Dynamic Range
    private static func detectDynamicRange(lower: String, tokens: Set<String>) -> [String] {
        var result: [String] = []
        let hasDolbyVision = tokens.contains("dovi")
            || tokens.contains("dv")
            || matchesRegex(#"\bdolby[. -]?vision\b"#, in: lower)
        if hasDolbyVision {
            result.append("Dolby Vision")
        }

        let hasHDR10Plus = lower.contains("hdr10+")
            || lower.contains("hdr10plus")
            || matchesRegex(#"\bhdr10\+"#, in: lower)
        if hasHDR10Plus {
            result.append("HDR10+")
        } else if tokens.contains("hdr10") || tokens.contains("hdr") || matchesRegex(#"\bhdr10\b"#, in: lower) {
            result.append("HDR10")
        }
        return result
    }

    // MARK: - Audio & Channels
    private static func detectAudio(lower: String, tokens: Set<String>) -> [String] {
        var result: [String] = []

        let has71 = matchesRegex(#"(?:^|[^0-9])7[. ]1(?:[^0-9]|$)"#, in: lower)
        let has51 = matchesRegex(#"(?:^|[^0-9])5[. ]1(?:[^0-9]|$)"#, in: lower)
        let has20 = matchesRegex(#"(?:^|[^0-9])2[. ]0(?:[^0-9]|$)"#, in: lower)
        let channelSuffix: String? = has71 ? "7.1" : (has51 ? "5.1" : (has20 ? "2.0" : nil))

        let hasAtmos = tokens.contains("atmos")
        let hasTrueHD = tokens.contains("truehd") || matchesRegex(#"\btrue[-. ]?hd\b"#, in: lower)
        let hasDTSHDMA = matchesRegex(#"\bdts[-. ]?hd(?:[-. ]?ma)?\b"#, in: lower) || tokens.contains("dtshd")
        let hasDTSX = matchesRegex(#"\bdts[-. ]?x\b"#, in: lower)
        let hasLPCM = tokens.contains("lpcm") || tokens.contains("pcm") || matchesRegex(#"\bl?pcm(?:\s|\.|-)?\d"#, in: lower)
        let hasDDP = tokens.contains("ddp") || tokens.contains("eac3") || tokens.contains("dd+")
            || matchesRegex(#"\b(ddp\d|eac-?3|dd\+)"#, in: lower)
        let hasAC3 = tokens.contains("ac3") || tokens.contains("dd") || matchesRegex(#"\bdd\s*[52][. ]?[10]\b"#, in: lower)
        let hasDTS = tokens.contains("dts") && !hasDTSHDMA && !hasDTSX
        let hasFLAC = tokens.contains("flac")
        let hasAAC = tokens.contains("aac") || matchesRegex(#"\baac\s*[25][. ]?[01]\b"#, in: lower)
        let hasOpus = tokens.contains("opus")

        var channelConsumed = false
        func attachChannel(to codec: String) -> String {
            if !channelConsumed, let ch = channelSuffix {
                channelConsumed = true
                return "\(codec) \(ch)"
            }
            return codec
        }

        if hasTrueHD && hasAtmos {
            result.append(attachChannel(to: "TrueHD Atmos"))
        } else {
            if hasTrueHD {
                result.append(attachChannel(to: "TrueHD"))
            }
            if hasAtmos && !hasDDP {
                result.append("Atmos")
            }
        }

        if hasDTSX {
            result.append(attachChannel(to: "DTS:X"))
        } else if hasDTSHDMA {
            result.append(attachChannel(to: "DTS-HD MA"))
        } else if hasDTS {
            result.append(attachChannel(to: "DTS"))
        }

        if hasLPCM {
            result.append(attachChannel(to: "LPCM"))
        }

        if hasDDP && hasAtmos {
            result.append(attachChannel(to: "DDP Atmos"))
        } else if hasDDP {
            result.append(attachChannel(to: "DDP"))
        } else if hasAC3 {
            result.append(attachChannel(to: "AC3"))
        }

        if hasFLAC {
            result.append(attachChannel(to: "FLAC"))
        }
        if hasOpus {
            result.append(attachChannel(to: "Opus"))
        }
        if hasAAC {
            result.append(attachChannel(to: "AAC"))
        }

        // Only emit bare channel tag when NO codec matched at all
        if !channelConsumed, result.isEmpty, let ch = channelSuffix {
            result.append(ch)
        }

        return result
    }

    // MARK: - Editions
    private static func detectEditions(lower: String, tokens: Set<String>) -> [String] {
        var result: [String] = []
        if matchesRegex(#"\bextended(?:\s+|\.)?(?:cut|edition)?\b"#, in: lower) {
            result.append("Extended Cut")
        }
        if matchesRegex(#"\bdirector'?s?[ .-]?(?:cut|edition)\b"#, in: lower) || tokens.contains("dc") {
            result.append("Director's Cut")
        }
        if tokens.contains("imax") {
            result.append("IMAX")
        }
        if matchesRegex(#"\bopen[ .-]?matte\b"#, in: lower) {
            result.append("Open Matte")
        }
        if tokens.contains("remastered") || tokens.contains("4kremastered") {
            result.append("Remastered")
        }
        if tokens.contains("uncut") || tokens.contains("unrated") {
            result.append("Uncut")
        }
        return result
    }

    // MARK: - Languages
    private static func detectLanguages(raw: String, lower: String, tokens: Set<String>) -> [String] {
        var result: [String] = []
        if tokens.contains("multi")
            || tokens.contains("dual")
            || lower.contains("multi audio")
            || lower.contains("dual audio")
            || lower.contains("multi subs")
            || matchesRegex(#"\bdual[ .-]?audio\b"#, in: lower) {
            result.append("MULTI")
        }
        if tokens.contains("german")
            || tokens.contains("ger")
            || tokens.contains("deutsch")
            || raw.contains("🇩🇪")
            || raw.contains("🇨🇭")
            || raw.contains("🇦🇹")
            || matchesRegex(#"\bger(?:man)?\b"#, in: lower) {
            result.append("DE")
        }
        if tokens.contains("english")
            || tokens.contains("eng")
            || raw.contains("🇬🇧")
            || raw.contains("🇺🇸") {
            result.append("EN")
        }
        return result
    }

    // MARK: - TV Season Pack Label
    private static func detectSeasonPack(raw: String, lower: String, tokens: Set<String>) -> String? {
        // Multi-season range like S01-S05, S01-05, Season 1-5
        if let rangeMatch = firstCaptureGroups(
            pattern: #"\bS(\d{1,2})\s*[-–~]\s*S?(\d{1,2})\b"#,
            in: raw
        ), rangeMatch.count == 2,
           let s1 = Int(rangeMatch[0]), let s2 = Int(rangeMatch[1]), s2 > s1 {
            return String(format: "S%02d–S%02d", s1, s2)
        }

        if let seasonRange = firstCaptureGroups(
            pattern: #"\b(?:Season|Staffel)s?\s*(\d{1,2})\s*[-–~]\s*(\d{1,2})\b"#,
            in: raw
        ), seasonRange.count == 2,
           let s1 = Int(seasonRange[0]), let s2 = Int(seasonRange[1]), s2 > s1 {
            return String(format: "S%02d–S%02d", s1, s2)
        }

        // Complete series pack without single episode marker
        let hasEpisodeTag = matchesRegex(#"\bS\d{1,2}E\d{1,3}\b"#, in: raw)
        if !hasEpisodeTag && (tokens.contains("complete") || tokens.contains("komplett")
            || matchesRegex(#"\bcomplete[ .-]?series\b"#, in: lower)) {
            if let singleSeason = firstCaptureGroups(pattern: #"\bS(\d{1,2})\b"#, in: raw),
               let s = singleSeason.first.flatMap({ Int($0) }) {
                return String(format: "S%02d", s)
            }
            return "Komplett"
        }

        // Single season pack (S01 / Season 1 / Staffel 1 without E01)
        if !hasEpisodeTag {
            if let single = firstCaptureGroups(pattern: #"\bS(\d{1,2})\b"#, in: raw),
               let s = single.first.flatMap({ Int($0) }), s > 0 {
                return String(format: "S%02d", s)
            }
            if let wordSeason = firstCaptureGroups(pattern: #"\b(?:Season|Staffel)\s*(\d{1,2})\b"#, in: raw),
               let s = wordSeason.first.flatMap({ Int($0) }), s > 0 {
                return String(format: "S%02d", s)
            }
        }

        return nil
    }

    private static func firstCaptureGroups(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: nsRange),
              match.numberOfRanges > 1 else {
            return nil
        }
        var groups: [String] = []
        for idx in 1..<match.numberOfRanges {
            let groupRange = match.range(at: idx)
            guard let swiftRange = Range(groupRange, in: text) else { continue }
            groups.append(String(text[swiftRange]))
        }
        return groups
    }

    // MARK: - Quality Score
    private static func computeQualityScore(
        resolution: String?,
        source: String?,
        videoCodec: String?,
        dynamicRange: [String],
        audio: [String],
        edition: [String],
        languages: [String],
        seasonPackLabel: String?
    ) -> Int {
        var score = 0

        switch resolution {
        case "4K UHD": score += 400
        case "1080p": score += 300
        case "720p": score += 180
        case "480p": score += 80
        default: score += 120
        }

        switch source {
        case "BluRay Remux": score += 140
        case "BluRay": score += 105
        case "WEB-DL": score += 85
        case "WEBRip": score += 65
        case "BDRip": score += 55
        case "HDTV": score += 35
        default: break
        }

        if dynamicRange.contains("Dolby Vision") { score += 45 }
        if dynamicRange.contains("HDR10+") { score += 35 }
        else if dynamicRange.contains("HDR10") { score += 25 }

        switch videoCodec {
        case "HEVC / x265": score += 30
        case "AV1": score += 32
        case "x264 / AVC": score += 12
        default: break
        }

        let audioJoined = audio.joined(separator: " ")
        if audioJoined.contains("TrueHD Atmos") {
            score += 45
        } else {
            if audioJoined.contains("TrueHD") || audioJoined.contains("DTS-HD MA") || audioJoined.contains("DTS:X") || audioJoined.contains("LPCM") {
                score += 32
            }
            if audioJoined.contains("Atmos") {
                score += 22
            }
        }
        if audioJoined.contains("DDP") || audioJoined.contains("EAC3") {
            score += 15
        } else if audioJoined.contains("DTS") || audioJoined.contains("FLAC") {
            score += 14
        }
        if audioJoined.contains("7.1") {
            score += 8
        } else if audioJoined.contains("5.1") {
            score += 4
        }

        if edition.contains("IMAX") { score += 10 }
        if edition.contains("Director's Cut") || edition.contains("Extended Cut") || edition.contains("Remastered") {
            score += 6
        }
        if languages.contains("DE") || languages.contains("MULTI") {
            score += 12
        }
        if let seasonPackLabel {
            score += (seasonPackLabel == "Komplett" || seasonPackLabel.contains("–")) ? 25 : 15
        }

        return score
    }
}
