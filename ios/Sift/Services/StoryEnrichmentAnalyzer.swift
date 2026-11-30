import Foundation

enum CountryFlagMapper {
    static let flags: [String: String] = [
        "US": "🇺🇸",
        "UK": "🇬🇧",
        "France": "🇫🇷",
        "Germany": "🇩🇪",
        "Qatar": "🇶🇦",
        "EU": "🇪🇺",
        "Canada": "🇨🇦",
        "Japan": "🇯🇵",
        "Israel": "🇮🇱",
        "Australia": "🇦🇺",
        "India": "🇮🇳",
        "Hong Kong": "🇭🇰",
        "Ireland": "🇮🇪",
        "Spain": "🇪🇸",
        "Italy": "🇮🇹",
        "Switzerland": "🇨🇭",
        "Belgium": "🇧🇪",
        "Brazil": "🇧🇷",
        "Argentina": "🇦🇷",
        "Portugal": "🇵🇹",
        "International": "🌐"
    ]

    static func flag(for country: String) -> String {
        flags[country] ?? "🌐"
    }

    static func inferCountry(domain: String, outletName: String = "", region: String = "") -> String {
        let d = domain.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let n = outletName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

        if region == "fr" || d.hasSuffix(".fr") || d.hasSuffix(".gouv.fr")
            || n.contains("france") || n == "afp" || n.contains("bfm")
            || n.contains("le monde") || n.contains("le figaro") {
            return "France"
        }
        if d.hasSuffix(".co.uk") || d.hasSuffix(".gov.uk") || d.hasSuffix(".uk")
            || d.contains("bbc.") || d.contains("theguardian.") || d.contains("ft.com")
            || d.contains("economist.") || d.contains("telegraph.") || d.contains("independent.")
            || d.contains("sky.com") {
            return "UK"
        }
        if d.hasSuffix(".de") || d.contains("dw.com") || d.contains("spiegel") {
            return "Germany"
        }
        if d.contains("aljazeera") { return "Qatar" }
        if d.hasSuffix(".europa.eu") || d.hasSuffix(".eu") || d.contains("euronews") || d.contains("politico.eu") {
            return "EU"
        }
        if d.hasSuffix(".ca") || d.contains("cbc.ca") || d.contains("theglobeandmail") || d.contains("nationalpost") {
            return "Canada"
        }
        if d.hasSuffix(".au") || d.contains("abc.net.au") { return "Australia" }
        if d.hasSuffix(".jp") || d.contains("nhk.or.jp") || d.contains("japantimes") || d.contains("nikkei") {
            return "Japan"
        }
        if d.hasSuffix(".il") || d.contains("haaretz") || d.contains("timesofisrael") || d.contains("jpost") {
            return "Israel"
        }
        if d.hasSuffix(".in") || d.contains("thehindu") || d.contains("ndtv") || d.contains("indiatimes") {
            return "India"
        }
        if d.contains("scmp.com") { return "Hong Kong" }
        if d.hasSuffix(".ie") || d.contains("irishtimes") || d.contains("rte.ie") { return "Ireland" }
        if d.hasSuffix(".es") { return "Spain" }
        if d.hasSuffix(".it") { return "Italy" }
        if d.hasSuffix(".ch") { return "Switzerland" }
        if d.hasSuffix(".be") { return "Belgium" }
        if d.hasSuffix(".br") { return "Brazil" }
        if d.hasSuffix(".ar") { return "Argentina" }
        if d.hasSuffix(".pt") { return "Portugal" }
        if d.hasSuffix(".int") || d.contains("reuters.com") { return "International" }
        return "US"
    }
}

enum StoryEnrichmentAnalyzer {
    private static let loadedWordsEN = [
        "crisis", "crackdown", "slams", "slam", "historic", "landmark", "backlash",
        "surge", "soar", "plunge", "warns", "warn", "threat", "chaos", "clash",
        "collapse", "victory", "blow", "urgent", "controversial", "turmoil", "sweeping"
    ]

    private static let loadedWordsFR = [
        "crise", "menace", "historique", "colère", "revers", "choc", "alerte",
        "polémique", "offensive", "flambée", "chute", "urgence", "camouflet", "bras de fer"
    ]

    private static let framingRules: [(keywords: [String], labelEN: String, labelFR: String)] = [
        (
            ["market", "stocks", "inflation", "tariff", "tariffs", "growth", "taxpayer", "gdp", "deficit", "wall street", "marchés", "bourse", "croissance", "contribuable", "déficit", "impôt", "pouvoir d'achat"],
            "Economic & Market Lens",
            "Angle économique & budgétaire"
        ),
        (
            ["workers", "union", "protest", "strike", "families", "refugees", "civilians", "health", "hospital", "rights", "manifestation", "grève", "salariés", "familles", "droits", "santé", "social", "victimes"],
            "Social & Human Impact",
            "Impact social & humain"
        ),
        (
            ["police", "military", "border", "arrest", "court", "law", "ruling", "defense", "security", "sanctions", "arme", "sécurité", "frontière", "justice", "tribunal", "défense", "souveraineté", "fermeté"],
            "Security, Law & Sovereignty",
            "Sécurité, droit & souveraineté"
        ),
        (
            ["summit", "treaty", "talks", "parliament", "vote", "minister", "senate", "election", "coalition", "agreement", "sommet", "traité", "négociation", "parlement", "vote", "accord", "diplomatie", "gouvernement"],
            "Diplomatic & Institutional",
            "Jeu diplomatique & institutionnel"
        )
    ]

    static func framingComparison(for story: StoryItem) -> FramingComparison? {
        guard story.articles.count >= 2 else { return nil }
        let isFrench = story.region == "fr"

        let candidates = story.articles.map { art -> (article: ArticleItem, cue: String, terms: [String]) in
            let (cue, terms) = classifyFraming(text: "\(art.title) \(art.summary)", isFrench: isFrench)
            return (art, cue, terms)
        }

        var chosen: [(article: ArticleItem, cue: String, terms: [String])] = []
        var seenBuckets = Set<BiasBucket>()
        var seenOutlets = Set<String>()

        let prioritized = candidates.sorted { (!$0.terms.isEmpty ? 0 : 1) < (!$1.terms.isEmpty ? 0 : 1) }
        for item in prioritized {
            let bucket = item.article.source.bias.bucket
            let name = item.article.source.name
            if !seenBuckets.contains(bucket) && !seenOutlets.contains(name) {
                seenBuckets.insert(bucket)
                seenOutlets.insert(name)
                chosen.append(item)
            }
            if chosen.count >= 4 { break }
        }

        for item in candidates {
            if chosen.count >= 4 { break }
            let name = item.article.source.name
            if seenOutlets.contains(name) { continue }
            if chosen.count < 2 || !chosen.contains(where: { $0.cue == item.cue }) || !item.terms.isEmpty {
                seenOutlets.insert(name)
                chosen.append(item)
            }
        }

        guard chosen.count >= 2 else { return nil }

        let items = chosen.map { entry in
            FramingItem(
                sourceName: entry.article.source.name,
                bias: entry.article.source.bias,
                country: entry.article.source.country ?? CountryFlagMapper.inferCountry(domain: entry.article.source.domain, outletName: entry.article.source.name),
                framingCue: entry.cue,
                quote: entry.article.title,
                highlightedTerms: entry.terms
            )
        }

        var distinctCues: [String] = []
        for item in items where !distinctCues.contains(item.framingCue) {
            distinctCues.append(item.framingCue)
        }
        let totalTerms = items.reduce(0) { $0 + $1.highlightedTerms.count }

        let overview: String
        if isFrench {
            if distinctCues.count >= 2 {
                overview = "Angles comparés entre \(items[0].sourceName) (\(distinctCues[0].lowercased())) et \(items[1].sourceName) (\(distinctCues[1].lowercased()))."
            } else if totalTerms > 0 {
                overview = "Comparaison du vocabulaire retenu dans \(items.count) rédactions sur le même fait."
            } else {
                overview = "Les \(items.count) rédactions utilisent des formulations proches centrées sur les faits."
            }
        } else {
            if distinctCues.count >= 2 {
                overview = "Coverage shifts between \(distinctCues[0].lowercased()) (\(items[0].sourceName)) and \(distinctCues[1].lowercased()) (\(items[1].sourceName))."
            } else if totalTerms > 0 {
                overview = "Word-choice intensity compared across \(items.count) outlets covering the same event."
            } else {
                overview = "All \(items.count) compared outlets frame this development in relatively restrained language."
            }
        }

        return FramingComparison(overview: overview, items: items)
    }

    private static func classifyFraming(text: String, isFrench: Bool) -> (cue: String, terms: [String]) {
        let lower = text.lowercased()
        var cue = isFrench ? "Fait d’actualité direct" : "Direct News Dispatch"
        for rule in framingRules {
            if rule.keywords.contains(where: { lower.contains($0) }) {
                cue = isFrench ? rule.labelFR : rule.labelEN
                break
            }
        }

        let vocab = isFrench ? (loadedWordsFR + loadedWordsEN) : loadedWordsEN
        var hits: [String] = []
        for word in vocab {
            let escaped = NSRegularExpression.escapedPattern(for: word)
            if lower.range(of: "\\b\(escaped)\\b", options: .regularExpression) != nil {
                hits.append(word)
            }
            if hits.count >= 3 { break }
        }
        return (cue, hits)
    }

    static func countryPerspectives(for articles: [ArticleItem], isFrench: Bool) -> [CountryPerspectiveItem]? {
        var grouped: [String: [ArticleItem]] = [:]
        for art in articles {
            let resolved = (art.source.country?.isEmpty == false)
                ? art.source.country!
                : CountryFlagMapper.inferCountry(domain: art.source.domain, outletName: art.source.name)
            grouped[resolved, default: []].append(art)
        }

        guard grouped.count >= 2 else { return nil }

        let topGroups = grouped.sorted { $0.value.count > $1.value.count }.prefix(5)
        let items: [CountryPerspectiveItem] = topGroups.map { country, list in
            var seenOutlets = Set<String>()
            var outlets: [String] = []
            for art in list where seenOutlets.insert(art.source.name).inserted {
                outlets.append(art.source.name)
            }
            let first = list[0]
            let angleSummary: String
            if list.count >= 2 && list[1].title != first.title {
                angleSummary = isFrench
                    ? "\(first.source.name) (« \(first.title) ») · \(list[1].source.name) (« \(list[1].title) »)"
                    : "\(first.source.name) (“\(first.title)”) · \(list[1].source.name) (“\(list[1].title)”)"
            } else {
                angleSummary = isFrench
                    ? "\(first.source.name) : « \(first.title) »"
                    : "\(first.source.name): “\(first.title)”"
            }

            return CountryPerspectiveItem(
                country: country,
                flag: CountryFlagMapper.flag(for: country),
                outlets: outlets,
                articleCount: list.count,
                angleSummary: angleSummary
            )
        }

        return items.count >= 2 ? items : nil
    }

    static func extractPrimarySourcesFromHTML(_ html: String, baseURL: URL) -> [PrimarySourceItem] {
        let anchorPattern = #"<a\s+[^>]*href=["']([^"']+)["'][^>]*>([\s\S]*?)</a>"#
        guard let regex = try? NSRegularExpression(pattern: anchorPattern, options: [.caseInsensitive]) else {
            return []
        }

        let ns = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        var results: [PrimarySourceItem] = []
        var seenURLs = Set<String>()

        for match in matches.prefix(120) {
            let rawHref = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let resolved = URL(string: rawHref, relativeTo: baseURL)?.absoluteURL,
                  resolved.scheme == "https" else {
                continue
            }
            let urlStr = resolved.absoluteString
            if seenURLs.contains(urlStr) { continue }

            let rawLabel = ns.substring(with: match.range(at: 2))
                .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,:;-—")))

            if let classified = classifyPrimaryURL(resolved, label: rawLabel) {
                seenURLs.insert(urlStr)
                results.append(classified)
                if results.count >= 4 { break }
            }
        }
        return results
    }

    private static func classifyPrimaryURL(_ url: URL, label: String) -> PrimarySourceItem? {
        let lowerURL = url.absoluteString.lowercased()
        let lowerLabel = label.lowercased()
        let badWords = ["privacy", "cookie", "terms", "mediakit", "rate-card", "abonnement", "cgv", "cgu", "login", "subscribe"]
        if badWords.contains(where: { lowerURL.contains($0) || lowerLabel.contains($0) }) {
            return nil
        }

        var host = (url.host ?? "").lowercased()
        if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
        guard !host.isEmpty else { return nil }

        let courtDomains = ["supremecourt.gov", "uscourts.gov", "congress.gov", "parliament.uk", "legislation.gov.uk", "assemblee-nationale.fr", "senat.fr", "legifrance.gouv.fr", "conseil-constitutionnel.fr", "conseil-etat.fr", "curia.europa.eu", "eur-lex.europa.eu", "icj-cij.org", "icc-cpi.int"]
        let regDomains = ["sec.gov", "federalreserve.gov", "ecb.europa.eu", "banque-france.fr", "bankofengland.co.uk", "fda.gov", "ftc.gov", "fcc.gov", "cnil.fr"]
        let intlDomains = [".europa.eu", ".int", "un.org", "who.int", "wto.org", "imf.org", "worldbank.org", "oecd.org", "nato.int", "iaea.org", "mercosur.int"]
        let govDomains = [".gov", ".gouv.fr", ".gov.uk", "whitehouse.gov", "elysee.fr", "state.gov", "diplomatie.gouv.fr", "defense.gov", "treasury.gov", "economie.gouv.fr", "bundesregierung.de"]
        let researchDomains = ["arxiv.org", "biorxiv.org", "medrxiv.org", "doi.org", "nature.com/articles", "science.org/doi", "thelancet.com", "nejm.org", "jamanetwork.com", "bmj.com", "pnas.org", "cell.com", "pubmed.ncbi.nlm.nih.gov", "hal.science"]

        var kind: String?
        if researchDomains.contains(where: { lowerURL.contains($0) }) {
            kind = "Research / Study"
        } else if courtDomains.contains(where: { host == $0 || host.hasSuffix($0) }) {
            kind = "Court / Legislation"
        } else if regDomains.contains(where: { host == $0 || host.hasSuffix($0) }) {
            kind = "Central Bank / Regulator"
        } else if intlDomains.contains(where: { host == $0 || host.hasSuffix($0) }) {
            kind = "International Body"
        } else if govDomains.contains(where: { host == $0 || host.hasSuffix($0) }) {
            kind = "Official Government"
        } else if url.path.lowercased().hasSuffix(".pdf") {
            kind = "PDF Document"
        }

        guard let resolvedKind = kind else { return nil }

        let generic = Set(["here", "link", "source", "pdf", "click here", "read more", "ici", "voir"])
        var finalTitle = label
        if finalTitle.count < 4 || generic.contains(finalTitle.lowercased()) {
            finalTitle = "\(resolvedKind) (\(host))"
        } else if finalTitle.count > 78 {
            finalTitle = String(finalTitle.prefix(75)) + "…"
        }

        return PrimarySourceItem(
            title: finalTitle,
            kind: resolvedKind,
            domain: host,
            url: url.absoluteString,
            isDirectLink: true
        )
    }

    static func detectReferencedPrimarySources(
        title: String,
        summary: String,
        paragraphs: [String],
        existing: [PrimarySourceItem]
    ) -> [PrimarySourceItem] {
        var combined = existing
        var seenDomains = Set(combined.map(\.domain))
        var seenURLs = Set(combined.map(\.url))

        if combined.count < 2 {
            let text = ([title, summary] + paragraphs.prefix(3)).joined(separator: " ")
            let patterns: [(pattern: String, title: String, kind: String, domain: String, url: String)] = [
                (#"\bsupreme court\b|\bscotus\b"#, "US Supreme Court Opinions", "Court / Legislation", "supremecourt.gov", "https://www.supremecourt.gov/opinions/opinions.aspx"),
                (#"\b(?:sec filing|10-k|8-k|securities and exchange commission)\b"#, "SEC EDGAR Filings", "Central Bank / Regulator", "sec.gov", "https://www.sec.gov/edgar/searchedgar/companysearch"),
                (#"\bcongress(?:ional)?\b|\bsenate bill\b|\bhouse bill\b"#, "US Congress Legislation", "Court / Legislation", "congress.gov", "https://www.congress.gov/search"),
                (#"\bfederal reserve\b|\bfomc\b"#, "Federal Reserve Releases", "Central Bank / Regulator", "federalreserve.gov", "https://www.federalreserve.gov/newsevents/pressreleases.htm"),
                (#"\bconseil constitutionnel\b"#, "Décisions du Conseil constitutionnel", "Court / Legislation", "conseil-constitutionnel.fr", "https://www.conseil-constitutionnel.fr/les-decisions"),
                (#"\b(?:assemblée nationale|projet de loi|proposition de loi)\b"#, "Dossiers de l’Assemblée nationale", "Court / Legislation", "assemblee-nationale.fr", "https://www.assemblee-nationale.fr/dyn/17/dossiers"),
                (#"\blégifrance\b|\bjournal officiel\b|\bdécret\b"#, "Textes sur Légifrance", "Court / Legislation", "legifrance.gouv.fr", "https://www.legifrance.gouv.fr/"),
                (#"\b(?:european commission|commission européenne|eu parliament|parlement européen)\b"#, "European Union Law & Press", "International Body", "eur-lex.europa.eu", "https://eur-lex.europa.eu/homepage.html"),
                (#"\b(?:european central bank|banque centrale européenne|\becb\b|\bbce\b)\b"#, "European Central Bank Releases", "Central Bank / Regulator", "ecb.europa.eu", "https://www.ecb.europa.eu/press/html/index.en.html"),
                (#"\b(?:imf|fmi|international monetary fund|fonds monétaire international)\b"#, "IMF Research & Reports", "International Body", "imf.org", "https://www.imf.org/en/Publications"),
                (#"\b(?:un security council|united nations|conseil de sécurité|onu)\b"#, "United Nations Official Documents", "International Body", "un.org", "https://www.un.org/en/our-work/documents"),
                (#"\b(?:world health organization|\bwho\b|\boms\b)\b"#, "WHO Official Briefings", "International Body", "who.int", "https://www.who.int/news"),
                (#"\b(?:arxiv|peer-reviewed study|published in nature|the lancet|new england journal)\b"#, "Peer-Reviewed Research Index", "Research / Study", "doi.org", "https://scholar.google.com/")
            ]

            for entry in patterns {
                if seenDomains.contains(entry.domain) || seenURLs.contains(entry.url) { continue }
                if text.range(of: entry.pattern, options: [.regularExpression, .caseInsensitive]) != nil {
                    seenDomains.insert(entry.domain)
                    seenURLs.insert(entry.url)
                    combined.append(
                        PrimarySourceItem(
                            title: entry.title,
                            kind: entry.kind,
                            domain: entry.domain,
                            url: entry.url,
                            isDirectLink: false
                        )
                    )
                }
                if combined.count >= 3 { break }
            }
        }
        return combined
    }
}
