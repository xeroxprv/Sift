import Foundation

enum LiveSearchError: LocalizedError {
    case emptyQuery
    case noCoverageFound

    var errorDescription: String? {
        switch self {
        case .emptyQuery:
            return "Enter a topic to build a Sift brief."
        case .noCoverageFound:
            return "No recent press coverage found for this topic. Try broader keywords."
        }
    }
}

actor LiveTopicSearchService {
    static let shared = LiveTopicSearchService()

    private struct CandidateArticle {
        let title: String
        let summary: String
        let url: String
        let outletName: String
        let sourceURL: String?
        let publishedAt: Date
        let region: String
    }

    private struct WikiContext {
        let extract: String?
        let imageURL: String?
    }

    func searchTopic(query: String, includeFrench: Bool) async throws -> StoryItem {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { throw LiveSearchError.emptyQuery }

        let directory = OnDeviceRSSService.loadOutletDirectory()
        let isFrenchQuery = looksFrench(trimmed)
        let fetchFrench = includeFrench || isFrenchQuery
        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed

        var feedTasks: [(url: String, isBing: Bool, region: String)] = [
            ("https://news.google.com/rss/search?q=\(encoded)&hl=en-US&gl=US&ceid=US:en", false, "global"),
            ("https://www.bing.com/news/search?q=\(encoded)&format=rss&mkt=en-US", true, "global")
        ]
        if fetchFrench {
            feedTasks.append(("https://news.google.com/rss/search?q=\(encoded)&hl=fr&gl=FR&ceid=FR:fr", false, "fr"))
            feedTasks.append(("https://www.bing.com/news/search?q=\(encoded)&format=rss&mkt=fr-FR", true, "fr"))
        }

        async let wikiTask = fetchWikipediaContext(query: trimmed, preferFrench: isFrenchQuery)

        let rawCandidates: [CandidateArticle] = await withTaskGroup(of: [CandidateArticle].self) { group in
            for task in feedTasks {
                group.addTask {
                    await Self.fetchSearchRSS(urlString: task.url, isBing: task.isBing, region: task.region)
                }
            }
            var all: [CandidateArticle] = []
            for await batch in group {
                all.append(contentsOf: batch)
            }
            return all
        }

        let wiki = await wikiTask

        // Deduplicate & map outlets
        var byOutlet: [String: (candidate: CandidateArticle, source: SourceSummary)] = [:]
        var seenNormTitles = Set<String>()

        let sortedRaw = rawCandidates.sorted { a, b in
            let aDirect = !a.url.contains("news.google.com")
            let bDirect = !b.url.contains("news.google.com")
            if aDirect != bDirect { return aDirect }
            return a.publishedAt > b.publishedAt
        }

        for cand in sortedRaw {
            if OnDeviceRSSService.isPromotionalOrJunk(title: cand.title, summary: cand.summary, url: cand.url, outletName: cand.outletName) {
                continue
            }
            let normTitle = cand.title.lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            if !normTitle.isEmpty && seenNormTitles.contains(normTitle) { continue }

            let src = OnDeviceRSSService.lookupOutlet(cand.outletName, sourceURL: cand.sourceURL ?? cand.url, in: directory)
            let outletKey = src.name.lowercased()
            if byOutlet[outletKey] != nil { continue }

            seenNormTitles.insert(normTitle)
            byOutlet[outletKey] = (cand, src)
        }

        guard !byOutlet.isEmpty else {
            throw LiveSearchError.noCoverageFound
        }

        let selectedPairs = selectDiverseArticles(Array(byOutlet.values), maxCount: 16)
        let dominantRegion = isFrenchQuery ? "fr" : (selectedPairs.filter { $0.candidate.region == "fr" }.count > selectedPairs.count / 2 ? "fr" : "global")

        let directURLs = Array(
            selectedPairs
                .map(\.candidate.url)
                .filter { !$0.contains("news.google.com") }
                .prefix(2)
                .compactMap { URL(string: $0) }
        )

        var extractedParagraphs: [String] = []
        var discoveredHDImage: String?
        var extractedPrimary: [PrimarySourceItem] = []

        if !directURLs.isEmpty {
            await withTaskGroup(of: (paragraphs: [String], ogImage: String?, primarySources: [PrimarySourceItem]).self) { group in
                for url in directURLs {
                    group.addTask {
                        await StoryBriefService.fetchAndExtract(from: url)
                    }
                }
                for await batch in group {
                    extractedParagraphs.append(contentsOf: batch.paragraphs)
                    if discoveredHDImage == nil, let og = batch.ogImage {
                        discoveredHDImage = og
                    }
                    for item in batch.primarySources where extractedPrimary.count < 4 && !extractedPrimary.contains(where: { $0.url == item.url }) {
                        extractedPrimary.append(item)
                    }
                }
            }
        }

        let imageURL = discoveredHDImage ?? wiki.imageURL

        let articles: [ArticleItem] = selectedPairs.map { pair in
            ArticleItem(
                id: "live|\(pair.source.id)|\(pair.candidate.url.hashValue)",
                title: pair.candidate.title,
                summary: pair.candidate.summary,
                url: pair.candidate.url,
                publishedAt: EditorialDateParser.isoString(from: pair.candidate.publishedAt),
                imageUrl: nil,
                source: pair.source
            )
        }

        let lead = articles[0]
        let leftCount = articles.filter { $0.source.bias.bucket == .left }.count
        let centerCount = articles.filter { $0.source.bias.bucket == .center }.count
        let rightCount = articles.filter { $0.source.bias.bucket == .right }.count
        let total = articles.count
        let leftShare = Double(leftCount) / Double(max(1, total))
        let centerShare = Double(centerCount) / Double(max(1, total))
        let rightShare = Double(rightCount) / Double(max(1, total))

        var isBlindspot = false
        var blindspotLabel: String?
        if total >= 4 {
            if leftCount == 0 && rightShare >= 0.5 {
                isBlindspot = true
                blindspotLabel = "Low Left Coverage"
            } else if rightCount == 0 && leftShare >= 0.5 {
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

        // Assemble multi-paragraph brief
        var resumeParas: [String] = []
        var seenSigs = Set<String>()
        let snippetCandidates = extractedParagraphs + selectedPairs.map(\.candidate.summary).filter { $0.count >= 45 }
        for para in snippetCandidates {
            let clean = para.trimmingCharacters(in: .whitespacesAndNewlines)
            guard clean.count >= 45 else { continue }
            let sig = String(clean.lowercased().prefix(55))
            if seenSigs.insert(sig).inserted {
                resumeParas.append(clean)
            }
            if resumeParas.count >= 3 { break }
        }

        if resumeParas.isEmpty {
            let topOutlets = articles.prefix(3).map(\.source.name).joined(separator: ", ")
            let intro = dominantRegion == "fr"
                ? "Dossier en direct sur « \(trimmed) » regroupant \(articles.count) articles récents publiés notamment par \(topOutlets)."
                : "Live Sift dossier on “\(trimmed)” synthesizing \(articles.count) recent reports from \(topOutlets) and international press."
            resumeParas.append(intro)
        }

        if let wikiExtract = wiki.extract, !wikiExtract.isEmpty, resumeParas.count < 3 {
            resumeParas.append(wikiExtract)
        }

        if resumeParas.count < 3 && articles.count >= 2 {
            let headlineDigest = articles.prefix(3).map { "\($0.source.name) (« \($0.title) »)" }.joined(separator: " ; ")
            let headlineDigestEN = articles.prefix(3).map { "\($0.source.name) (“\($0.title)”)" }.joined(separator: "; ")
            resumeParas.append(
                dominantRegion == "fr"
                    ? "Principaux angles suivis : \(headlineDigest)."
                    : "Key developments highlighted across outlets: \(headlineDigestEN)."
            )
        }

        let summaryText = resumeParas.first ?? (lead.summary.isEmpty ? lead.title : lead.summary)

        // Chronological Story So Far timeline
        let chronological = articles.sorted { $0.parsedDate < $1.parsedDate }
        var timeline: [TimelineMilestone]? = nil
        if chronological.count >= 2 {
            var picks: [ArticleItem] = [chronological[0]]
            if chronological.count >= 3 {
                picks.append(chronological[chronological.count / 2])
            }
            picks.append(chronological[chronological.count - 1])
            var dedupTimeline: [TimelineMilestone] = []
            var seenDates = Set<String>()
            for art in picks {
                let key = "\(art.source.name)|\(art.title)"
                if seenDates.insert(key).inserted {
                    dedupTimeline.append(
                        TimelineMilestone(
                            dateLabel: art.publishedDisplay,
                            text: art.title,
                            outlet: art.source.name
                        )
                    )
                }
            }
            if dedupTimeline.count >= 2 {
                timeline = dedupTimeline
            }
        }

        let primarySources = StoryEnrichmentAnalyzer.detectReferencedPrimarySources(
            title: trimmed,
            summary: summaryText,
            paragraphs: resumeParas,
            existing: extractedPrimary
        )
        let countryPerspectives = StoryEnrichmentAnalyzer.countryPerspectives(for: articles, isFrench: dominantRegion == "fr")

        let baseStory = StoryItem(
            id: "live-\(abs(trimmed.lowercased().hashValue))-\(Int(Date().timeIntervalSince1970))",
            title: "\(trimmed) — Live Sift Brief",
            summary: summaryText,
            resume: resumeParas,
            category: "world",
            region: dominantRegion,
            publishedAt: lead.publishedAt,
            imageUrl: imageURL,
            leadSource: lead.source,
            articles: articles,
            biasBreakdown: breakdown,
            perspective: nil,
            visionComparison: nil,
            timeline: timeline,
            framingComparison: nil,
            countryPerspectives: countryPerspectives,
            primarySources: primarySources.isEmpty ? nil : primarySources,
            isLiveSearch: true
        )

        let vision = VisionAnalysisService.fallbackVision(for: baseStory, briefParagraphs: resumeParas)
        let framing = StoryEnrichmentAnalyzer.framingComparison(for: baseStory)

        return StoryItem(
            id: baseStory.id,
            title: baseStory.title,
            summary: baseStory.summary,
            resume: baseStory.resume,
            category: baseStory.category,
            region: baseStory.region,
            publishedAt: baseStory.publishedAt,
            imageUrl: baseStory.imageUrl,
            leadSource: baseStory.leadSource,
            articles: baseStory.articles,
            biasBreakdown: baseStory.biasBreakdown,
            perspective: baseStory.perspective,
            visionComparison: vision,
            timeline: baseStory.timeline,
            framingComparison: framing,
            countryPerspectives: countryPerspectives,
            primarySources: primarySources.isEmpty ? nil : primarySources,
            isLiveSearch: true
        )
    }

    private func selectDiverseArticles(
        _ pairs: [(candidate: CandidateArticle, source: SourceSummary)],
        maxCount: Int
    ) -> [(candidate: CandidateArticle, source: SourceSummary)] {
        var chosen: [(candidate: CandidateArticle, source: SourceSummary)] = []
        var usedKeys = Set<String>()

        let prioritized = pairs.sorted { a, b in
            let aDirect = !a.candidate.url.contains("news.google.com")
            let bDirect = !b.candidate.url.contains("news.google.com")
            if aDirect != bDirect { return aDirect }
            return a.candidate.publishedAt > b.candidate.publishedAt
        }

        // 1. Seed Left, Center, Right + distinct countries
        for bucket in [BiasBucket.center, .left, .right] {
            if let match = prioritized.first(where: { $0.source.bias.bucket == bucket && !usedKeys.contains($0.source.name) }) {
                usedKeys.insert(match.source.name)
                chosen.append(match)
            }
        }
        var seenCountries = Set(chosen.compactMap { $0.source.country })
        for item in prioritized where chosen.count < maxCount {
            if let c = item.source.country, !seenCountries.contains(c), !usedKeys.contains(item.source.name) {
                seenCountries.insert(c)
                usedKeys.insert(item.source.name)
                chosen.append(item)
            }
        }
        for item in prioritized where chosen.count < maxCount {
            if !usedKeys.contains(item.source.name) {
                usedKeys.insert(item.source.name)
                chosen.append(item)
            }
        }
        return chosen
    }

    private func looksFrench(_ query: String) -> Bool {
        let lower = query.lowercased()
        if lower.rangeOfCharacter(from: CharacterSet(charactersIn: "éèêëàâçùûôîï")) != nil {
            return true
        }
        let cues = ["france", "macron", "paris", "assemblée", "sénat", "retraite", "loi ", "budget", "gouvernement"]
        return cues.contains { lower.contains($0) }
    }

    private static func fetchSearchRSS(urlString: String, isBing: Bool, region: String) async -> [CandidateArticle] {
        guard let url = URL(string: urlString) else { return [] }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 7.0)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return []
            }
            let parser = SearchRSSParser(isBing: isBing, region: region)
            return parser.parse(data: data)
        } catch {
            return []
        }
    }

    private func fetchWikipediaContext(query: String, preferFrench: Bool) async -> WikiContext {
        let lang = preferFrench ? "fr" : "en"
        guard let encodedQ = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let searchURL = URL(string: "https://\(lang).wikipedia.org/w/api.php?action=query&list=search&srsearch=\(encodedQ)&format=json&srlimit=1") else {
            return WikiContext(extract: nil, imageURL: nil)
        }

        do {
            let (data, _) = try await URLSession.shared.data(from: searchURL)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let queryDict = json["query"] as? [String: Any],
                  let searchArr = queryDict["search"] as? [[String: Any]],
                  let firstTitle = searchArr.first?["title"] as? String else {
                return WikiContext(extract: nil, imageURL: nil)
            }

            let titleSlug = firstTitle.replacingOccurrences(of: " ", with: "_")
            guard let encodedTitle = titleSlug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let summaryURL = URL(string: "https://\(lang).wikipedia.org/api/rest_v1/page/summary/\(encodedTitle)") else {
                return WikiContext(extract: nil, imageURL: nil)
            }

            let (sumData, _) = try await URLSession.shared.data(from: summaryURL)
            guard let sumJSON = try JSONSerialization.jsonObject(with: sumData) as? [String: Any] else {
                return WikiContext(extract: nil, imageURL: nil)
            }

            let extract = sumJSON["extract"] as? String
            let origImg = (sumJSON["originalimage"] as? [String: Any])?["source"] as? String
            let thumbImg = (sumJSON["thumbnail"] as? [String: Any])?["source"] as? String
            return WikiContext(extract: extract, imageURL: origImg ?? thumbImg)
        } catch {
            return WikiContext(extract: nil, imageURL: nil)
        }
    }

    private final class SearchRSSParser: NSObject, XMLParserDelegate {
        private let isBing: Bool
        private let region: String
        private var items: [CandidateArticle] = []

        private var insideItem = false
        private var currentElement = ""
        private var currentTitle = ""
        private var currentDescription = ""
        private var currentLink = ""
        private var currentDate = ""
        private var currentSourceName = ""
        private var currentSourceURL = ""

        init(isBing: Bool, region: String) {
            self.isBing = isBing
            self.region = region
        }

        func parse(data: Data) -> [CandidateArticle] {
            let parser = XMLParser(data: data)
            parser.delegate = self
            parser.parse()
            return items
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
                currentSourceName = ""
                currentSourceURL = ""
            } else if insideItem && name == "source" {
                currentSourceURL = attributeDict["url"] ?? ""
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard insideItem else { return }
            switch currentElement {
            case "title": currentTitle += string
            case "description": currentDescription += string
            case "link": currentLink += string
            case "pubdate": currentDate += string
            case "source", "news:source": currentSourceName += string
            default: break
            }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            guard elementName.lowercased() == "item" else { return }
            insideItem = false

            var title = cleanText(currentTitle)
            var link = currentLink.trimmingCharacters(in: .whitespacesAndNewlines)
            var outlet = cleanText(currentSourceName)
            let summary = isBing ? cleanText(currentDescription) : ""

            if isBing, let decoded = extractBingTargetURL(from: link) {
                link = decoded
            }
            if outlet.isEmpty, let splitRange = title.range(of: " - ", options: .backwards) {
                outlet = String(title[splitRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                title = String(title[..<splitRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if outlet.isEmpty, let host = URL(string: link)?.host {
                outlet = host.replacingOccurrences(of: "www.", with: "")
            }

            guard !title.isEmpty, link.hasPrefix("http"), !outlet.isEmpty else { return }
            let published = EditorialDateParser.parse(currentDate) ?? Date()

            items.append(
                CandidateArticle(
                    title: title,
                    summary: summary,
                    url: link,
                    outletName: outlet,
                    sourceURL: currentSourceURL.isEmpty ? nil : currentSourceURL,
                    publishedAt: published,
                    region: region
                )
            )
        }

        private func extractBingTargetURL(from apiclickURL: String) -> String? {
            guard let comps = URLComponents(string: apiclickURL),
                  let val = comps.queryItems?.first(where: { $0.name == "url" })?.value,
                  val.hasPrefix("http") else {
                return nil
            }
            return val
        }

        private func cleanText(_ raw: String) -> String {
            raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&quot;", with: "\"")
                .replacingOccurrences(of: "&#39;", with: "'")
                .replacingOccurrences(of: "&apos;", with: "'")
                .replacingOccurrences(of: "&nbsp;", with: " ")
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
