import Foundation

struct StoryBriefResult {
    let paragraphs: [String]
    let hdImageURL: String?
    let primarySources: [PrimarySourceItem]
    let briefSourceName: String?
    let briefIsFullText: Bool?

    init(
        paragraphs: [String],
        hdImageURL: String?,
        primarySources: [PrimarySourceItem],
        briefSourceName: String? = nil,
        briefIsFullText: Bool? = nil
    ) {
        self.paragraphs = paragraphs
        self.hdImageURL = hdImageURL
        self.primarySources = primarySources
        self.briefSourceName = briefSourceName
        self.briefIsFullText = briefIsFullText
    }
}

private struct CachedBrief: Codable {
    let paragraphs: [String]
    let sourceName: String?
    let isFullText: Bool
}

private struct ExtractedPageResult {
    let paragraphs: [String]
    let ogImage: String?
    let primarySources: [PrimarySourceItem]
    let detectedPaywall: Bool
    let publicExcerpt: String?
}

actor StoryBriefService {
    static let shared = StoryBriefService()

    private var memoryCache: [String: CachedBrief] = [:]
    private var imageCache: [String: String] = [:]
    private var hasLoadedDiskCache = false

    private static let paywallSignalTokens: [String] = [
        "réservé à nos abonnés",
        "réservé aux abonnés",
        "subscribe to continue reading",
        "cet article est réservé",
        "already a subscriber",
        "pour lire la suite"
    ]

    private static let boilerplateTokens: [String] = [
        "cookie", "navigateur", "confidentialité", "abonnez-vous",
        "réservé à nos abonnés", "réservé aux abonnés", "newsletter",
        "subscribe", "sign up", "privacy policy", "terms of service",
        "terms of use", "all rights reserved", "advertisement", "publicité",
        "à lire aussi", "lire aussi", "read more", "en savoir plus", "suivez-nous",
        "crédit photo", "manage preferences", "consent", "black friday",
        "cyber monday", "on sale", "discount", "affiliate", "commission",
        "we may earn", "code promo", "téléchargez", "download the app",
        "soutenez", "support our", "cet article est réservé", "<p>", "href=",
        "pour lire la suite", "already a subscriber",
        "refresh the page", "refresh your browser", "automatically logged in",
        "to be logged in", "bookmark your favourite", "bookmark your favorite",
        "membership today", "become a member", "join our membership",
        "create a free account", "create an account", "already have an account",
        "sign in to", "log in to", "connectez-vous", "identifiez-vous",
        "créer un compte", "devenir membre", "accès illimité",
        "poursuivre votre lecture", "unlock this article", "unlock full access",
        "continue reading with", "register for free", "free registration",
        "enable javascript", "disable your ad blocker", "adblocker",
        "désactivez votre bloqueur", "share this article", "partager cet article",
        "comments are closed", "leave a comment", "recommended for you",
        "most popular", "you may also like", "sponsored content", "contenu sponsorisé"
    ]

    private static let boilerplateRegex = try? NSRegularExpression(
        pattern: "(?:^(?:please\\s+refresh|want\\s+to\\s+bookmark|click\\s+here|tap\\s+here|subscribe\\s+now|sign\\s+in|log\\s+in|join\\s+now|get\\s+unlimited|veuillez\\s+rafraîchir|vous\\s+souhaitez)|start\\s+your\\s+\\w+\\s+membership|navigate\\s+to\\s+another\\s+page\\s+on\\s+the\\s+site|to\\s+read\\s+or\\s+reference\\s+later)",
        options: [.caseInsensitive]
    )

    private static let stopWords: Set<String> = [
        "that", "this", "with", "from", "have", "will", "what", "when", "where",
        "which", "about", "after", "amid", "into", "over", "says", "said", "more",
        "than", "their", "there", "they", "were", "been", "dans", "pour", "avec",
        "plus", "vous", "nous", "elles", "sont", "cette", "apres", "avant", "contre"
    ]

    func brief(for story: StoryItem) async -> StoryBriefResult {
        loadDiskCacheIfNeeded()

        let existingResume = (story.resume ?? []).filter { !Self.isBoilerplate($0) }
        let totalExistingChars = existingResume.reduce(0) { $0 + $1.count }
        let existingIsComplete = (story.briefIsFullText == true && existingResume.count >= 2 && totalExistingChars >= 360)
        let hasFreeDirectCandidate = story.articles.contains {
            !$0.url.contains("news.google.com") && !$0.effectivelyPaywalled && $0.source.access != "paywall"
        }
        let needsBrief = !existingIsComplete && (
            (existingResume.count < 2 && totalExistingChars < 380)
            || (story.briefIsFullText != true && hasFreeDirectCandidate && totalExistingChars < 700)
        )
        let needsHDImage = Self.looksLowRes(story.imageUrl)
        let needsPrimary = story.primarySources == nil

        let defaultSourceName = story.briefSourceName ?? story.leadSource.name
        let defaultIsFullText = story.briefIsFullText ?? (
            !(story.articles.first?.effectivelyPaywalled ?? (story.leadSource.access == "paywall"))
            && existingResume.count >= 2
            && totalExistingChars >= 360
        )

        if !needsBrief && !needsHDImage && !needsPrimary {
            return StoryBriefResult(
                paragraphs: existingResume,
                hdImageURL: nil,
                primarySources: story.primarySources ?? [],
                briefSourceName: defaultSourceName,
                briefIsFullText: defaultIsFullText
            )
        }

        if let cached = memoryCache[story.id], !cached.paragraphs.isEmpty, !needsHDImage, !needsPrimary {
            return StoryBriefResult(
                paragraphs: cached.paragraphs,
                hdImageURL: imageCache[story.id],
                primarySources: story.primarySources ?? [],
                briefSourceName: cached.sourceName ?? defaultSourceName,
                briefIsFullText: cached.isFullText
            )
        }

        // Prioritize free non-paywalled direct articles FIRST, ahead of metered/paywall
        let candidateArticles = Self.prioritizedDirectArticles(from: story.articles)
        let freeCandidates = candidateArticles.filter { !$0.effectivelyPaywalled && $0.source.access != "paywall" }
        let fetchTargets: [ArticleItem] = !freeCandidates.isEmpty
            ? Array(freeCandidates.prefix(3))
            : Array(candidateArticles.prefix(2))

        var fetchedResults: [(rank: Int, article: ArticleItem, result: ExtractedPageResult)] = []
        var discoveredHDImage: String? = imageCache[story.id]
        var extractedPrimary: [PrimarySourceItem] = story.primarySources ?? []
        var seenPrimaryURLs = Set(extractedPrimary.map(\.url))

        await withTaskGroup(of: (rank: Int, article: ArticleItem, result: ExtractedPageResult)?.self) { group in
            for (rank, article) in fetchTargets.enumerated() {
                guard let url = URL(string: article.url) else { continue }
                group.addTask {
                    let res = await Self.fetchAndExtractDetailed(from: url)
                    return (rank, article, res)
                }
            }
            for await item in group {
                guard let item else { continue }
                fetchedResults.append(item)
                if discoveredHDImage == nil, let og = item.result.ogImage {
                    discoveredHDImage = og
                }
                for primary in item.result.primarySources where !seenPrimaryURLs.contains(primary.url) && extractedPrimary.count < 4 {
                    seenPrimaryURLs.insert(primary.url)
                    extractedPrimary.append(primary)
                }
            }
        }

        fetchedResults.sort { $0.rank < $1.rank }

        if let hd = discoveredHDImage {
            imageCache[story.id] = hd
        }

        let allExtractedParagraphs = fetchedResults.flatMap { $0.result.paragraphs }
        let finalPrimary = StoryEnrichmentAnalyzer.detectReferencedPrimarySources(
            title: story.title,
            summary: story.summary,
            paragraphs: existingResume + allExtractedParagraphs,
            existing: extractedPrimary
        )

        if !needsBrief {
            return StoryBriefResult(
                paragraphs: existingResume,
                hdImageURL: discoveredHDImage,
                primarySources: finalPrimary,
                briefSourceName: defaultSourceName,
                briefIsFullText: defaultIsFullText
            )
        }

        if let cached = memoryCache[story.id], !cached.paragraphs.isEmpty {
            return StoryBriefResult(
                paragraphs: cached.paragraphs,
                hdImageURL: discoveredHDImage,
                primarySources: finalPrimary,
                briefSourceName: cached.sourceName ?? defaultSourceName,
                briefIsFullText: cached.isFullText
            )
        }

        // 1. Prefer a single free/open non-paywalled article with clean verbatim journalist paragraphs
        for entry in fetchedResults {
            let isPaywalledArticle = entry.result.detectedPaywall
                || entry.article.effectivelyPaywalled
                || entry.article.source.access == "paywall"
            if isPaywalledArticle { continue }

            let selected = Self.selectSummaryParagraphs(
                candidates: entry.result.paragraphs,
                headline: story.title,
                leadSummary: entry.article.summary.isEmpty ? story.summary : entry.article.summary
            )
            let totalChars = selected.reduce(0) { $0 + $1.count }
            if selected.count >= 2 && totalChars >= 260 {
                let sourceName = entry.article.source.name
                memoryCache[story.id] = CachedBrief(paragraphs: selected, sourceName: sourceName, isFullText: true)
                saveDiskCache()
                let updatedPrimary = StoryEnrichmentAnalyzer.detectReferencedPrimarySources(
                    title: story.title,
                    summary: story.summary,
                    paragraphs: selected,
                    existing: finalPrimary
                )
                return StoryBriefResult(
                    paragraphs: selected,
                    hdImageURL: discoveredHDImage,
                    primarySources: updatedPrimary,
                    briefSourceName: sourceName,
                    briefIsFullText: true
                )
            }
        }

        // 2. Otherwise fall back to public excerpts (preferring non-paywalled RSS summaries) and mark briefIsFullText = false
        var fallbackCandidates: [String] = []
        var fallbackSourceName: String?

        let orderedForFallback = Self.prioritizedArticles(from: story.articles)
        for art in orderedForFallback where art.summary.count >= 50 && !Self.containsPaywallSignal(art.summary) {
            if fallbackSourceName == nil {
                fallbackSourceName = art.source.name
            }
            fallbackCandidates.append(art.summary)
        }

        if fallbackCandidates.isEmpty {
            for entry in fetchedResults {
                if let excerpt = entry.result.publicExcerpt, excerpt.count >= 45 {
                    if fallbackSourceName == nil {
                        fallbackSourceName = entry.article.source.name
                    }
                    fallbackCandidates.append(excerpt)
                }
            }
        }

        if fallbackCandidates.isEmpty, let prebuilt = story.resume, !prebuilt.isEmpty {
            fallbackCandidates.append(contentsOf: prebuilt)
            fallbackSourceName = fallbackSourceName ?? story.briefSourceName ?? story.leadSource.name
        }
        if fallbackCandidates.isEmpty && !story.summary.isEmpty {
            fallbackCandidates.append(story.summary)
            fallbackSourceName = fallbackSourceName ?? story.leadSource.name
        }

        let selectedFallback = Self.selectSummaryParagraphs(
            candidates: fallbackCandidates,
            headline: story.title,
            leadSummary: story.summary
        )
        let finalParas = selectedFallback.isEmpty
            ? (story.summary.isEmpty ? [] : [story.summary])
            : selectedFallback
        let resolvedSourceName = fallbackSourceName ?? defaultSourceName
        let resolvedIsFullText = false

        if !finalParas.isEmpty {
            memoryCache[story.id] = CachedBrief(
                paragraphs: finalParas,
                sourceName: resolvedSourceName,
                isFullText: resolvedIsFullText
            )
            saveDiskCache()
        }

        let updatedPrimary = StoryEnrichmentAnalyzer.detectReferencedPrimarySources(
            title: story.title,
            summary: story.summary,
            paragraphs: finalParas,
            existing: finalPrimary
        )
        return StoryBriefResult(
            paragraphs: finalParas,
            hdImageURL: discoveredHDImage,
            primarySources: updatedPrimary,
            briefSourceName: resolvedSourceName,
            briefIsFullText: resolvedIsFullText
        )
    }

    private static func accessSortRank(_ article: ArticleItem) -> Int {
        if article.effectivelyPaywalled || article.source.access == "paywall" {
            return 3
        }
        switch article.source.access {
        case "free": return 0
        case nil: return 1
        case "metered": return 2
        default: return 1
        }
    }

    private static func factualitySortRank(_ rating: FactualityRating) -> Int {
        switch rating {
        case .high: return 0
        case .mostlyFactual: return 1
        case .mixed: return 2
        }
    }

    private static func prioritizedArticles(from articles: [ArticleItem]) -> [ArticleItem] {
        articles.enumerated().sorted { lhs, rhs in
            let lAccess = accessSortRank(lhs.element)
            let rAccess = accessSortRank(rhs.element)
            if lAccess != rAccess { return lAccess < rAccess }

            let lFact = factualitySortRank(lhs.element.source.factuality)
            let rFact = factualitySortRank(rhs.element.source.factuality)
            if lFact != rFact { return lFact < rFact }

            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    private static func prioritizedDirectArticles(from articles: [ArticleItem]) -> [ArticleItem] {
        prioritizedArticles(from: articles.filter { !$0.url.contains("news.google.com") })
    }

    private static func looksLowRes(_ url: String?) -> Bool {
        guard let url else { return true }
        let lower = url.lowercased()
        return lower.contains("432x243") || lower.contains("/240/") || lower.contains("/320/") || lower.contains("w=300")
    }

    static func fetchAndExtract(from url: URL) async -> (paragraphs: [String], ogImage: String?, primarySources: [PrimarySourceItem]) {
        let detailed = await fetchAndExtractDetailed(from: url)
        return (detailed.paragraphs, detailed.ogImage, detailed.primarySources)
    }

    private static func fetchAndExtractDetailed(from url: URL) async -> ExtractedPageResult {
        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 6.0)
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 SiftNews/1.0",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("fr-FR,fr;q=0.9,en-US;q=0.8,en;q=0.7", forHTTPHeaderField: "Accept-Language")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return ExtractedPageResult(paragraphs: [], ogImage: nil, primarySources: [], detectedPaywall: false, publicExcerpt: nil)
            }
            guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                return ExtractedPageResult(paragraphs: [], ogImage: nil, primarySources: [], detectedPaywall: false, publicExcerpt: nil)
            }

            let ogImage = extractOGImage(from: html)
            let publicExcerpt = extractMetaDescription(from: html)
            let primarySources = StoryEnrichmentAnalyzer.extractPrimarySourcesFromHTML(html, baseURL: url)

            // Detect paywall signals without ever bypassing or scraping gated body content
            if detectPaywallInHTML(html) {
                return ExtractedPageResult(
                    paragraphs: [],
                    ogImage: ogImage,
                    primarySources: primarySources,
                    detectedPaywall: true,
                    publicExcerpt: publicExcerpt
                )
            }

            var paragraphs = extractJSONLDArticleBody(from: html)
            if paragraphs.count < 4 {
                paragraphs.append(contentsOf: extractHTMLParagraphs(from: html))
            }
            return ExtractedPageResult(
                paragraphs: paragraphs,
                ogImage: ogImage,
                primarySources: primarySources,
                detectedPaywall: false,
                publicExcerpt: publicExcerpt
            )
        } catch {
            return ExtractedPageResult(paragraphs: [], ogImage: nil, primarySources: [], detectedPaywall: false, publicExcerpt: nil)
        }
    }

    static func containsPaywallSignal(_ text: String) -> Bool {
        let lower = text.lowercased()
        return paywallSignalTokens.contains(where: { lower.contains($0) })
    }

    private static func detectPaywallInHTML(_ html: String) -> Bool {
        let freeFalsePattern = #""isAccessibleForFree"\s*:\s*(?:false|"false")"#
        if html.range(of: freeFalsePattern, options: [.regularExpression, .caseInsensitive]) != nil {
            return true
        }
        return containsPaywallSignal(html)
    }

    private static func extractMetaDescription(from html: String) -> String? {
        let patterns = [
            #"<meta[^>]+property=["']og:description["'][^>]+content=["']([^"']+)["']"#,
            #"<meta[^>]+content=["']([^"']+)["'][^>]+property=["']og:description["']"#,
            #"<meta[^>]+name=["']description["'][^>]+content=["']([^"']+)["']"#,
            #"<meta[^>]+content=["']([^"']+)["'][^>]+name=["']description["']"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
               let range = Range(match.range(at: 1), in: html) {
                let clean = decodeHTMLEntities(String(html[range]))
                    .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if clean.count >= 45 && !containsPaywallSignal(clean) {
                    return clean
                }
            }
        }
        return nil
    }

    private static func extractOGImage(from html: String) -> String? {
        let patterns = [
            #"<meta[^>]+property=["']og:image["'][^>]+content=["']([^"']+)["']"#,
            #"<meta[^>]+content=["']([^"']+)["'][^>]+property=["']og:image["']"#,
            #"<meta[^>]+name=["']twitter:image["'][^>]+content=["']([^"']+)["']"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
               let range = Range(match.range(at: 1), in: html) {
                let raw = decodeHTMLEntities(String(html[range]))
                if let upgraded = ImageURLUpgrader.upgrade(raw) {
                    return upgraded
                }
            }
        }
        return nil
    }

    private static func extractJSONLDArticleBody(from html: String) -> [String] {
        let pattern = #""articleBody"\s*:\s*"((?:\\.|[^"\\]){120,})""#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              let bodyRange = Range(match.range(at: 1), in: html) else {
            return []
        }

        let escaped = "\"\(html[bodyRange])\""
        guard let data = escaped.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(String.self, from: data) else {
            return []
        }

        let clean = decodeHTMLEntities(decoded)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return splitLongBodyIntoParagraphs(clean)
            .filter { isSubstantiveParagraph($0) }
    }

    private static func splitLongBodyIntoParagraphs(_ text: String) -> [String] {
        let sentences = text.components(separatedBy: ". ")
        var chunks: [String] = []
        var buffer = ""
        for sentence in sentences {
            let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let piece = trimmed.hasSuffix(".") || trimmed.hasSuffix("!") || trimmed.hasSuffix("?") ? trimmed : "\(trimmed)."
            if buffer.isEmpty {
                buffer = piece
            } else if buffer.count + piece.count < 280 {
                buffer += " \(piece)"
            } else {
                chunks.append(buffer)
                buffer = piece
            }
        }
        if !buffer.isEmpty {
            chunks.append(buffer)
        }
        return chunks
    }

    private static func extractHTMLParagraphs(from html: String) -> [String] {
        var cleaned = html
        let stripTags = ["script", "style", "nav", "footer", "header", "aside", "form", "figcaption", "button"]
        for tag in stripTags {
            let pattern = "<\(tag)\\b[^>]*>[\\s\\S]*?</\(tag)>"
            cleaned = cleaned.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive])
        }

        let pPattern = "<p\\b[^>]*>([\\s\\S]*?)</p>"
        guard let regex = try? NSRegularExpression(pattern: pPattern, options: [.caseInsensitive]) else {
            return []
        }

        let nsString = cleaned as NSString
        let matches = regex.matches(in: cleaned, range: NSRange(location: 0, length: nsString.length))
        var results: [String] = []

        for match in matches.prefix(35) {
            let rawInner = nsString.substring(with: match.range(at: 1))
            let pass1 = rawInner.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            let decoded = decodeHTMLEntities(pass1)
            let pass2 = decoded.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            let text = pass2
                .replacingOccurrences(of: #"»\s*LIRE AUSSI\s*[-–—:].*"#, with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if isSubstantiveParagraph(text) {
                results.append(text)
            }
        }
        return results
    }

    private static func isBoilerplate(_ text: String) -> Bool {
        let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        for bad in boilerplateTokens {
            if lower.contains(bad) {
                return true
            }
        }
        if let regex = boilerplateRegex {
            let range = NSRange(location: 0, length: text.utf16.count)
            if regex.firstMatch(in: text, options: [], range: range) != nil {
                return true
            }
        }
        return false
    }

    private static func isSubstantiveParagraph(_ text: String) -> Bool {
        guard text.count >= 65 && text.count <= 900 else { return false }
        return !isBoilerplate(text)
    }

    private static func selectSummaryParagraphs(
        candidates: [String],
        headline: String,
        leadSummary: String
    ) -> [String] {
        var unique: [String] = []
        var seenSignatures = Set<String>()

        for item in candidates {
            let clean = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard clean.count >= 50 else { continue }
            let sig = String(clean.lowercased().prefix(64))
            if seenSignatures.contains(sig) { continue }

            let candidateTokens = tokens(in: clean)
            let isDuplicate = unique.contains { existing in
                jaccard(candidateTokens, tokens(in: existing)) > 0.65
            }
            if !isDuplicate {
                seenSignatures.insert(sig)
                unique.append(clean)
            }
        }

        guard unique.count > 28 else {
            var trimmed: [String] = []
            var totalChars = 0
            for para in unique {
                if totalChars + para.count > 10000 && trimmed.count >= 2 { break }
                trimmed.append(para)
                totalChars += para.count
            }
            return trimmed
        }

        let anchorTokens = tokens(in: "\(headline) \(leadSummary)")
        let scored = unique.enumerated().map { idx, para -> (idx: Int, score: Double, text: String) in
            let pTokens = tokens(in: para)
            let overlap = anchorTokens.isEmpty ? 0.0 : Double(pTokens.intersection(anchorTokens).count) / Double(max(1, anchorTokens.count))
            let positionBoost = max(0.0, 1.0 - (Double(idx) * 0.12))
            return (idx, overlap * 1.5 + positionBoost, para)
        }

        let topIndices = Set(
            scored.sorted(by: { $0.score > $1.score })
                .prefix(28)
                .map(\.idx)
        )

        var chosen: [String] = []
        var totalChars = 0
        for (idx, para) in unique.enumerated() where topIndices.contains(idx) {
            if totalChars + para.count > 10000 && chosen.count >= 4 { break }
            chosen.append(para)
            totalChars += para.count
            if chosen.count >= 6 { break }
        }
        return chosen
    }

    private static func tokens(in text: String) -> Set<String> {
        let normalized = text
            .folding(options: .diacriticInsensitive, locale: .current)
            .lowercased()
        let parts = normalized.components(separatedBy: CharacterSet.alphanumerics.inverted)
        return Set(parts.filter { $0.count >= 4 && !stopWords.contains($0) })
    }

    private static func jaccard(_ a: Set<String>, _ b: Set<String>) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        let inter = a.intersection(b).count
        let union = a.count + b.count - inter
        return union > 0 ? Double(inter) / Double(union) : 0
    }

    private static func decodeHTMLEntities(_ raw: String) -> String {
        var text = raw
        let named: [String: String] = [
            "&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'",
            "&lt;": "<", "&gt;": ">", "&nbsp;": " ", "&rsquo;": "’",
            "&lsquo;": "‘", "&rdquo;": "”", "&ldquo;": "“",
            "&mdash;": "—", "&ndash;": "–", "&hellip;": "…"
        ]
        for (entity, replacement) in named {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }

        let numericPattern = #"&#(x?[0-9A-Fa-f]+);"#
        if let regex = try? NSRegularExpression(pattern: numericPattern) {
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            for match in matches.reversed() {
                let codeStr = ns.substring(with: match.range(at: 1))
                let value: UInt32? = codeStr.lowercased().hasPrefix("x")
                    ? UInt32(codeStr.dropFirst(), radix: 16)
                    : UInt32(codeStr, radix: 10)
                if let value, let scalar = UnicodeScalar(value) {
                    text = (text as NSString).replacingCharacters(in: match.range, with: String(scalar))
                }
            }
        }
        return text
    }

    private func loadDiskCacheIfNeeded() {
        guard !hasLoadedDiskCache else { return }
        hasLoadedDiskCache = true
        guard let url = cacheFileURL(),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: CachedBrief].self, from: data) else {
            return
        }
        memoryCache = decoded
    }

    private func saveDiskCache() {
        guard let url = cacheFileURL() else { return }
        if memoryCache.count > 160 {
            let trimmed = Dictionary(uniqueKeysWithValues: Array(memoryCache.prefix(120)))
            memoryCache = trimmed
        }
        if let data = try? JSONEncoder().encode(memoryCache) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func cacheFileURL() -> URL? {
        let fm = FileManager.default
        guard let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = base.appendingPathComponent("Sift", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("brief_cache_v4.json")
    }
}
