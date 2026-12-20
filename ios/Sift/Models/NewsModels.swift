import Foundation
import SwiftUI

enum BiasBucket: String, Codable, Hashable {
    case left
    case center
    case right

    var label: String {
        switch self {
        case .left: return "Left"
        case .center: return "Center"
        case .right: return "Right"
        }
    }

    var color: Color {
        switch self {
        case .left: return EditorialTheme.biasLeft
        case .center: return EditorialTheme.biasCenter
        case .right: return EditorialTheme.biasRight
        }
    }
}

enum BiasRating: String, Codable, Hashable, CaseIterable {
    case left
    case leanLeft = "lean_left"
    case center
    case leanRight = "lean_right"
    case right

    var bucket: BiasBucket {
        switch self {
        case .left, .leanLeft: return .left
        case .center: return .center
        case .leanRight, .right: return .right
        }
    }

    var label: String {
        let isFr = UserDefaults.standard.string(forKey: "sift.appLanguage") == "fr"
        switch self {
        case .left: return isFr ? "Gauche" : "Left"
        case .leanLeft: return isFr ? "Centre-gauche" : "Lean Left"
        case .center: return isFr ? "Centre" : "Center"
        case .leanRight: return isFr ? "Centre-droit" : "Lean Right"
        case .right: return isFr ? "Droite" : "Right"
        }
    }

    var shortCode: String {
        let isFr = UserDefaults.standard.string(forKey: "sift.appLanguage") == "fr"
        switch self {
        case .left: return isFr ? "G" : "L"
        case .leanLeft: return isFr ? "G−" : "L−"
        case .center: return "C"
        case .leanRight: return isFr ? "D−" : "R−"
        case .right: return isFr ? "D" : "R"
        }
    }

    var color: Color {
        bucket.color
    }
}

enum FactualityRating: String, Codable, Hashable {
    case high
    case mostlyFactual = "mostly_factual"
    case mixed

    var label: String {
        let isFr = UserDefaults.standard.string(forKey: "sift.appLanguage") == "fr"
        switch self {
        case .high: return isFr ? "Haute fiabilité" : "High Factuality"
        case .mostlyFactual: return isFr ? "Plutôt factuel" : "Mostly Factual"
        case .mixed: return isFr ? "Fiabilité mixte" : "Mixed Factuality"
        }
    }
}

enum FeedFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case perspectives = "Perspectives"
    case world = "World"
    case business = "Business"
    case tech = "Tech"
    case france = "France"

    var id: String { rawValue }
}

enum NewsCategory: String, Codable, CaseIterable, Identifiable, Hashable {
    case world
    case business
    case tech
    case france

    var id: String { rawValue }

    var displayName: String {
        let isFr = UserDefaults.standard.string(forKey: "sift.appLanguage") == "fr"
        switch self {
        case .world: return isFr ? "Monde" : "World"
        case .business: return isFr ? "Éco" : "Business"
        case .tech: return "Tech"
        case .france: return "France"
        }
    }
}

struct SourceConfig: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let domain: String
    let rssUrl: String
    let category: String
    let region: String
    let bias: BiasRating
    let factuality: FactualityRating
    let ownership: String?
    let country: String?
    let access: String?

    var isPaywalledSource: Bool {
        access == "paywall" || access == "metered"
    }

    var summary: SourceSummary {
        SourceSummary(
            id: id,
            name: name,
            domain: domain,
            bias: bias,
            factuality: factuality,
            ownership: ownership,
            country: country,
            access: access
        )
    }
}

struct SourceSummary: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let domain: String
    let bias: BiasRating
    let factuality: FactualityRating
    let ownership: String?
    let country: String?
    let access: String?

    init(
        id: String,
        name: String,
        domain: String,
        bias: BiasRating,
        factuality: FactualityRating,
        ownership: String?,
        country: String? = nil,
        access: String? = nil
    ) {
        self.id = id
        self.name = name
        self.domain = domain
        self.bias = bias
        self.factuality = factuality
        self.ownership = ownership
        self.country = country
        self.access = access
    }

    var isPaywalledSource: Bool {
        access == "paywall" || access == "metered"
    }

    var countryFlag: String? {
        guard let country, !country.isEmpty else { return nil }
        return CountryFlagMapper.flag(for: country)
    }
}

struct ArticleItem: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let summary: String
    let url: String
    let publishedAt: String
    let imageUrl: String?
    let source: SourceSummary
    let isPaywalled: Bool?

    init(
        id: String,
        title: String,
        summary: String,
        url: String,
        publishedAt: String,
        imageUrl: String?,
        source: SourceSummary,
        isPaywalled: Bool? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.url = url
        self.publishedAt = publishedAt
        self.imageUrl = imageUrl
        self.source = source
        self.isPaywalled = isPaywalled
    }

    var effectivelyPaywalled: Bool {
        isPaywalled ?? (source.access == "paywall")
    }

    var parsedDate: Date {
        EditorialDateParser.parse(publishedAt) ?? .distantPast
    }

    var relativeTime: String {
        EditorialDateParser.relativeString(from: publishedAt)
    }

    var publishedDisplay: String {
        EditorialDateParser.publicationDateString(from: publishedAt)
    }
}

struct BiasBreakdown: Codable, Hashable {
    let leftCount: Int
    let centerCount: Int
    let rightCount: Int
    let leftShare: Double
    let centerShare: Double
    let rightShare: Double
    let totalSources: Int
    let isBlindspot: Bool
    let blindspotLabel: String?
}

struct PerspectiveSummary: Codable, Hashable {
    let neutralOverview: String
    let leftAngle: String?
    let centerAngle: String?
    let rightAngle: String?
}

struct VisionComparison: Codable, Hashable {
    let placedBias: BiasRating
    let placementReason: String?
    let keyDifference: String
    let leftVision: String?
    let centerVision: String?
    let rightVision: String?
    let isAIGenerated: Bool?

    init(
        placedBias: BiasRating,
        placementReason: String? = nil,
        keyDifference: String,
        leftVision: String?,
        centerVision: String?,
        rightVision: String?,
        isAIGenerated: Bool?
    ) {
        self.placedBias = placedBias
        self.placementReason = placementReason
        self.keyDifference = keyDifference
        self.leftVision = leftVision
        self.centerVision = centerVision
        self.rightVision = rightVision
        self.isAIGenerated = isAIGenerated
    }
}

struct TimelineMilestone: Codable, Hashable, Identifiable {
    var id: String { "\(dateLabel)|\(text.prefix(40))" }
    let dateLabel: String
    let text: String
    let outlet: String?
}

struct FramingItem: Codable, Hashable, Identifiable {
    var id: String { "\(sourceName)|\(quote.prefix(32))" }
    let sourceName: String
    let bias: BiasRating
    let country: String?
    let framingCue: String
    let quote: String
    let highlightedTerms: [String]
}

struct FramingComparison: Codable, Hashable {
    let overview: String
    let items: [FramingItem]
}

struct CountryPerspectiveItem: Codable, Hashable, Identifiable {
    var id: String { country }
    let country: String
    let flag: String
    let outlets: [String]
    let articleCount: Int
    let angleSummary: String
}

struct PrimarySourceItem: Codable, Hashable, Identifiable {
    var id: String { url }
    let title: String
    let kind: String
    let domain: String
    let url: String
    let isDirectLink: Bool
}

struct ArchiveSourceItem: Codable, Hashable {
    let t: String?
    let o: String?
    let b: String?
    let u: String?
}

struct ArchiveStoryItem: Codable, Identifiable, Hashable {
    var id: String { rawId ?? "\(title)|\(publishedAt)" }
    let rawId: String?
    let title: String
    let summary: String?
    let tldr: String?
    let publishedAt: String
    let category: String?
    let region: String?
    let outlet: String?
    let bias: String?
    let totalSources: Int?
    let leftShare: Double?
    let centerShare: Double?
    let rightShare: Double?
    let uneCount: Int?
    let url: String?
    let sources: [ArchiveSourceItem]?

    enum CodingKeys: String, CodingKey {
        case rawId = "id"
        case title, summary, tldr, publishedAt, category, region
        case outlet, bias, totalSources, leftShare, centerShare, rightShare
        case uneCount, url, sources
    }

    var parsedDate: Date {
        EditorialDateParser.parse(publishedAt) ?? .distantPast
    }

    var relativeTime: String {
        EditorialDateParser.relativeString(from: publishedAt)
    }

    func toStoryItem() -> StoryItem {
        let leadBias = BiasRating(rawValue: bias ?? "center") ?? .center
        let leadName = outlet ?? "Archive"
        let regionCode = region ?? "global"
        let mappedArticles: [ArticleItem] = (sources ?? []).enumerated().compactMap { idx, src in
            guard let srcURL = src.u, !srcURL.isEmpty else { return nil }
            let srcBias = BiasRating(rawValue: src.b ?? bias ?? "center") ?? leadBias
            return ArticleItem(
                id: "\(id)-src-\(idx)",
                title: src.t ?? title,
                summary: "",
                url: srcURL,
                publishedAt: publishedAt,
                imageUrl: nil,
                source: SourceSummary(
                    id: "arch-src-\(idx)",
                    name: src.o ?? leadName,
                    domain: "",
                    bias: srcBias,
                    factuality: .mostlyFactual,
                    ownership: nil,
                    country: regionCode == "fr" ? "France" : "US",
                    access: "free"
                ),
                isPaywalled: false
            )
        }
        let articles: [ArticleItem]
        if !mappedArticles.isEmpty {
            articles = mappedArticles
        } else if let url, !url.isEmpty {
            articles = [
                ArticleItem(
                    id: "\(id)-src-0",
                    title: title,
                    summary: summary ?? "",
                    url: url,
                    publishedAt: publishedAt,
                    imageUrl: nil,
                    source: SourceSummary(
                        id: "arch-src-0",
                        name: leadName,
                        domain: "",
                        bias: leadBias,
                        factuality: .mostlyFactual,
                        ownership: nil,
                        country: regionCode == "fr" ? "France" : "US",
                        access: "free"
                    ),
                    isPaywalled: false
                )
            ]
        } else {
            articles = []
        }

        let ls = leftShare ?? (leadBias.bucket == .left ? 100 : 0)
        let cs = centerShare ?? (leadBias.bucket == .center ? 100 : 0)
        let rs = rightShare ?? (leadBias.bucket == .right ? 100 : 0)
        let summaryText = (summary?.isEmpty == false ? summary! : (tldr ?? ""))
        let tldrArr = (tldr?.isEmpty == false) ? [tldr!] : nil

        return StoryItem(
            id: id,
            title: title,
            summary: summaryText,
            tldr: tldrArr,
            resume: summaryText.isEmpty ? nil : [summaryText],
            category: category ?? (regionCode == "fr" ? "france" : "world"),
            region: regionCode,
            publishedAt: publishedAt,
            imageUrl: nil,
            leadSource: SourceSummary(
                id: "archive-lead",
                name: leadName,
                domain: "",
                bias: leadBias,
                factuality: .mostlyFactual,
                ownership: nil,
                country: regionCode == "fr" ? "France" : "US",
                access: "free"
            ),
            articles: articles,
            biasBreakdown: BiasBreakdown(
                leftCount: 0,
                centerCount: 0,
                rightCount: 0,
                leftShare: ls,
                centerShare: cs,
                rightShare: rs,
                totalSources: totalSources ?? max(1, articles.count),
                isBlindspot: false,
                blindspotLabel: nil
            ),
            perspective: PerspectiveSummary(
                neutralOverview: tldr ?? summaryText,
                leftAngle: nil,
                centerAngle: nil,
                rightAngle: nil
            ),
            visionComparison: nil,
            timeline: nil,
            briefSourceName: leadName,
            briefIsFullText: true
        )
    }
}

enum ImageURLUpgrader {
    static func upgrade(_ raw: String?) -> String? {
        guard let raw else { return nil }
        var url = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard url.hasPrefix("https://") else { return nil }

        let lower = url.lowercased()
        let badTokens = ["1x1", "pixel", "tracker", "avatar", "favicon", "/150x", "/200x", "/240x", "thumbsmall", "moth"]
        if badTokens.contains(where: { lower.contains($0) }) && !lower.contains("ichef.bbci.co.uk") {
            return nil
        }

        if url.contains("%3F") || url.contains("%3D") {
            if let decoded = url.removingPercentEncoding, decoded.hasPrefix("https://") {
                url = decoded
            }
        }

        if url.contains("ichef.bbci.co.uk") {
            for size in ["/240/", "/320/", "/480/", "/640/", "/800/"] {
                url = url.replacingOccurrences(of: size, with: "/1024/")
            }
        }

        if url.contains("img.lemde.fr") {
            url = url.replacingOccurrences(
                of: #"/\d+/\d+/60/0/"#,
                with: "/1408/704/75/0/",
                options: .regularExpression
            )
            url = url.replacingOccurrences(of: "/644/322/", with: "/1408/704/")
        }

        url = url.replacingOccurrences(
            of: #"-\d{2,3}x\d{2,3}(\.(?:jpg|jpeg|png|webp))$"#,
            with: "$1",
            options: [.regularExpression, .caseInsensitive]
        )

        url = url.replacingOccurrences(
            of: #"([?&])w=\d{2,3}\b"#,
            with: "$1w=1200",
            options: .regularExpression
        )
        url = url.replacingOccurrences(
            of: #"([?&])width=\d{2,3}\b"#,
            with: "$1width=1200",
            options: .regularExpression
        )

        return url
    }
}

struct TranslatedVisionComparison: Codable, Hashable {
    let placementReason: String?
    let keyDifference: String?
    let leftVision: String?
    let centerVision: String?
    let rightVision: String?
}

struct StoryFrenchTranslation: Codable, Hashable {
    let title: String
    let summary: String?
    let tldr: [String]?
    let resume: [String]?
    let visionComparison: TranslatedVisionComparison?
    let engine: String?
}

struct StoryItem: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let summary: String
    let tldr: [String]?
    let resume: [String]?
    let category: String
    let region: String
    let publishedAt: String
    let imageUrl: String?
    let leadSource: SourceSummary
    let articles: [ArticleItem]
    let biasBreakdown: BiasBreakdown
    let perspective: PerspectiveSummary?
    let visionComparison: VisionComparison?
    let timeline: [TimelineMilestone]?
    let framingComparison: FramingComparison?
    let countryPerspectives: [CountryPerspectiveItem]?
    let primarySources: [PrimarySourceItem]?
    let isLiveSearch: Bool?
    let briefSourceName: String?
    let briefIsFullText: Bool?
    let freeArticleUrl: String?
    let freeArticleSourceName: String?
    let estimatedReadMinutes: Int?
    let crossRegionPairId: String?
    let fr: StoryFrenchTranslation?

    init(
        id: String,
        title: String,
        summary: String,
        tldr: [String]? = nil,
        resume: [String]?,
        category: String,
        region: String,
        publishedAt: String,
        imageUrl: String?,
        leadSource: SourceSummary,
        articles: [ArticleItem],
        biasBreakdown: BiasBreakdown,
        perspective: PerspectiveSummary?,
        visionComparison: VisionComparison?,
        timeline: [TimelineMilestone]?,
        framingComparison: FramingComparison? = nil,
        countryPerspectives: [CountryPerspectiveItem]? = nil,
        primarySources: [PrimarySourceItem]? = nil,
        isLiveSearch: Bool? = nil,
        briefSourceName: String? = nil,
        briefIsFullText: Bool? = nil,
        freeArticleUrl: String? = nil,
        freeArticleSourceName: String? = nil,
        estimatedReadMinutes: Int? = nil,
        crossRegionPairId: String? = nil,
        fr: StoryFrenchTranslation? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.tldr = tldr
        self.resume = resume
        self.category = category
        self.region = region
        self.publishedAt = publishedAt
        self.imageUrl = imageUrl
        self.leadSource = leadSource
        self.articles = articles
        self.biasBreakdown = biasBreakdown
        self.perspective = perspective
        self.visionComparison = visionComparison
        self.timeline = timeline
        self.framingComparison = framingComparison
        self.countryPerspectives = countryPerspectives
        self.primarySources = primarySources
        self.isLiveSearch = isLiveSearch
        self.briefSourceName = briefSourceName
        self.briefIsFullText = briefIsFullText
        self.freeArticleUrl = freeArticleUrl
        self.freeArticleSourceName = freeArticleSourceName
        self.estimatedReadMinutes = estimatedReadMinutes
        self.crossRegionPairId = crossRegionPairId
        self.fr = fr
    }

    var effectiveBiasBreakdown: BiasBreakdown {
        guard !articles.isEmpty else { return biasBreakdown }
        var leftCount = 0
        var centerCount = 0
        var rightCount = 0
        for art in articles {
            switch art.source.bias.bucket {
            case .left: leftCount += 1
            case .center: centerCount += 1
            case .right: rightCount += 1
            }
        }
        let total = articles.count
        let leftShare = Double(leftCount) / Double(total)
        let centerShare = Double(centerCount) / Double(total)
        let rightShare = Double(rightCount) / Double(total)
        var isBlindspot = false
        var blindspotLabel: String? = nil
        if total >= 4 {
            if leftCount == 0 && rightShare >= 0.5 {
                isBlindspot = true
                blindspotLabel = "Low Left Coverage"
            } else if rightCount == 0 && leftShare >= 0.5 {
                isBlindspot = true
                blindspotLabel = "Low Right Coverage"
            }
        }
        return BiasBreakdown(
            leftCount: leftCount,
            centerCount: centerCount,
            rightCount: rightCount,
            leftShare: leftShare,
            centerShare: centerShare,
            rightShare: rightShare,
            totalSources: total,
            isBlindspot: isBlindspot,
            blindspotLabel: blindspotLabel
        )
    }

    var parsedDate: Date {
        EditorialDateParser.parse(publishedAt) ?? .distantPast
    }

    var relativeTime: String {
        EditorialDateParser.relativeString(from: publishedAt)
    }

    var publishedDisplay: String {
        EditorialDateParser.publicationDateString(from: publishedAt)
    }

    var categoryDisplay: String {
        switch category.lowercased() {
        case "world": return "WORLD"
        case "business": return "BUSINESS"
        case "tech": return "TECH"
        case "france": return "FRANCE"
        default: return category.uppercased()
        }
    }

    var newsCategory: NewsCategory? {
        if let direct = NewsCategory(rawValue: category.lowercased()) {
            return direct
        }
        if region == "fr" {
            return .france
        }
        return nil
    }

    var readMinutes: Int {
        if let estimatedReadMinutes, estimatedReadMinutes >= 1 {
            return estimatedReadMinutes
        }
        let text = (resume?.isEmpty == false ? resume!.joined(separator: " ") : summary)
        let words = text.split { $0.isWhitespace || $0.isNewline }.count
        return max(1, Int(round(Double(words) / 200.0)))
    }

    var leadArticleURL: URL? {
        if let first = articles.first, let url = URL(string: first.url) {
            return url
        }
        return nil
    }
}

struct FeedPayload: Codable {
    let generatedAt: String
    let storyCount: Int
    let stories: [StoryItem]
}

struct ReadingBalance: Codable, Equatable {
    var leftReads: Int = 0
    var centerReads: Int = 0
    var rightReads: Int = 0

    var totalReads: Int {
        leftReads + centerReads + rightReads
    }

    var leftShare: Double {
        totalReads > 0 ? Double(leftReads) / Double(totalReads) : 0
    }

    var centerShare: Double {
        totalReads > 0 ? Double(centerReads) / Double(totalReads) : 0
    }

    var rightShare: Double {
        totalReads > 0 ? Double(rightReads) / Double(totalReads) : 0
    }

    mutating func record(bias: BiasRating) {
        switch bias.bucket {
        case .left: leftReads += 1
        case .center: centerReads += 1
        case .right: rightReads += 1
        }
    }
}

enum EditorialDateParser {
    private static let isoFormatter: ISO8601DateFormatter = {
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fmt
    }()

    private static let isoBasicFormatter: ISO8601DateFormatter = {
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime]
        return fmt
    }()

    private static let rfc822Formatters: [DateFormatter] = {
        let formats = [
            "EEE, dd MMM yyyy HH:mm:ss zzz",
            "EEE, dd MMM yyyy HH:mm:ss Z",
            "EEE, d MMM yyyy HH:mm:ss zzz",
            "EEE, d MMM yyyy HH:mm:ss Z",
            "EEE, dd MMM yyyy HH:mm zzz",
            "dd MMM yyyy HH:mm:ss zzz",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ"
        ]
        return formats.map { format in
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = format
            return df
        }
    }()

    private static let pubDateTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_GB")
        df.timeZone = .current
        df.dateFormat = "d MMM yyyy · HH:mm"
        return df
    }()

    private static let shortDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_GB")
        df.timeZone = .current
        df.dateFormat = "d MMM yyyy"
        return df
    }()

    static func parse(_ string: String) -> Date? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if let date = isoFormatter.date(from: trimmed) ?? isoBasicFormatter.date(from: trimmed) {
            return date
        }
        for df in rfc822Formatters {
            if let date = df.date(from: trimmed) {
                return date
            }
        }
        return nil
    }

    static func isoString(from date: Date) -> String {
        isoBasicFormatter.string(from: date)
    }

    static func publicationDateString(from isoString: String) -> String {
        guard let date = parse(isoString) else { return "Published recently" }
        return pubDateTimeFormatter.string(from: date)
    }

    static func shortDateOnly(from isoString: String) -> String {
        guard let date = parse(isoString) else { return "" }
        return shortDateFormatter.string(from: date)
    }

    static func relativeString(from isoString: String) -> String {
        guard let date = parse(isoString) else { return "Now" }
        let seconds = max(0, Int(Date().timeIntervalSince(date)))
        if seconds < 60 { return "Just now" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h" }
        let days = hours / 24
        return "\(days)d"
    }
}

enum ResearchAlignmentVerdict: String, Codable, Hashable {
    case supported = "supported"
    case nuanced = "nuanced"
    case contested = "contested"
    case overstated = "overstated"

    var label: String {
        switch self {
        case .supported: return "Largely Supported by Literature"
        case .nuanced: return "More Nuanced Than Media Framing"
        case .contested: return "Active Academic Debate"
        case .overstated: return "Media Claim Outpaces Evidence"
        }
    }

    var labelFR: String {
        switch self {
        case .supported: return "Globalement appuyé par la littérature"
        case .nuanced: return "Plus nuancé que le cadrage médiatique"
        case .contested: return "Débat académique ouvert"
        case .overstated: return "Affirmation médiatique au-delà des preuves"
        }
    }
}

enum AcademicWorkTier: String, Codable, Hashable {
    case metaAnalysis = "meta_analysis"
    case empiricalStudy = "empirical_study"
    case policyReport = "policy_report"
    case scholarlyBook = "scholarly_book"

    var badge: String {
        switch self {
        case .metaAnalysis: return "META-ANALYSIS"
        case .empiricalStudy: return "PEER-REVIEWED STUDY"
        case .policyReport: return "WORKING PAPER / REPORT"
        case .scholarlyBook: return "BOOK"
        }
    }
}

struct AcademicWorkItem: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let authors: String
    let institution: String?
    let year: Int?
    let tier: AcademicWorkTier
    let discipline: String
    let citationCount: Int
    let keyFinding: String
    let url: String
    let pdfURL: String?
}

struct ResearchConfrontationReport: Codable, Hashable {
    let storyId: String
    let subjectLabel: String
    let coreQuestion: String
    let researchQuery: String
    let verdict: ResearchAlignmentVerdict
    let mediaStanceSummary: String
    let researchConsensusSummary: String
    let nuancesAndOmissions: [String]
    let works: [AcademicWorkItem]
    let isAIGenerated: Bool
    let generatedAt: String
}
