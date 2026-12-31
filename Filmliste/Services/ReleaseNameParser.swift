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

// MARK: - Thread-Safe Memoization Box
private final class ReleaseSpecsBox: NSObject {
    let specs: ReleaseSpecs
    init(_ specs: ReleaseSpecs) {
        self.specs = specs
    }
}

private final class SendableReleaseSpecsCache: @unchecked Sendable {
    let storage: NSCache<NSString, ReleaseSpecsBox> = {
        let cache = NSCache<NSString, ReleaseSpecsBox>()
        cache.countLimit = 1024
        return cache
    }()
}

// MARK: - Release Name Parser (Precompiled Regexes + NSCache Memoization)
public enum ReleaseNameParser {
    private static let memoCache = SendableReleaseSpecsCache()
    private static let tokenSplitSet = CharacterSet(charactersIn: " .-+/,;|:")
    private static let stremioStatsMarkers: [String] = ["👤", "💾", "⚙️", "⚙", "📦", "🌱", "👥", "🔗", "🔎"]

    // MARK: Pre-Compiled Static NSRegularExpression Constants
    private static let regex4KUHD = compile(#"\b(?:4k|uhd)\b"#)
    private static let regexWebDL = compile(#"\bweb[-. ]?dl\b"#)
    private static let regexWebRip = compile(#"\bweb[-. ]?rip\b"#)
    private static let regexBluRay = compile(#"\bblu[-. ]?ray\b"#)
    /// Matches `WEB` ONLY in release-source context (e.g. `AMZN.WEB`, `NF.WEB`, `WEB.H264`, `WEB.x265`), NEVER bare title word `"Web"` (*Madame Web*).
    private static let regexContextualWeb = compile(
        #"\b(?:(?:amzn|nf|atvp|dsnp|hmax|max|pcok|pmtp|stan|crav|hulu|it|bcore|mubi)[. -]+web|web[. -]+(?:h\.?26[45]|x26[45]|hevc|avc|av1|ddp|eac-?3|aac|ac-?3|2160p|1080p|720p|hdr|dv|dovi))\b"#
    )
    private static let regexH265 = compile(#"\bh[. ]?265\b"#)
    private static let regexH264 = compile(#"\bh[. ]?264\b"#)
    private static let regexDolbyVision = compile(#"\bdolby[. -]?vision\b"#)
    private static let regexHDR10Plus = compile(#"\bhdr10\+"#)
    private static let regexHDR10 = compile(#"\bhdr10\b"#)

    // Channel regexes with negative lookahead for storage units (`5.1 GB`, `7.1 GB`, `2.0 GB`)
    private static let regexChannel71 = compile(#"(?:^|[^0-9])7[. ]1(?![0-9]|\s*(?:gb|gib|mb|mib|tb|tib|kb|kib)\b)"#)
    private static let regexChannel51 = compile(#"(?:^|[^0-9])5[. ]1(?![0-9]|\s*(?:gb|gib|mb|mib|tb|tib|kb|kib)\b)"#)
    private static let regexChannel20 = compile(#"(?:^|[^0-9])2[. ]0(?![0-9]|\s*(?:gb|gib|mb|mib|tb|tib|kb|kib)\b)"#)

    private static let regexTrueHD = compile(#"\btrue[-. ]?hd\b"#)
    private static let regexDTSHD = compile(#"\bdts[-. ]?hd(?:[-. ]?ma)?\b"#)
    private static let regexDTSX = compile(#"\bdts[-. ]?x\b"#)
    private static let regexLPCM = compile(#"\bl?pcm(?:\s|\.|-)?\d"#)
    private static let regexDDP = compile(#"\b(?:ddp\d|eac-?3|dd\+)"#)
    private static let regexAC3 = compile(#"\b(?:ac-?3|dd[ .-]?(?:5[. ]?1|2[. ]?0|7[. ]?1))\b"#)
    private static let regexAAC = compile(#"\baac\s*[25][. ]?[01]\b"#)

    private static let regexExtendedCut = compile(#"\bextended(?:\s+|\.)?(?:cut|edition)\b"#)
    private static let regexDirectorsCut = compile(#"\bdirector'?s?[ .-]?(?:cut|edition)\b"#)
    private static let regexOpenMatte = compile(#"\bopen[ .-]?matte\b"#)

    private static let regexDualAudio = compile(#"\bdual[ .-]?audio\b"#)
    private static let regexGerman = compile(#"\bger(?:man)?\b"#)

    private static let regexSeasonRangeS = compile(#"\bS0*(\d{1,2})\s*[-–~]\s*S?0*(\d{1,2})\b"#)
    private static let regexSeasonRangeWord = compile(#"\b(?:Season|Staffel)s?\s*0*(\d{1,2})\s*[-–~]\s*0*(\d{1,2})\b"#)
    private static let regexEpisodeToken = compile(#"\b(?:S\d{1,2}\s*E\d{1,3}|\d{1,2}x\d{1,2}|E\d{1,3}|EP(?:ISODE)?\s*\d{1,3})\b"#)
    private static let regexCompleteSeries = compile(#"\bcomplete[ .-]?series\b"#)
    private static let regexSingleSeasonS = compile(#"\bS0*(\d{1,2})\b"#)
    private static let regexSingleSeasonWord = compile(#"\b(?:Season|Staffel)\s*0*(\d{1,2})\b"#)

    private static func compile(_ pattern: String) -> NSRegularExpression {
        // Guaranteed valid static patterns
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    public static func parse(_ rawTitle: String) -> ReleaseSpecs {
        let cacheKey = rawTitle as NSString
        if let cached = memoCache.storage.object(forKey: cacheKey) {
            return cached.specs
        }

        // Strip Stremio stats segments (👤 seeders / 💾 file size / ⚙️ tracker) before parsing specs
        let cleanedInput = stripMetadataStatsSegments(from: rawTitle)
        let normalized = cleanedInput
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

        let specs = ReleaseSpecs(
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

        memoCache.storage.setObject(ReleaseSpecsBox(specs), forKey: cacheKey)
        return specs
    }

    // MARK: - TV Episode & Season Pack Filter Helpers (Used by MagnetLinkSectionView)
    public static func containsEpisodeToken(in text: String) -> Bool {
        matches(regexEpisodeToken, in: text)
    }

    public static func matchesTargetSeason(_ targetSeason: Int, in text: String) -> Bool {
        guard targetSeason > 0 else { return false }

        // 1. Check multi-season ranges like S01-S05, S01–S05, Season 1-5
        for rangeRegex in [regexSeasonRangeS, regexSeasonRangeWord] {
            for groups in allCaptureGroups(of: rangeRegex, in: text) where groups.count == 2 {
                if let s1 = Int(groups[0]), let s2 = Int(groups[1]), s2 >= s1 {
                    if targetSeason >= s1 && targetSeason <= s2 {
                        return true
                    }
                }
            }
        }

        // 2. Check exact single season numbers with strict word boundaries (Season 1 != Season 10)
        for groups in allCaptureGroups(of: regexSingleSeasonS, in: text) {
            if let s = groups.first.flatMap({ Int($0) }), s == targetSeason {
                return true
            }
        }
        for groups in allCaptureGroups(of: regexSingleSeasonWord, in: text) {
            if let s = groups.first.flatMap({ Int($0) }), s == targetSeason {
                return true
            }
        }

        return false
    }

    // MARK: - Pre-Cleaning & Regex Helpers
    private static func stripMetadataStatsSegments(from input: String) -> String {
        let lines = input.components(separatedBy: .newlines)
        var kept: [String] = []
        kept.reserveCapacity(lines.count)

        for line in lines {
            var earliestCut: String.Index?
            for marker in stremioStatsMarkers {
                if let range = line.range(of: marker) {
                    if let current = earliestCut {
                        if range.lowerBound < current {
                            earliestCut = range.lowerBound
                        }
                    } else {
                        earliestCut = range.lowerBound
                    }
                }
            }
            if let cut = earliestCut {
                let prefix = String(line[..<cut]).trimmingCharacters(in: .whitespaces)
                if !prefix.isEmpty {
                    kept.append(prefix)
                }
            } else {
                kept.append(line)
            }
        }
        return kept.joined(separator: " ")
    }

    private static func tokenize(_ lower: String) -> Set<String> {
        let parts = lower.components(separatedBy: tokenSplitSet).filter { !$0.isEmpty }
        return Set(parts)
    }

    private static func matches(_ regex: NSRegularExpression, in text: String) -> Bool {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, options: [], range: nsRange) != nil
    }

    private static func firstCaptureGroups(of regex: NSRegularExpression, in text: String) -> [String]? {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: nsRange),
              match.numberOfRanges > 1 else {
            return nil
        }
        var groups: [String] = []
        groups.reserveCapacity(match.numberOfRanges - 1)
        for idx in 1..<match.numberOfRanges {
            let groupRange = match.range(at: idx)
            guard groupRange.location != NSNotFound,
                  let swiftRange = Range(groupRange, in: text) else { continue }
            groups.append(String(text[swiftRange]))
        }
        return groups
    }

    private static func allCaptureGroups(of regex: NSRegularExpression, in text: String) -> [[String]] {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, options: [], range: nsRange)
        guard !matches.isEmpty else { return [] }

        var output: [[String]] = []
        output.reserveCapacity(matches.count)
        for match in matches where match.numberOfRanges > 1 {
            var groups: [String] = []
            for idx in 1..<match.numberOfRanges {
                let groupRange = match.range(at: idx)
                guard groupRange.location != NSNotFound,
                      let swiftRange = Range(groupRange, in: text) else { continue }
                groups.append(String(text[swiftRange]))
            }
            if !groups.isEmpty {
                output.append(groups)
            }
        }
        return output
    }

    // MARK: - Resolution
    private static func detectResolution(lower: String, tokens: Set<String>) -> String? {
        if tokens.contains("2160p") || tokens.contains("4k") || tokens.contains("uhd")
            || lower.contains("2160p") || matches(regex4KUHD, in: lower) {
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
        if matches(regexWebDL, in: lower) || tokens.contains("webdl") {
            return "WEB-DL"
        }
        if matches(regexWebRip, in: lower) || tokens.contains("webrip") {
            return "WEBRip"
        }
        if tokens.contains("bdrip") || tokens.contains("brrip") {
            return "BDRip"
        }
        if matches(regexBluRay, in: lower) || tokens.contains("bluray") || tokens.contains("uhdbluray") || tokens.contains("bdmv") {
            return "BluRay"
        }
        if matches(regexContextualWeb, in: lower) {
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
            || matches(regexH265, in: lower) {
            return "HEVC / x265"
        }
        if tokens.contains("x264") || tokens.contains("h264") || tokens.contains("avc")
            || matches(regexH264, in: lower) {
            return "x264 / AVC"
        }
        return nil
    }

    // MARK: - Dynamic Range
    private static func detectDynamicRange(lower: String, tokens: Set<String>) -> [String] {
        var result: [String] = []
        let hasDolbyVision = tokens.contains("dovi")
            || tokens.contains("dv")
            || matches(regexDolbyVision, in: lower)
        if hasDolbyVision {
            result.append("Dolby Vision")
        }

        let hasHDR10Plus = lower.contains("hdr10+")
            || lower.contains("hdr10plus")
            || matches(regexHDR10Plus, in: lower)
        if hasHDR10Plus {
            result.append("HDR10+")
        } else if tokens.contains("hdr10") || tokens.contains("hdr") || matches(regexHDR10, in: lower) {
            result.append("HDR10")
        }
        return result
    }

    // MARK: - Audio & Channels
    private static func detectAudio(lower: String, tokens: Set<String>) -> [String] {
        var result: [String] = []

        let has71 = matches(regexChannel71, in: lower)
        let has51 = matches(regexChannel51, in: lower)
        let has20 = matches(regexChannel20, in: lower)
        let channelSuffix: String? = has71 ? "7.1" : (has51 ? "5.1" : (has20 ? "2.0" : nil))

        let hasAtmos = tokens.contains("atmos")
        let hasTrueHD = tokens.contains("truehd") || matches(regexTrueHD, in: lower)
        let hasDTSHDMA = matches(regexDTSHD, in: lower) || tokens.contains("dtshd")
        let hasDTSX = matches(regexDTSX, in: lower)
        let hasLPCM = tokens.contains("lpcm") || tokens.contains("pcm") || matches(regexLPCM, in: lower)
        let hasDDP = tokens.contains("ddp") || tokens.contains("eac3") || tokens.contains("dd+")
            || matches(regexDDP, in: lower)
        let hasAC3 = tokens.contains("ac3") || matches(regexAC3, in: lower)
        let hasDTS = tokens.contains("dts") && !hasDTSHDMA && !hasDTSX
        let hasFLAC = tokens.contains("flac")
        let hasAAC = tokens.contains("aac") || matches(regexAAC, in: lower)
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

        // Only emit bare channel tag when NO codec matched at all (already protected against `5.1 GB` / `7.1 GB`)
        if !channelConsumed, result.isEmpty, let ch = channelSuffix {
            result.append(ch)
        }

        return result
    }

    // MARK: - Editions
    private static func detectEditions(lower: String, tokens: Set<String>) -> [String] {
        var result: [String] = []
        if matches(regexExtendedCut, in: lower) {
            result.append("Extended Cut")
        }
        if matches(regexDirectorsCut, in: lower) {
            result.append("Director's Cut")
        }
        if tokens.contains("imax") {
            result.append("IMAX")
        }
        if matches(regexOpenMatte, in: lower) {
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
            || matches(regexDualAudio, in: lower) {
            result.append("MULTI")
        }
        if tokens.contains("german")
            || tokens.contains("ger")
            || tokens.contains("deutsch")
            || raw.contains("🇩🇪")
            || raw.contains("🇨🇭")
            || raw.contains("🇦🇹")
            || matches(regexGerman, in: lower) {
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
        if let rangeMatch = firstCaptureGroups(of: regexSeasonRangeS, in: raw),
           rangeMatch.count == 2,
           let s1 = Int(rangeMatch[0]), let s2 = Int(rangeMatch[1]), s2 > s1 {
            return String(format: "S%02d–S%02d", s1, s2)
        }

        if let seasonRange = firstCaptureGroups(of: regexSeasonRangeWord, in: raw),
           seasonRange.count == 2,
           let s1 = Int(seasonRange[0]), let s2 = Int(seasonRange[1]), s2 > s1 {
            return String(format: "S%02d–S%02d", s1, s2)
        }

        let hasEpisodeTag = matches(regexEpisodeToken, in: raw)
        if !hasEpisodeTag && (tokens.contains("complete") || tokens.contains("komplett")
            || matches(regexCompleteSeries, in: lower)) {
            if let singleSeason = firstCaptureGroups(of: regexSingleSeasonS, in: raw),
               let s = singleSeason.first.flatMap({ Int($0) }), s > 0 {
                return String(format: "S%02d", s)
            }
            return "Komplett"
        }

        // Single season pack (S01 / Season 1 / Staffel 1 without episode token)
        if !hasEpisodeTag {
            if let single = firstCaptureGroups(of: regexSingleSeasonS, in: raw),
               let s = single.first.flatMap({ Int($0) }), s > 0 {
                return String(format: "S%02d", s)
            }
            if let wordSeason = firstCaptureGroups(of: regexSingleSeasonWord, in: raw),
               let s = wordSeason.first.flatMap({ Int($0) }), s > 0 {
                return String(format: "S%02d", s)
            }
        }

        return nil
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
