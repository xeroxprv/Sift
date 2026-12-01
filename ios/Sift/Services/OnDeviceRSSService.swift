import Foundation

enum OnDeviceRSSService {
    private static let stopWords: Set<String> = [
        "that", "this", "with", "from", "have", "will", "what", "when", "where", "which",
        "about", "after", "amid", "into", "over", "says", "said", "more", "than", "their",
        "there", "they", "were", "been", "being", "also", "could", "would", "should",
        "dans", "pour", "avec", "plus", "vous", "nous", "elles", "sont", "cette", "apres",
        "avant", "contre", "fait", "face", "comme", "entre", "sous", "tout", "tous", "tres"
    ]

    private static let googleNewsFeeds: [(region: String, category: String, url: String)] = [
        ("global", "world", "https://news.google.com/rss?hl=en-US&gl=US&ceid=US:en"),
        ("global", "world", "https://news.google.com/rss/headlines/section/topic/WORLD?hl=en-US&gl=US&ceid=US:en"),
        ("global", "business", "https://news.google.com/rss/headlines/section/topic/BUSINESS?hl=en-US&gl=US&ceid=US:en"),
        ("global", "tech", "https://news.google.com/rss/headlines/section/topic/TECHNOLOGY?hl=en-US&gl=US&ceid=US:en"),
        ("fr", "france", "https://news.google.com/rss?hl=fr&gl=FR&ceid=FR:fr"),
        ("fr", "france", "https://news.google.com/rss/headlines/section/topic/NATION?hl=fr&gl=FR&ceid=FR:fr"),
        ("fr", "world", "https://news.google.com/rss/headlines/section/topic/WORLD?hl=fr&gl=FR&ceid=FR:fr"),
        ("fr", "business", "https://news.google.com/rss/headlines/section/topic/BUSINESS?hl=fr&gl=FR&ceid=FR:fr")
    ]

    static func loadBundledSources() -> [SourceConfig] {
        guard let url = Bundle.main.url(forResource: "sources", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([SourceConfig].self, from: data) else {
            return []
        }
        return decoded
    }

    static func loadOutletDirectory() -> [String: DirectoryOutlet] {
        guard let url = Bundle.main.url(forResource: "outlet_directory", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: DirectoryOutlet].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func fetchLiveFeed(includeFrench: Bool) async -> FeedPayload {
        let allSources = loadBundledSources()
        let activeSources = allSources.filter { includeFrench || $0.region != "fr" }
        let directory = loadOutletDirectory()
        let activeGNews = googleNewsFeeds.filter { includeFrench || $0.region != "fr" }
        let now = Date()
        let cutoff = now.addingTimeInterval(-48 * 3600)

        let rawArticles: [RawRSSArticle] = await withTaskGroup(of: [RawRSSArticle].self) { group in
            for source in activeSources {
                group.addTask {
                    await fetchFeed(source: source, now: now, cutoff: cutoff)
                }
            }
            for feed in activeGNews {
                group.addTask {
                    await fetchGoogleNewsClusterFeed(
                        region: feed.region,
                        category: feed.category,
                        rssURL: feed.url,
                        directory: directory,
                        now: now,
                        cutoff: cutoff
                    )
                }
            }

            var collected: [RawRSSArticle] = []
            for await batch in group {
                collected.append(contentsOf: batch)
            }
            return collected
        }

        let deduped = deduplicate(rawArticles)
        var clusters: [[RawRSSArticle]] = []
        for region in ["global", "fr"] {
            let subset = deduped.filter { $0.region == region }
            clusters.append(contentsOf: cluster(articles: subset))
        }

        let stories = buildStories(from: clusters, now: now)
        return FeedPayload(
            generatedAt: EditorialDateParser.isoString(from: now),
            storyCount: stories.count,
            stories: stories
        )
    }

    private static func fetchFeed(source: SourceConfig, now: Date, cutoff: Date) async -> [RawRSSArticle] {
        guard let url = URL(string: source.rssUrl) else { return [] }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 7.0)
        request.setValue("Mozilla/5.0 SiftNewsReader/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return []
            }
            let parser = RSSXMLParser(source: source.summary, category: source.category, region: source.region, fallbackDate: now)
            return parser.parse(data: data).filter { $0.publishedAt >= cutoff }
        } catch {
            return []
        }
    }

    private static func fetchGoogleNewsClusterFeed(
        region: String,
        category: String,
        rssURL: String,
        directory: [String: DirectoryOutlet],
        now: Date,
        cutoff: Date
    ) async -> [RawRSSArticle] {
        guard let url = URL(string: rssURL) else { return [] }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 7.0)
        request.setValue("Mozilla/5.0 SiftNewsReader/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return []
            }
            let parser = GoogleNewsClusterParser(
                region: region,
                category: category,
                directory: directory,
                fallbackDate: now
            )
            return parser.parse(data: data).filter { $0.publishedAt >= cutoff }
        } catch {
            return []
        }
    }

    private static func deduplicate(_ articles: [RawRSSArticle]) -> [RawRSSArticle] {
        var seenURLs = Set<String>()
        var seenTitles: [String: Int] = [:]
        var result: [RawRSSArticle] = []

        let ordered = articles.sorted { a, b in
            let aDirect = !a.url.contains("news.google.com")
            let bDirect = !b.url.contains("news.google.com")
            if aDirect != bDirect { return aDirect }
            return a.publishedAt > b.publishedAt
        }

        for article in ordered {
            let normTitle = article.title
                .lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            if seenURLs.contains(article.url) { continue }
            if !normTitle.isEmpty, let existingIdx = seenTitles[normTitle] {
                if result[existingIdx].gnewsClusterID == nil, let gid = article.gnewsClusterID {
                    result[existingIdx].gnewsClusterID = gid
                    result[existingIdx].gnewsIsLead = result[existingIdx].gnewsIsLead || article.gnewsIsLead
                }
                continue
            }
            seenURLs.insert(article.url)
            if !normTitle.isEmpty {
                seenTitles[normTitle] = result.count
            }
            result.append(article)
        }
        return result
    }

    private static func tokens(for article: RawRSSArticle) -> Set<String> {
        let combined = "\(article.title) \(article.title) \(article.summary.prefix(120))"
            .folding(options: .diacriticInsensitive, locale: .current)
            .lowercased()
        let parts = combined.components(separatedBy: CharacterSet.alphanumerics.inverted)
        return Set(parts.filter { $0.count >= 4 && !stopWords.contains($0) })
    }

    private static func jaccard(_ a: Set<String>, _ b: Set<String>) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        let intersection = a.intersection(b).count
        if intersection < 2 { return 0 }
        let union = a.count + b.count - intersection
        return union > 0 ? Double(intersection) / Double(union) : 0
    }

    private static func cluster(articles: [RawRSSArticle]) -> [[RawRSSArticle]] {
        guard !articles.isEmpty else { return [] }

        let clusterables = articles.filter { $0.gnewsClusterID == nil || $0.gnewsIsLead }
        var siblingsByGid: [String: [RawRSSArticle]] = [:]
        for art in articles where art.gnewsClusterID != nil && !art.gnewsIsLead {
            if let gid = art.gnewsClusterID {
                siblingsByGid[gid, default: []].append(art)
            }
        }

        let tokenSets = clusterables.map { tokens(for: $0) }
        var clusterIndices: [[Int]] = []
        var clusterRepTokens: [Set<String>] = []

        for idx in clusterables.indices {
            let candidate = tokenSets[idx]
            var bestCluster: Int?
            var bestScore: Double = 0

            for cIdx in clusterIndices.indices {
                let score = jaccard(candidate, clusterRepTokens[cIdx])
                if score >= 0.30 && score > bestScore {
                    bestScore = score
                    bestCluster = cIdx
                }
            }

            if let match = bestCluster {
                clusterIndices[match].append(idx)
                clusterRepTokens[match].formUnion(candidate)
            } else {
                clusterIndices.append([idx])
                clusterRepTokens.append(candidate)
            }
        }

        var groups: [[RawRSSArticle]] = clusterIndices.map { group in
            var expanded = group.map { clusterables[$0] }
            let gids = Set(expanded.compactMap(\.gnewsClusterID))
            for gid in gids {
                if let sibs = siblingsByGid.removeValue(forKey: gid) {
                    expanded.append(contentsOf: sibs)
                }
            }

            var byOutlet: [String: RawRSSArticle] = [:]
            let ordered = expanded.sorted { a, b in
                let aDirect = !a.url.contains("news.google.com")
                let bDirect = !b.url.contains("news.google.com")
                if aDirect != bDirect { return aDirect }
                return a.publishedAt > b.publishedAt
            }
            for art in ordered {
                let key = art.source.name.lowercased()
                if byOutlet[key] == nil {
                    byOutlet[key] = art
                }
            }
            return Array(byOutlet.values)
        }

        for leftover in siblingsByGid.values where !leftover.isEmpty {
            groups.append(leftover)
        }

        return groups
    }

    private static func buildStories(from clusters: [[RawRSSArticle]], now: Date) -> [StoryItem] {
        var ranked: [(Double, StoryItem)] = []

        for cluster in clusters {
            let sorted = cluster.sorted { a, b in
                let aDirect = !a.url.contains("news.google.com")
                let bDirect = !b.url.contains("news.google.com")
                if aDirect != bDirect { return aDirect }
                return a.publishedAt > b.publishedAt
            }
            guard let lead = pickLead(in: sorted) else { continue }
            let leadPublished = lead.publishedAt

            var categoryCounts: [String: Int] = [:]
            for art in sorted {
                categoryCounts[art.category, default: 0] += 1
            }
            let primaryCategory = categoryCounts.max(by: { $0.value < $1.value })?.key ?? lead.category

            let summary = !lead.summary.isEmpty
                ? lead.summary
                : (sorted.first(where: { !$0.summary.isEmpty })?.summary ?? "")
            let allImages = sorted.compactMap(\.imageUrl)
            let hdImage = allImages.first { !$0.lowercased().contains("432x243") && !$0.lowercased().contains("/240/") }
            let imageUrl = hdImage ?? lead.imageUrl ?? allImages.first

            let leftCount = sorted.filter { $0.source.bias.bucket == .left }.count
            let centerCount = sorted.filter { $0.source.bias.bucket == .center }.count
            let rightCount = sorted.filter { $0.source.bias.bucket == .right }.count
            let total = sorted.count
            let leftShare = Double(leftCount) / Double(max(1, total))
            let centerShare = Double(centerCount) / Double(max(1, total))
            let rightShare = Double(rightCount) / Double(max(1, total))

            var isBlindspot = false
            var blindspotLabel: String?
            if total >= 4 {
                if leftShare == 0 && rightShare >= 0.5 {
                    isBlindspot = true
                    blindspotLabel = "Low Left Coverage"
                } else if rightShare == 0 && leftShare >= 0.5 {
                    isBlindspot = true
                    blindspotLabel = "Low Right Coverage"
                }
            }

            let breakdown = BiasBreakdown(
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

            let perspective = buildPerspective(for: sorted, lead: lead)
            let articles = sorted.map { art in
                let isPaywalled = (art.source.access == "paywall")
                    || hasPaywallSignal(in: "\(art.title) \(art.summary) \(art.fullText)")
                return ArticleItem(
                    id: art.id,
                    title: art.title,
                    summary: art.summary,
                    url: art.url,
                    publishedAt: EditorialDateParser.isoString(from: art.publishedAt),
                    imageUrl: art.imageUrl,
                    source: art.source,
                    isPaywalled: isPaywalled
                )
            }

            let briefDraft = buildInitialResume(from: sorted, lead: lead, fallbackSummary: summary)
            let resumeParagraphs = briefDraft.paragraphs
            let bestFreeArticle = pickBestFreeArticle(in: articles)
            let timeline = buildTimeline(from: sorted, lead: lead)
            let storyID = sorted.map(\.url).sorted().joined(separator: "|")
            let ageHours = max(0.0, now.timeIntervalSince(leadPublished) / 3600.0)
            let score = exp(-ageHours / 10.0) * (1.0 + 0.30 * log2(Double(max(1, total))))

            let baseItem = StoryItem(
                id: String(storyID.hashValue),
                title: lead.title,
                summary: summary,
                resume: resumeParagraphs.isEmpty ? nil : resumeParagraphs,
                category: primaryCategory,
                region: lead.region,
                publishedAt: EditorialDateParser.isoString(from: leadPublished),
                imageUrl: imageUrl,
                leadSource: lead.source,
                articles: articles,
                biasBreakdown: breakdown,
                perspective: perspective,
                visionComparison: nil,
                timeline: timeline,
                briefSourceName: briefDraft.sourceName,
                briefIsFullText: briefDraft.isFullText,
                freeArticleUrl: bestFreeArticle?.url,
                freeArticleSourceName: bestFreeArticle?.source.name
            )
            let framing = StoryEnrichmentAnalyzer.framingComparison(for: baseItem)
            let countries = StoryEnrichmentAnalyzer.countryPerspectives(for: articles, isFrench: lead.region == "fr")
            let primaryRefs = StoryEnrichmentAnalyzer.detectReferencedPrimarySources(
                title: lead.title,
                summary: summary,
                paragraphs: resumeParagraphs,
                existing: []
            )
            let item = StoryItem(
                id: baseItem.id,
                title: baseItem.title,
                summary: baseItem.summary,
                resume: baseItem.resume,
                category: baseItem.category,
                region: baseItem.region,
                publishedAt: baseItem.publishedAt,
                imageUrl: baseItem.imageUrl,
                leadSource: baseItem.leadSource,
                articles: baseItem.articles,
                biasBreakdown: baseItem.biasBreakdown,
                perspective: baseItem.perspective,
                visionComparison: nil,
                timeline: baseItem.timeline,
                framingComparison: framing,
                countryPerspectives: countries,
                primarySources: primaryRefs.isEmpty ? nil : primaryRefs,
                briefSourceName: briefDraft.sourceName,
                briefIsFullText: briefDraft.isFullText,
                freeArticleUrl: bestFreeArticle?.url,
                freeArticleSourceName: bestFreeArticle?.source.name
            )
            ranked.append((score, item))
        }

        return ranked
            .sorted(by: { $0.0 > $1.0 })
            .prefix(130)
            .map(\.1)
    }

    static func hasPaywallSignal(in text: String) -> Bool {
        let lower = text.lowercased()
        let signals = [
            "réservé à nos abonnés",
            "réservé aux abonnés",
            "cet article est réservé",
            "subscribe to continue reading",
            "already a subscriber",
            "pour lire la suite"
        ]
        return signals.contains(where: { lower.contains($0) })
    }

    static func inferAccess(name: String, domain: String) -> String {
        let hay = "\(name) \(domain)".lowercased()
        let paywallTokens = [
            "wall street journal", "wsj", "financial times", "ft.com",
            "economist", "bloomberg", "les échos", "les echos", "lesechos",
            "mediapart", "le point", "lepoint", "l'express", "lexpress",
            "the times", "thetimes", "telegraph", "barron's", "barrons",
            "challenges", "l'opinion", "lopinion", "courrier international",
            "le parisien", "leparisien", "the information"
        ]
        if paywallTokens.contains(where: { hay.contains($0) }) {
            return "paywall"
        }

        let meteredTokens = [
            "new york times", "nytimes", "washington post", "washingtonpost",
            "le monde", "lemonde", "le figaro", "lefigaro",
            "la croix", "la-croix", "libération", "liberation",
            "l'humanité", "humanite", "the atlantic", "new yorker",
            "wired", "foreign policy", "haaretz"
        ]
        if meteredTokens.contains(where: { hay.contains($0) }) {
            return "metered"
        }

        return "free"
    }

    private static func factualityRank(_ rating: FactualityRating) -> Int {
        switch rating {
        case .high: return 0
        case .mostlyFactual: return 1
        case .mixed: return 2
        }
    }

    private static func pickBestFreeArticle(in articles: [ArticleItem]) -> ArticleItem? {
        let freeCandidates = articles.filter { !$0.effectivelyPaywalled && $0.source.access != "paywall" }
        return freeCandidates.min { a, b in
            let aAccess = a.source.access == "free" ? 0 : (a.source.access == nil ? 1 : 2)
            let bAccess = b.source.access == "free" ? 0 : (b.source.access == nil ? 1 : 2)
            if aAccess != bAccess { return aAccess < bAccess }

            let aDirect = !a.url.contains("news.google.com") ? 0 : 1
            let bDirect = !b.url.contains("news.google.com") ? 0 : 1
            if aDirect != bDirect { return aDirect < bDirect }

            let aFact = factualityRank(a.source.factuality)
            let bFact = factualityRank(b.source.factuality)
            if aFact != bFact { return aFact < bFact }

            return a.summary.count > b.summary.count
        }
    }

    private static func buildInitialResume(
        from cluster: [RawRSSArticle],
        lead: RawRSSArticle,
        fallbackSummary: String
    ) -> (paragraphs: [String], sourceName: String?, isFullText: Bool) {
        let prioritized = cluster.sorted { a, b in
            let aPaywalled = (a.source.access == "paywall") || hasPaywallSignal(in: "\(a.title) \(a.summary) \(a.fullText)")
            let bPaywalled = (b.source.access == "paywall") || hasPaywallSignal(in: "\(b.title) \(b.summary) \(b.fullText)")
            if aPaywalled != bPaywalled { return !aPaywalled }

            let aTier = a.source.access == "free" ? 0 : (a.source.access == nil ? 1 : 2)
            let bTier = b.source.access == "free" ? 0 : (b.source.access == nil ? 1 : 2)
            if aTier != bTier { return aTier < bTier }

            let aLen = a.fullText.isEmpty ? a.summary.count : a.fullText.count
            let bLen = b.fullText.isEmpty ? b.summary.count : b.fullText.count
            if aLen != bLen { return aLen > bLen }

            return factualityRank(a.source.factuality) < factualityRank(b.source.factuality)
        }

        // First try to build a clean multi-paragraph verbatim brief from a single open/free article
        for article in prioritized {
            let isPaywalled = (article.source.access == "paywall")
                || hasPaywallSignal(in: "\(article.title) \(article.summary) \(article.fullText)")
            if isPaywalled { continue }

            let sourceText = article.fullText.isEmpty ? article.summary : article.fullText
            let paras = extractCleanParagraphs(from: sourceText, maxParagraphs: 6, maxChars: 1800)
            let totalChars = paras.reduce(0) { $0 + $1.count }
            if paras.count >= 2 && totalChars >= 280 {
                return (paras, article.source.name, true)
            }
        }

        // Otherwise build a public excerpt from the best available article (preferring non-paywalled)
        var paragraphs: [String] = []
        var seenPrefixes = Set<String>()
        var primarySourceName: String?

        for article in prioritized {
            let sourceText = article.fullText.isEmpty ? article.summary : article.fullText
            let candidateParas = extractCleanParagraphs(from: sourceText, maxParagraphs: 4, maxChars: 1200)
            for para in candidateParas {
                let sig = String(para.lowercased().prefix(56))
                if seenPrefixes.insert(sig).inserted {
                    if primarySourceName == nil {
                        primarySourceName = article.source.name
                    }
                    paragraphs.append(para)
                }
                if paragraphs.count >= 4 { break }
            }
            if paragraphs.count >= 4 { break }
        }

        if paragraphs.isEmpty && !fallbackSummary.isEmpty {
            return ([fallbackSummary], lead.source.name, false)
        }

        let chosenName = primarySourceName ?? lead.source.name
        let topNonPaywalled = prioritized.first.map {
            $0.source.access != "paywall" && !hasPaywallSignal(in: "\($0.title) \($0.summary) \($0.fullText)")
        } ?? false
        let totalChars = paragraphs.reduce(0) { $0 + $1.count }
        let isFull = topNonPaywalled && paragraphs.count >= 2 && totalChars >= 360
        return (Array(paragraphs.prefix(6)), chosenName, isFull)
    }

    private static func extractCleanParagraphs(from raw: String, maxParagraphs: Int, maxChars: Int) -> [String] {
        let trimmedRaw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedRaw.isEmpty else { return [] }

        let blocks = trimmedRaw
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 45 && !hasPaywallSignal(in: $0) }

        var paragraphs: [String] = []
        var seenPrefixes = Set<String>()
        var totalChars = 0

        if blocks.count >= 2 {
            for block in blocks {
                let sig = String(block.lowercased().prefix(56))
                guard seenPrefixes.insert(sig).inserted else { continue }
                if totalChars + block.count > maxChars && paragraphs.count >= 2 { break }
                paragraphs.append(block)
                totalChars += block.count
                if paragraphs.count >= maxParagraphs { break }
            }
            return paragraphs
        }

        let single = trimmedRaw.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let sentences = single.components(separatedBy: ". ")
        var buf = ""
        for sentence in sentences {
            let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !hasPaywallSignal(in: trimmed) else { continue }
            let piece = trimmed.hasSuffix(".") || trimmed.hasSuffix("!") || trimmed.hasSuffix("?") ? trimmed : "\(trimmed)."
            if buf.isEmpty {
                buf = piece
            } else if buf.count + piece.count < 320 {
                buf += " \(piece)"
            } else {
                let sig = String(buf.lowercased().prefix(56))
                if seenPrefixes.insert(sig).inserted {
                    if totalChars + buf.count > maxChars && paragraphs.count >= 2 { break }
                    paragraphs.append(buf)
                    totalChars += buf.count
                }
                buf = piece
                if paragraphs.count >= maxParagraphs { break }
            }
        }
        if !buf.isEmpty && paragraphs.count < maxParagraphs {
            let sig = String(buf.lowercased().prefix(56))
            if seenPrefixes.insert(sig).inserted {
                paragraphs.append(buf)
            }
        }
        return paragraphs
    }

    private static func buildTimeline(from cluster: [RawRSSArticle], lead: RawRSSArticle) -> [TimelineMilestone]? {
        let chronological = cluster.sorted { $0.publishedAt < $1.publishedAt }
        guard let earliest = chronological.first, let latest = chronological.last,
              latest.publishedAt.timeIntervalSince(earliest.publishedAt) >= 3600 else {
            return nil
        }

        let earliestISO = EditorialDateParser.isoString(from: earliest.publishedAt)
        let leadISO = EditorialDateParser.isoString(from: lead.publishedAt)
        return [
            TimelineMilestone(
                dateLabel: EditorialDateParser.publicationDateString(from: earliestISO),
                text: earliest.title,
                outlet: earliest.source.name
            ),
            TimelineMilestone(
                dateLabel: EditorialDateParser.publicationDateString(from: leadISO),
                text: lead.title,
                outlet: lead.source.name
            )
        ]
    }

    private static func pickLead(in cluster: [RawRSSArticle]) -> RawRSSArticle? {
        cluster.min { a, b in
            let aDirect = !a.url.contains("news.google.com") ? 0 : 1
            let bDirect = !b.url.contains("news.google.com") ? 0 : 1
            if aDirect != bDirect { return aDirect < bDirect }
            let biasA = a.source.bias == .center ? 0 : (a.source.bias == .leanLeft || a.source.bias == .leanRight ? 1 : 2)
            let biasB = b.source.bias == .center ? 0 : (b.source.bias == .leanLeft || b.source.bias == .leanRight ? 1 : 2)
            if biasA != biasB { return biasA < biasB }
            return a.publishedAt > b.publishedAt
        }
    }

    private static func buildPerspective(for cluster: [RawRSSArticle], lead: RawRSSArticle) -> PerspectiveSummary? {
        guard cluster.count >= 2 else { return nil }
        let left = cluster.first { $0.source.bias.bucket == .left }
        let center = cluster.first { $0.source.bias.bucket == .center }
        let right = cluster.first { $0.source.bias.bucket == .right }
        let buckets = [left, center, right].compactMap { $0 }.count
        guard buckets >= 2 || cluster.count >= 3 else { return nil }

        return PerspectiveSummary(
            neutralOverview: lead.summary.isEmpty ? "Reported across \(cluster.count) outlets." : lead.summary,
            leftAngle: left.map { "\($0.source.name): “\($0.title)”" },
            centerAngle: center.map { "\($0.source.name): “\($0.title)”" },
            rightAngle: right.map { "\($0.source.name): “\($0.title)”" }
        )
    }

    static func lookupOutlet(_ name: String, sourceURL: String? = nil, in directory: [String: DirectoryOutlet]) -> SourceSummary {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = clean.lowercased()
        let urlHost = sourceURL.flatMap { URL(string: $0)?.host?.lowercased() }.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 }

        func makeSummary(from entry: DirectoryOutlet) -> SourceSummary {
            let country = entry.country ?? CountryFlagMapper.inferCountry(domain: entry.domain, outletName: entry.name)
            let resolvedAccess = entry.access ?? inferAccess(name: entry.name, domain: entry.domain)
            return SourceSummary(
                id: entry.domain,
                name: entry.name,
                domain: entry.domain,
                bias: entry.bias,
                factuality: entry.factuality,
                ownership: entry.ownership,
                country: country,
                access: resolvedAccess
            )
        }

        if let entry = directory[key] {
            return makeSummary(from: entry)
        }
        let stripped = key
            .replacingOccurrences(of: ".com", with: "")
            .replacingOccurrences(of: ".fr", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let entry = directory[stripped] {
            return makeSummary(from: entry)
        }
        for (dirKey, entry) in directory where dirKey.count >= 5 {
            if dirKey.contains(key) || key.contains(dirKey) {
                return makeSummary(from: entry)
            }
        }

        let inferred: BiasRating
        if key.contains("fox") || key.contains("breitbart") || key.contains("newsmax") || key.contains("daily mail") || key.contains("valeurs") || key.contains("cnews") {
            inferred = .right
        } else if key.contains("msnbc") || key.contains("huffpost") || key.contains("vox") || key.contains("libération") || key.contains("humanité") {
            inferred = .left
        } else if key.contains("figaro") || key.contains("echos") || key.contains("échos") || key.contains("wsj") {
            inferred = .leanRight
        } else if key.contains("guardian") || key.contains("nytimes") || key.contains("lemonde") || key.contains("le monde") || key.contains("cnn") {
            inferred = .leanLeft
        } else {
            inferred = .center
        }

        let slug = key.components(separatedBy: CharacterSet.alphanumerics.inverted).joined()
        let domain = urlHost ?? "\(slug.isEmpty ? "outlet" : slug).news"
        let country = CountryFlagMapper.inferCountry(domain: domain, outletName: clean)
        let resolvedAccess = inferAccess(name: clean, domain: domain)
        return SourceSummary(
            id: slug.isEmpty ? clean : slug,
            name: clean,
            domain: domain,
            bias: inferred,
            factuality: .mostlyFactual,
            ownership: "Independent media",
            country: country,
            access: resolvedAccess
        )
    }

    static func isPromotionalOrJunk(title: String, summary: String, url: String, outletName: String) -> Bool {
        let outletLower = outletName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let blockedOutlets = [
            "lifehacker", "wirecutter", "vogue", "gq", "cosmopolitan",
            "rolling stone", "buzzfeed", "tom's guide", "tomsguide", "macrumors",
            "9to5mac", "9to5toys", "dealabs", "clubic", "journal du geek",
            "les numériques", "01net", "frandroid"
        ]
        if blockedOutlets.contains(where: { outletLower.contains($0) }) {
            return true
        }

        let urlLower = url.lowercased()
        let blockedURLParts = [
            "/deals/", "/shopping/", "/coupons/", "/bons-plans/", "/bon-plan/",
            "/guide-achat/", "/guides-d-achat/", "/comparatif/", "/sponsored/",
            "/partner/", "/affiliat", "/black-friday", "/cyber-monday",
            "/prime-day", "/horoscope", "/loterie", "/euromillions", "/quinte"
        ]
        if blockedURLParts.contains(where: { urlLower.contains($0) }) {
            return true
        }

        let promoPattern = #"black friday|cyber monday|prime day|french days|\bbons?\s+plans?\b|ventes?\s+flash|codes?\s+promo|gift guide|buying guide|guide d['’]achat|sélection shopping|steeply discounted|\bon sale\b|save \$\d|\d+%\s*off\b|lowest price|price drop|best .* deals|apple deals|official .* offer|à saisir|prix cassé|à petit prix|à moins de \d+\s*€|à \d+\s*€|en promotion|profite d['’]une remise|\bsoldé|\bsponsored\b|sponsorisé|partenariat|contenu partenaire|advertorial|\bhoroscope\b|euromillions|\bloto\b|\bquinté\b"#
        let combined = "\(title) \(summary)"
        if combined.range(of: promoPattern, options: [.regularExpression, .caseInsensitive]) != nil {
            return true
        }
        return false
    }
}

struct DirectoryOutlet: Codable {
    let name: String
    let domain: String
    let bias: BiasRating
    let factuality: FactualityRating
    let ownership: String?
    let country: String?
    let access: String?

    var isPaywalledSource: Bool {
        access == "paywall" || access == "metered"
    }
}

private struct RawRSSArticle {
    let id: String
    let title: String
    let summary: String
    let fullText: String
    let url: String
    let publishedAt: Date
    let imageUrl: String?
    let source: SourceSummary
    let category: String
    let region: String
    var gnewsClusterID: String?
    var gnewsIsLead: Bool
}

private final class RSSXMLParser: NSObject, XMLParserDelegate {
    private let source: SourceSummary
    private let category: String
    private let region: String
    private let fallbackDate: Date
    private var articles: [RawRSSArticle] = []

    private var insideItem = false
    private var isAtom = false
    private var currentElement = ""
    private var currentTitle = ""
    private var currentSummary = ""
    private var currentContent = ""
    private var currentLink = ""
    private var currentDate = ""
    private var imageCandidates: [(width: Int, url: String)] = []

    init(source: SourceSummary, category: String, region: String, fallbackDate: Date) {
        self.source = source
        self.category = category
        self.region = region
        self.fallbackDate = fallbackDate
    }

    func parse(data: Data) -> [RawRSSArticle] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return articles
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = elementName.lowercased()
        currentElement = name

        if name == "item" || name == "entry" {
            insideItem = true
            isAtom = (name == "entry")
            currentTitle = ""
            currentSummary = ""
            currentContent = ""
            currentLink = ""
            currentDate = ""
            imageCandidates = []
            return
        }

        guard insideItem else { return }

        if isAtom && name == "link" {
            let rel = attributeDict["rel"] ?? "alternate"
            if rel == "alternate", let href = attributeDict["href"], currentLink.isEmpty {
                currentLink = href
            }
        }

        if name == "media:content" || name == "media:thumbnail" || name == "enclosure" {
            if let rawURL = attributeDict["url"], let upgraded = ImageURLUpgrader.upgrade(rawURL) {
                let type = (attributeDict["type"] ?? "").lowercased()
                if type.isEmpty || type.hasPrefix("image/") || name != "enclosure" {
                    let width = Int(attributeDict["width"] ?? "") ?? 600
                    if width >= 360 || attributeDict["width"] == nil {
                        imageCandidates.append((width, upgraded))
                    }
                }
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard insideItem else { return }
        switch currentElement {
        case "title":
            currentTitle += string
        case "description", "summary":
            currentSummary += string
        case "content", "content:encoded":
            currentContent += string
        case "link":
            if !isAtom { currentLink += string }
        case "pubdate", "published", "updated", "dc:date":
            currentDate += string
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        guard insideItem, let str = String(data: CDATABlock, encoding: .utf8) else { return }
        self.parser(parser, foundCharacters: str)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = elementName.lowercased()
        guard name == "item" || name == "entry" else { return }
        insideItem = false

        let cleanTitle = stripHTML(currentTitle)
        let cleanLink = currentLink.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, cleanLink.hasPrefix("http") else { return }

        let chosenImage = imageCandidates.max(by: { $0.width < $1.width })?.url
            ?? extractHTTPSImage(from: currentContent)
            ?? extractHTTPSImage(from: currentSummary)

        let rawBody = currentContent.count > currentSummary.count ? currentContent : currentSummary
        var fullText = stripHTMLPreservingParagraphs(rawBody)
        if fullText.caseInsensitiveCompare(cleanTitle) == .orderedSame {
            fullText = ""
        }
        if fullText.count > 3500 {
            fullText = String(fullText.prefix(3500))
        }

        let summaryCandidate = stripHTML(currentSummary.isEmpty ? currentContent : currentSummary)
        var summaryText = summaryCandidate.caseInsensitiveCompare(cleanTitle) == .orderedSame ? "" : summaryCandidate
        if summaryText.count > 240 {
            let prefix = String(summaryText.prefix(237))
            if let space = prefix.lastIndex(of: " ") {
                summaryText = String(prefix[..<space]) + "…"
            } else {
                summaryText = prefix + "…"
            }
        }

        let published = EditorialDateParser.parse(currentDate) ?? fallbackDate
        if OnDeviceRSSService.isPromotionalOrJunk(title: cleanTitle, summary: summaryText, url: cleanLink, outletName: source.name) {
            return
        }
        let id = "\(source.id)|\(cleanLink)"

        articles.append(
            RawRSSArticle(
                id: id,
                title: cleanTitle,
                summary: summaryText,
                fullText: fullText,
                url: cleanLink,
                publishedAt: published,
                imageUrl: chosenImage,
                source: source,
                category: category,
                region: region,
                gnewsClusterID: nil,
                gnewsIsLead: false
            )
        )
    }

    private func stripHTMLPreservingParagraphs(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: #"</p\s*>|<br\s*/?>|</div\s*>"#, with: "\n\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let entities: [String: String] = [
            "&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'",
            "&lt;": "<", "&gt;": ">", "&nbsp;": " ", "&rsquo;": "’",
            "&lsquo;": "‘", "&rdquo;": "”", "&ldquo;": "“", "&mdash;": "—", "&ndash;": "–"
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"»\s*LIRE AUSSI\s*[-–—:].*"#, with: " ", options: [.regularExpression, .caseInsensitive])
        let parts = text
            .components(separatedBy: "\n\n")
            .map {
                $0.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
        return parts.joined(separator: "\n\n")
    }

    private func stripHTML(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let entities: [String: String] = [
            "&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'",
            "&lt;": "<", "&gt;": ">", "&nbsp;": " ", "&rsquo;": "’",
            "&lsquo;": "‘", "&rdquo;": "”", "&ldquo;": "“", "&mdash;": "—", "&ndash;": "–"
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"»\s*LIRE AUSSI\s*[-–—:].*"#, with: " ", options: [.regularExpression, .caseInsensitive])
        return text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractHTTPSImage(from html: String) -> String? {
        let pattern = #"https://[^"'\s>]+\.(?:jpg|jpeg|png|webp)(?:\?[^"'\s>]*)?"#
        if let range = html.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
            return ImageURLUpgrader.upgrade(String(html[range]))
        }
        return nil
    }
}

private final class GoogleNewsClusterParser: NSObject, XMLParserDelegate {
    private let region: String
    private let category: String
    private let directory: [String: DirectoryOutlet]
    private let fallbackDate: Date
    private var articles: [RawRSSArticle] = []

    private var insideItem = false
    private var currentElement = ""
    private var currentTitle = ""
    private var currentDescription = ""
    private var currentLink = ""
    private var currentDate = ""

    init(region: String, category: String, directory: [String: DirectoryOutlet], fallbackDate: Date) {
        self.region = region
        self.category = category
        self.directory = directory
        self.fallbackDate = fallbackDate
    }

    func parse(data: Data) -> [RawRSSArticle] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return articles
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = elementName.lowercased()
        currentElement = name
        if name == "item" {
            insideItem = true
            currentTitle = ""
            currentDescription = ""
            currentLink = ""
            currentDate = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard insideItem else { return }
        switch currentElement {
        case "title": currentTitle += string
        case "description": currentDescription += string
        case "link": currentLink += string
        case "pubdate": currentDate += string
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        guard elementName.lowercased() == "item" else { return }
        insideItem = false

        let published = EditorialDateParser.parse(currentDate) ?? fallbackDate
        let clusterID = "gn|\(region)|\(currentLink.hashValue)|\(currentTitle.hashValue)"
        let pattern = #"<a\s+href="([^"]+)"[^>]*>(.*?)</a>\s*(?:&nbsp;|\s)*<font[^>]*>(.*?)</font>"#

        var extracted: [(title: String, link: String, outlet: String)] = []
        if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) {
            let ns = currentDescription as NSString
            let matches = regex.matches(in: currentDescription, range: NSRange(location: 0, length: ns.length))
            for match in matches.prefix(10) {
                let link = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                let title = cleanSimple(ns.substring(with: match.range(at: 2)))
                let outlet = cleanSimple(ns.substring(with: match.range(at: 3)))
                if !title.isEmpty, link.hasPrefix("http"), !outlet.isEmpty {
                    extracted.append((title, link, outlet))
                }
            }
        }

        if extracted.isEmpty {
            let fullTitle = cleanSimple(currentTitle)
            let cleanLink = currentLink.trimmingCharacters(in: .whitespacesAndNewlines)
            if let range = fullTitle.range(of: " - ", options: .backwards), cleanLink.hasPrefix("http") {
                let titlePart = String(fullTitle[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                let outletPart = String(fullTitle[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !titlePart.isEmpty, !outletPart.isEmpty {
                    extracted.append((titlePart, cleanLink, outletPart))
                }
            }
        }

        for (idx, item) in extracted.enumerated() {
            if OnDeviceRSSService.isPromotionalOrJunk(title: item.title, summary: "", url: item.link, outletName: item.outlet) {
                continue
            }
            let source = OnDeviceRSSService.lookupOutlet(item.outlet, in: directory)
            articles.append(
                RawRSSArticle(
                    id: "gn|\(source.id)|\(item.link)",
                    title: item.title,
                    summary: "",
                    fullText: "",
                    url: item.link,
                    publishedAt: published,
                    imageUrl: nil,
                    source: source,
                    category: category,
                    region: region,
                    gnewsClusterID: clusterID,
                    gnewsIsLead: idx == 0
                )
            )
        }
    }

    private func cleanSimple(_ raw: String) -> String {
        raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
