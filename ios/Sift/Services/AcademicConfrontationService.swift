import Foundation

#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, *)
@Generable
private struct GeneratedConfrontation {
    @Guide(description: "Exactly one of: supported, nuanced, contested, overstated — evaluating how the news media coverage holds up against the retrieved academic studies and books.")
    var verdict: String

    @Guide(description: "2 crisp sentences summarizing what the news media coverage claims, assumes, or emphasizes.")
    var mediaStanceSummary: String

    @Guide(description: "2-3 crisp sentences synthesizing what the retrieved studies, meta-analyses, reports, and scholars actually find, citing authors and years like (Author, Year).")
    var researchConsensusSummary: String

    @Guide(description: "First key nuance, empirical condition, or omission missing from the media headlines.")
    var nuance1: String

    @Guide(description: "Second key nuance, time-horizon difference, or trade-off shown in the research.")
    var nuance2: String

    @Guide(description: "Third methodological caveat, scope limit, or point of scholarly disagreement.")
    var nuance3: String
}
#endif

enum ResearchConfrontationError: LocalizedError {
    case emptyQuery
    case noLiteratureFound

    var errorDescription: String? {
        switch self {
        case .emptyQuery:
            return "Enter a topic or policy concept to query academic literature."
        case .noLiteratureFound:
            return "No matching studies or books found. Try editing the research query into broader economic, social, or scientific terms."
        }
    }
}

actor AcademicConfrontationService {
    static let shared = AcademicConfrontationService()

    private var memoryCache: [String: ResearchConfrontationReport] = [:]
    private var hasLoadedDiskCache = false

    private static let queryStopWords: Set<String> = [
        "that", "this", "with", "from", "have", "will", "what", "when", "where", "which",
        "about", "after", "amid", "into", "over", "says", "said", "warn", "warns", "slams",
        "slam", "more", "than", "their", "there", "they", "were", "been", "being", "also",
        "could", "would", "should", "live", "updates", "breaking", "latest", "report", "reports",
        "news", "today", "year", "years", "bill", "deal", "talks", "trump", "biden", "macron",
        "starmer", "merz", "dans", "pour", "avec", "plus", "vous", "nous", "elles", "sont",
        "cette", "apres", "après", "avant", "contre", "fait", "face", "comme", "entre", "sous",
        "tout", "tous", "tres", "très", "selon", "annonce", "accuse", "crise", "etat", "état"
    ]

    private static let conceptBridges: [(trigger: String, englishTerms: String)] = [
        ("droits de douane", "tariffs trade consumer prices"),
        ("tarifs douaniers", "tariffs trade consumer prices"),
        ("tariff", "tariffs trade inflation"),
        ("mercosur", "Mercosur EU trade agriculture"),
        ("smic", "minimum wage employment"),
        ("salaire minimum", "minimum wage employment"),
        ("retraites", "pension reform labor supply"),
        ("retraite", "pension reform retirement age"),
        ("immigration", "immigration labor market fiscal impact"),
        ("migrant", "migration labor market integration"),
        ("pouvoir d'achat", "inflation household purchasing power"),
        ("inflation", "inflation monetary policy prices"),
        ("dette", "public debt fiscal consolidation"),
        ("déficit", "fiscal deficit public spending"),
        ("budget", "fiscal policy government spending"),
        ("impôt", "taxation inequality redistribution"),
        ("fiscalité", "tax policy inequality"),
        ("nucléaire", "nuclear energy electricity decarbonization"),
        ("climat", "climate policy carbon emissions"),
        ("carbone", "carbon pricing emissions"),
        ("logement", "housing supply rent control affordability"),
        ("loyer", "rent affordability housing market"),
        ("éducation", "education inequality student achievement"),
        ("école", "schooling inequality education"),
        ("santé", "healthcare outcomes public health"),
        ("hôpital", "hospital funding healthcare outcomes"),
        ("grève", "labor strikes collective bargaining"),
        ("syndicat", "labor unions wages"),
        ("intelligence artificielle", "artificial intelligence labor productivity"),
        ("chômage", "unemployment labor market policy"),
        ("criminalité", "crime deterrence policing"),
        ("insécurité", "crime policing deterrence"),
        ("réseaux sociaux", "social media polarization mental health"),
        ("central bank", "monetary policy central bank interest rates"),
        ("interest rate", "monetary policy interest rates inflation"),
        ("bce", "European Central Bank monetary policy"),
        ("fed", "Federal Reserve monetary policy")
    ]

    nonisolated static func buildAcademicQuery(for story: StoryItem) -> String {
        let combined = "\(story.title) \(story.summary) \((story.resume ?? []).first ?? "")".lowercased()

        var bridgedTokens: [String] = []
        for bridge in conceptBridges where combined.contains(bridge.trigger) {
            for tok in bridge.englishTerms.components(separatedBy: " ") where !tok.isEmpty {
                if !bridgedTokens.contains(where: { $0.caseInsensitiveCompare(tok) == .orderedSame }) {
                    bridgedTokens.append(tok)
                }
            }
            if bridgedTokens.count >= 5 { break }
        }

        let cleanTitleWords = story.title
            .folding(options: .diacriticInsensitive, locale: .current)
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { w in
                w.count >= 4 && !queryStopWords.contains(w) && Int(w) == nil
            }

        for w in cleanTitleWords where bridgedTokens.count < 5 {
            if !bridgedTokens.contains(where: { $0.caseInsensitiveCompare(w) == .orderedSame }) {
                bridgedTokens.append(w)
            }
        }

        if bridgedTokens.isEmpty {
            return cleanTitleWords.prefix(4).joined(separator: " ")
        }
        return bridgedTokens.prefix(5).joined(separator: " ")
    }

    func cachedReport(for storyId: String) -> ResearchConfrontationReport? {
        loadDiskCacheIfNeeded()
        if let auto = memoryCache["\(storyId)|auto"] {
            return auto
        }
        return memoryCache.first(where: { $0.key.hasPrefix("\(storyId)|") })?.value
    }

    func confront(story: StoryItem, customQuery: String? = nil) async throws -> ResearchConfrontationReport {
        loadDiskCacheIfNeeded()
        let rawQuery = (customQuery ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedQuery = rawQuery.isEmpty ? Self.buildAcademicQuery(for: story) : rawQuery
        guard resolvedQuery.count >= 2 else { throw ResearchConfrontationError.emptyQuery }

        let cacheKey = "\(story.id)|\(rawQuery.isEmpty ? "auto" : rawQuery.lowercased())"
        if let cached = memoryCache[cacheKey] {
            return cached
        }

        async let metaWorksTask = fetchOpenAlexWorks(query: "\(resolvedQuery) meta-analysis systematic review", filter: "has_abstract:true,type:article|review", perPage: 6, forceMetaHint: true)
        async let citedWorksTask = fetchOpenAlexWorks(query: resolvedQuery, filter: "has_abstract:true,type:article|review|book|report,cited_by_count:>3", perPage: 12, forceMetaHint: false)
        async let crossRefTask = fetchCrossRefWorks(query: resolvedQuery, rows: 5)
        async let openLibTask = fetchOpenLibraryBooks(query: resolvedQuery, limit: 5)

        var candidates = await metaWorksTask + citedWorksTask + crossRefTask + openLibTask

        // Fallback OpenAlex pass if strict cited filter yielded too little
        if candidates.count < 4 {
            let fallbackWorks = await fetchOpenAlexWorks(query: resolvedQuery, filter: "has_abstract:true,type:article|review|book|report|preprint", perPage: 8, forceMetaHint: false)
            candidates.append(contentsOf: fallbackWorks)
        }

        let ranked = rankAndSelectWorks(candidates, query: resolvedQuery, limit: 8)
        guard !ranked.isEmpty else {
            throw ResearchConfrontationError.noLiteratureFound
        }

        let report = await buildReport(for: story, query: resolvedQuery, works: ranked)
        memoryCache[cacheKey] = report
        if rawQuery.isEmpty {
            memoryCache["\(story.id)|auto"] = report
        }
        saveDiskCache()
        return report
    }

    // MARK: - OpenAlex

    private func fetchOpenAlexWorks(query: String, filter: String, perPage: Int, forceMetaHint: Bool) async -> [AcademicWorkItem] {
        var comps = URLComponents(string: "https://api.openalex.org/works")
        comps?.queryItems = [
            URLQueryItem(name: "search", value: query),
            URLQueryItem(name: "filter", value: filter),
            URLQueryItem(name: "per-page", value: String(perPage)),
            URLQueryItem(name: "mailto", value: "sift@example.org")
        ]
        guard let url = comps?.url else { return [] }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8.0)
        req.setValue("SiftNewsReader/1.0 (mailto:sift@example.org)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return []
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]] else {
                return []
            }

            return results.compactMap { work -> AcademicWorkItem? in
                guard let rawTitle = work["title"] as? String else { return nil }
                let title = cleanWhitespace(rawTitle)
                guard title.count >= 6 else { return nil }

                let invIdx = work["abstract_inverted_index"] as? [String: [Int]]
                let abstract = reconstructAbstract(from: invIdx)
                let typeStr = (work["type"] as? String ?? "").lowercased()
                let citations = work["cited_by_count"] as? Int ?? 0
                let year = work["publication_year"] as? Int

                let authorships = work["authorships"] as? [[String: Any]] ?? []
                let authorNames = authorships.prefix(3).compactMap { ($0["author"] as? [String: Any])?["display_name"] as? String }
                let authors = authorNames.isEmpty ? "Scholarly Author" : (authorsString(names: authorNames, totalCount: authorships.count))

                var institution: String?
                if let firstAuth = authorships.first,
                   let insts = firstAuth["institutions"] as? [[String: Any]],
                   let instName = insts.first?["display_name"] as? String {
                    institution = instName
                } else if let sourceVenue = ((work["primary_location"] as? [String: Any])?["source"] as? [String: Any])?["display_name"] as? String {
                    institution = sourceVenue
                }

                let fieldRaw = (((work["primary_topic"] as? [String: Any])?["field"] as? [String: Any])?["display_name"] as? String) ?? ""
                let discipline = mapDiscipline(field: fieldRaw, title: title, abstract: abstract)

                let lowerCombined = "\(title) \(abstract)".lowercased()
                let instLower = (institution ?? "").lowercased()
                let tier: AcademicWorkTier
                if forceMetaHint || typeStr == "review" || lowerCombined.contains("meta-analysis") || lowerCombined.contains("systematic review") || lowerCombined.contains("méta-analyse") {
                    tier = .metaAnalysis
                } else if typeStr == "book" || typeStr == "monograph" {
                    tier = .scholarlyBook
                } else if typeStr == "report" || typeStr == "preprint" || instLower.contains("nber") || instLower.contains("national bureau of economic research") || instLower.contains("imf") || instLower.contains("oecd") || instLower.contains("world bank") || instLower.contains("cepr") || instLower.contains("brookings") || instLower.contains("iza") {
                    tier = .policyReport
                } else {
                    tier = .empiricalStudy
                }

                let doi = (work["doi"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let landing = ((work["primary_location"] as? [String: Any])?["landing_page_url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let oaID = (work["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let canonicalURL = [doi, landing, oaID].compactMap { $0 }.first { $0.hasPrefix("https://") } ?? ""
                guard !canonicalURL.isEmpty else { return nil }

                let oaURL = ((work["open_access"] as? [String: Any])?["oa_url"] as? String)
                    ?? ((work["best_oa_location"] as? [String: Any])?["pdf_url"] as? String)
                let validPDF = (oaURL?.hasPrefix("https://") == true && oaURL != canonicalURL) ? oaURL : nil

                let keyFinding = extractKeyFinding(from: abstract, fallbackTitle: title)
                guard !keyFinding.isEmpty else { return nil }

                return AcademicWorkItem(
                    id: "oa|\(canonicalURL)",
                    title: title,
                    authors: authors,
                    institution: institution,
                    year: year,
                    tier: tier,
                    discipline: discipline,
                    citationCount: citations,
                    keyFinding: keyFinding,
                    url: canonicalURL,
                    pdfURL: validPDF
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - CrossRef

    private func fetchCrossRefWorks(query: String, rows: Int) async -> [AcademicWorkItem] {
        var comps = URLComponents(string: "https://api.crossref.org/works")
        comps?.queryItems = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "rows", value: String(rows)),
            URLQueryItem(name: "filter", value: "type:report,type:monograph,type:book,type:journal-article")
        ]
        guard let url = comps?.url else { return [] }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8.0)
        req.setValue("SiftNewsReader/1.0 (mailto:sift@example.org)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return []
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let msg = json["message"] as? [String: Any],
                  let items = msg["items"] as? [[String: Any]] else {
                return []
            }

            return items.compactMap { item -> AcademicWorkItem? in
                guard let titles = item["title"] as? [String], let rawTitle = titles.first else { return nil }
                let title = cleanWhitespace(rawTitle)
                guard title.count >= 6 else { return nil }

                let rawAbs = (item["abstract"] as? String ?? "")
                    .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                let abstract = cleanWhitespace(rawAbs)
                guard abstract.count >= 45 else { return nil }

                let authorList = item["author"] as? [[String: Any]] ?? []
                let names = authorList.prefix(3).compactMap { a -> String? in
                    let g = a["given"] as? String ?? ""
                    let f = a["family"] as? String ?? ""
                    let full = "\(g) \(f)".trimmingCharacters(in: .whitespaces)
                    return full.isEmpty ? nil : full
                }
                let authors = names.isEmpty ? ((item["publisher"] as? String) ?? "Research Institution") : authorsString(names: names, totalCount: authorList.count)
                let institution = (item["container-title"] as? [String])?.first ?? (item["publisher"] as? String)

                var year: Int?
                if let issued = (item["issued"] as? [String: Any])?["date-parts"] as? [[Int]],
                   let firstYear = issued.first?.first {
                    year = firstYear
                }

                let typeStr = (item["type"] as? String ?? "").lowercased()
                let tier: AcademicWorkTier
                if title.lowercased().contains("meta-analysis") || title.lowercased().contains("systematic review") {
                    tier = .metaAnalysis
                } else if typeStr.contains("book") || typeStr == "monograph" {
                    tier = .scholarlyBook
                } else if typeStr == "report" {
                    tier = .policyReport
                } else {
                    tier = .empiricalStudy
                }

                guard let doi = item["DOI"] as? String, !doi.isEmpty else { return nil }
                let canonicalURL = "https://doi.org/\(doi)"
                let citations = item["is-referenced-by-count"] as? Int ?? 0

                return AcademicWorkItem(
                    id: "cr|\(doi)",
                    title: title,
                    authors: authors,
                    institution: institution,
                    year: year,
                    tier: tier,
                    discipline: mapDiscipline(field: "", title: title, abstract: abstract),
                    citationCount: citations,
                    keyFinding: extractKeyFinding(from: abstract, fallbackTitle: title),
                    url: canonicalURL,
                    pdfURL: nil
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Open Library Books

    private func fetchOpenLibraryBooks(query: String, limit: Int) async -> [AcademicWorkItem] {
        var comps = URLComponents(string: "https://openlibrary.org/search.json")
        comps?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "fields", value: "key,title,author_name,first_publish_year,edition_count,subject,publisher")
        ]
        guard let url = comps?.url else { return [] }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8.0)
        req.setValue("SiftNewsReader/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return []
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let docs = json["docs"] as? [[String: Any]] else {
                return []
            }

            return docs.compactMap { doc -> AcademicWorkItem? in
                guard let key = doc["key"] as? String,
                      let rawTitle = doc["title"] as? String,
                      let authorsArr = doc["author_name"] as? [String], !authorsArr.isEmpty else {
                    return nil
                }
                let title = cleanWhitespace(rawTitle)
                let editionCount = doc["edition_count"] as? Int ?? 1
                let year = doc["first_publish_year"] as? Int
                let subjects = (doc["subject"] as? [String] ?? []).prefix(3).joined(separator: ", ")
                let publisher = (doc["publisher"] as? [String])?.first
                let authors = authorsString(names: Array(authorsArr.prefix(2)), totalCount: authorsArr.count)
                let urlStr = "https://openlibrary.org\(key)"

                let keyFinding = subjects.isEmpty
                    ? "Monograph published across \(editionCount) edition\(editionCount == 1 ? "" : "s") examining structural drivers behind \(title)."
                    : "Published work (\(editionCount) edition\(editionCount == 1 ? "" : "s")) covering \(subjects)."

                return AcademicWorkItem(
                    id: "ol|\(key)",
                    title: title,
                    authors: authors,
                    institution: publisher,
                    year: year,
                    tier: .scholarlyBook,
                    discipline: mapDiscipline(field: subjects, title: title, abstract: subjects),
                    citationCount: editionCount * 12,
                    keyFinding: keyFinding,
                    url: urlStr,
                    pdfURL: nil
                )
            }
        } catch {
            return []
        }
    }

    // MARK: - Helpers & Ranking

    private func reconstructAbstract(from inverted: [String: [Int]]?) -> String {
        guard let inverted, !inverted.isEmpty else { return "" }
        var maxIdx = 0
        for positions in inverted.values {
            if let m = positions.max(), m > maxIdx { maxIdx = m }
        }
        let cappedMax = min(maxIdx, 420)
        var words = Array(repeating: "", count: cappedMax + 1)
        for (word, positions) in inverted {
            for pos in positions where pos >= 0 && pos <= cappedMax {
                words[pos] = word
            }
        }
        return cleanWhitespace(words.filter { !$0.isEmpty }.joined(separator: " "))
    }

    private func extractKeyFinding(from abstract: String, fallbackTitle: String) -> String {
        let clean = cleanWhitespace(abstract)
        guard !clean.isEmpty else { return fallbackTitle }
        let sentences = clean.components(separatedBy: ". ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 30 }
        guard !sentences.isEmpty else { return String(clean.prefix(260)) }

        let findingCues = ["find", "show", "evidence", "effect", "impact", "suggest", "associate", "increase", "reduce", "however", "conclude", "meta-analysis", "estimate", "result"]
        let scored = sentences.enumerated().map { idx, s -> (idx: Int, score: Int, text: String) in
            let low = s.lowercased()
            let hits = findingCues.filter { low.contains($0) }.count
            return (idx, hits * 3 + (idx > 0 ? 1 : 0), s)
        }
        let bestIdxs = Set(scored.sorted { $0.score > $1.score }.prefix(2).map(\.idx))
        let chosen = sentences.enumerated()
            .filter { bestIdxs.contains($0.offset) }
            .map { $0.element.hasSuffix(".") || $0.element.hasSuffix("?") ? $0.element : "\($0.element)." }
            .joined(separator: " ")

        if chosen.count > 280 {
            let cut = String(chosen.prefix(276))
            if let sp = cut.lastIndex(of: " ") {
                return String(cut[..<sp]) + "…"
            }
            return cut + "…"
        }
        return chosen
    }

    private func mapDiscipline(field: String, title: String, abstract: String) -> String {
        let hay = "\(field) \(title) \(abstract)".lowercased()
        if hay.contains("econom") || hay.contains("financ") || hay.contains("tariff") || hay.contains("inflation") || hay.contains("wage") || hay.contains("fiscal") || hay.contains("trade") {
            return "Economics"
        }
        if hay.contains("sociolog") || hay.contains("inequalit") || hay.contains("demograph") || hay.contains("housing") || hay.contains("migration") {
            return "Sociology"
        }
        if hay.contains("medicin") || hay.contains("health") || hay.contains("epidemiolog") || hay.contains("clinical") || hay.contains("vaccine") {
            return "Public Health"
        }
        if hay.contains("climate") || hay.contains("environment") || hay.contains("carbon") || hay.contains("energy") || hay.contains("ecolog") {
            return "Climate & Energy"
        }
        if hay.contains("politic") || hay.contains("elect") || hay.contains("parliam") || hay.contains("treaty") || hay.contains("diplom") {
            return "Political Science"
        }
        if hay.contains("psycholog") || hay.contains("mental") || hay.contains("cognit") {
            return "Psychology"
        }
        if hay.contains("computer") || hay.contains("artificial intelligence") || hay.contains("machine learning") {
            return "AI & Computing"
        }
        if hay.contains("law") || hay.contains("legal") || hay.contains("constitut") || hay.contains("court") {
            return "Law & Policy"
        }
        return field.isEmpty ? "Empirical Science" : field
    }

    private func rankAndSelectWorks(_ works: [AcademicWorkItem], query: String, limit: Int) -> [AcademicWorkItem] {
        let qTokens = Set(
            query.lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { $0.count >= 3 }
        )

        var seenTitles = Set<String>()
        var scored: [(score: Double, item: AcademicWorkItem)] = []

        for item in works {
            let normTitle = item.title.lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            guard !normTitle.isEmpty, seenTitles.insert(normTitle).inserted else { continue }

            let hay = "\(item.title) \(item.keyFinding)".lowercased()
            let hits = qTokens.filter { hay.contains($0) }.count
            guard hits >= 1 || qTokens.isEmpty else { continue }

            let overlap = qTokens.isEmpty ? 0.5 : Double(hits) / Double(qTokens.count)
            let tierBonus: Double
            switch item.tier {
            case .metaAnalysis: tierBonus = 2.6
            case .empiricalStudy: tierBonus = 1.9
            case .policyReport: tierBonus = 1.8
            case .scholarlyBook: tierBonus = 1.2
            }
            let citeScore = log10(Double(max(1, item.citationCount + 1)))
            let recencyBonus = (item.year ?? 2000) >= 2020 ? 0.6 : 0.0
            let totalScore = overlap * 3.2 + tierBonus + citeScore * 0.7 + recencyBonus
            scored.append((totalScore, item))
        }

        let sorted = scored.sorted { $0.score > $1.score }.map(\.item)
        var finalList: [AcademicWorkItem] = []
        var bookCount = 0
        for item in sorted {
            if item.tier == .scholarlyBook {
                if bookCount >= 2 { continue }
                bookCount += 1
            }
            finalList.append(item)
            if finalList.count >= limit { break }
        }
        return finalList
    }

    // MARK: - Confrontation Synthesis

    private func buildReport(for story: StoryItem, query: String, works: [AcademicWorkItem]) async -> ResearchConfrontationReport {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability,
               let aiReport = await synthesizeWithAppleIntelligence(story: story, query: query, works: works) {
                return aiReport
            }
        }
        #endif

        return buildDeterministicReport(story: story, query: query, works: works)
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private func synthesizeWithAppleIntelligence(story: StoryItem, query: String, works: [AcademicWorkItem]) async -> ResearchConfrontationReport? {
        let isFrench = story.region == "fr"
        let langHint = isFrench ? "Respond strictly in French." : "Respond strictly in English."
        let mediaText = ([story.title, story.summary] + (story.resume ?? []).prefix(2)).joined(separator: " ").prefix(900)
        let literatureLines = works.prefix(6).map { w in
            "- [\(w.tier.badge) | \(w.discipline)] \(w.authors) (\(w.year.map(String.init) ?? "n.d.")): \"\(w.title)\" — \(w.keyFinding)"
        }.joined(separator: "\n")

        let session = LanguageModelSession(
            instructions: """
            You are an academic research analyst confronting breaking news media framing against peer-reviewed studies, meta-analyses, reports, and scholarly books.
            Ground EVERY statement strictly in the provided media summary and retrieved works—cite scholars like (Author, Year). Never invent studies. \(langHint)
            """
        )

        let prompt = """
        News Story (\(story.leadSource.name)): \(story.title)
        Media Brief: \(mediaText)
        Research Query: \(query)

        Retrieved Academic Literature:
        \(literatureLines)

        Confront the media stance with the retrieved literature, state whether evidence supports, nuances, contests, or contradicts the headlines, and list 3 key nuances or omissions.
        """

        do {
            let res = try await session.respond(to: prompt, generating: GeneratedConfrontation.self)
            let rawV = res.content.verdict.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let verdict = ResearchAlignmentVerdict(rawValue: rawV) ?? .nuanced
            let mediaStance = cleanWhitespace(res.content.mediaStanceSummary)
            let researchConsensus = cleanWhitespace(res.content.researchConsensusSummary)
            let nuances = [res.content.nuance1, res.content.nuance2, res.content.nuance3]
                .map { cleanWhitespace($0) }
                .filter { !$0.isEmpty }
            guard !mediaStance.isEmpty, !researchConsensus.isEmpty else { return nil }

            return ResearchConfrontationReport(
                storyId: story.id,
                researchQuery: query,
                verdict: verdict,
                mediaStanceSummary: mediaStance,
                researchConsensusSummary: researchConsensus,
                nuancesAndOmissions: nuances,
                works: works,
                isAIGenerated: true,
                generatedAt: EditorialDateParser.isoString(from: Date())
            )
        } catch {
            return nil
        }
    }
    #endif

    private func buildDeterministicReport(story: StoryItem, query: String, works: [AcademicWorkItem]) -> ResearchConfrontationReport {
        let isFr = story.region == "fr"
        let leadSummary = story.summary.isEmpty ? story.title : story.summary

        let mediaStanceSummary: String
        if isFr {
            if let vision = story.visionComparison, !vision.keyDifference.isEmpty {
                mediaStanceSummary = "\(story.leadSource.name) met en avant : « \(story.title) ». \(vision.keyDifference)"
            } else {
                mediaStanceSummary = "La couverture menée par \(story.leadSource.name) (« \(story.title) ») se concentre sur : \(leadSummary)"
            }
        } else {
            if let vision = story.visionComparison, !vision.keyDifference.isEmpty {
                mediaStanceSummary = "\(story.leadSource.name) frames this story around “\(story.title)”. \(vision.keyDifference)"
            } else {
                mediaStanceSummary = "Media coverage led by \(story.leadSource.name) focuses on immediate developments: \(leadSummary)"
            }
        }

        let topWorks = Array(works.prefix(3))
        let citedFragments = topWorks.map { w -> String in
            let firstAuthor = w.authors.components(separatedBy: ",").first ?? w.authors
            let yearLabel = w.year.map(String.init) ?? "n.d."
            return "(\(firstAuthor), \(yearLabel)) \(w.keyFinding)"
        }

        let researchConsensusSummary: String
        if isFr {
            researchConsensusSummary = "Sur « \(query) », \(works.count) travaux académiques et ouvrages identifiés soulignent que : " + citedFragments.joined(separator: " ")
        } else {
            researchConsensusSummary = "Across \(works.count) retrieved scholarly works on “\(query)”, empirical literature highlights: " + citedFragments.joined(separator: " ")
        }

        let mediaAlarmist = !(story.framingComparison?.items.flatMap(\.highlightedTerms).isEmpty ?? true)
        let literatureText = works.map { "\($0.title) \($0.keyFinding)" }.joined(separator: " ").lowercased()
        let caveatCues = ["mixed", "modest", "little evidence", "no significant", "depends", "heterogeneous", "however", "trade-off", "ambiguous"]
        let hasCaveats = caveatCues.contains { literatureText.contains($0) }
        let verdict: ResearchAlignmentVerdict = (mediaAlarmist && hasCaveats) ? .overstated : (hasCaveats ? .nuanced : (works.contains(where: { $0.tier == .metaAnalysis }) ? .supported : .nuanced))

        let metaCount = works.filter { $0.tier == .metaAnalysis }.count
        let bookCount = works.filter { $0.tier == .scholarlyBook }.count
        let disciplines = Array(Set(works.map(\.discipline))).sorted().prefix(3).joined(separator: ", ")

        let nuances: [String]
        if isFr {
            nuances = [
                "Horizon temporel : la presse privilégie les déclarations immédiates, alors que la littérature (\(disciplines)) mesure des effets différés sur plusieurs années.",
                metaCount > 0 ? "\(metaCount) méta-analyse(s) / revue(s) systématique(s) montrent souvent des effets conditionnels au contexte institutionnel plutôt que des résultats binaires." : "Les études empiriques distinguent les effets moyens des impacts hétérogènes selon les ménages ou secteurs.",
                bookCount > 0 ? "\(bookCount) ouvrage(s) de référence replacent l’événement dans des transformations économiques ou sociales de long terme." : "Consultez directement les DOI et PDF en libre accès ci-dessous pour vérifier les échantillons et méthodologies."
            ]
        } else {
            nuances = [
                "Time horizon: headlines emphasize immediate political clashes, whereas \(disciplines) studies isolate multi-year causal effects.",
                metaCount > 0 ? "\(metaCount) meta-analysis / systematic review(s) indicate outcomes depend heavily on institutional design rather than binary headlines." : "Empirical models separate short-run shocks from long-run distributional trade-offs often omitted in daily reporting.",
                bookCount > 0 ? "\(bookCount) scholarly book(s) situate today’s debate inside deeper structural economic and social shifts." : "Open the original DOIs and open-access PDFs below to inspect sample sizes and identification strategies."
            ]
        }

        return ResearchConfrontationReport(
            storyId: story.id,
            researchQuery: query,
            verdict: verdict,
            mediaStanceSummary: mediaStanceSummary,
            researchConsensusSummary: researchConsensusSummary,
            nuancesAndOmissions: nuances,
            works: works,
            isAIGenerated: false,
            generatedAt: EditorialDateParser.isoString(from: Date())
        )
    }

    private func authorsString(names: [String], totalCount: Int) -> String {
        if totalCount > names.count, let first = names.first {
            return "\(first) et al."
        }
        return names.joined(separator: ", ")
    }

    private func cleanWhitespace(_ str: String) -> String {
        str.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Disk Cache

    private func loadDiskCacheIfNeeded() {
        guard !hasLoadedDiskCache else { return }
        hasLoadedDiskCache = true
        guard let url = cacheFileURL(),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: ResearchConfrontationReport].self, from: data) else {
            return
        }
        memoryCache = decoded
    }

    private func saveDiskCache() {
        guard let url = cacheFileURL() else { return }
        if memoryCache.count > 60 {
            memoryCache = Dictionary(uniqueKeysWithValues: Array(memoryCache.prefix(45)))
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
        return dir.appendingPathComponent("research_confrontation_v1.json")
    }
}
