import Foundation

struct StoryBriefResult {
    let paragraphs: [String]
    let hdImageURL: String?
    let primarySources: [PrimarySourceItem]
}

actor StoryBriefService {
    static let shared = StoryBriefService()

    private var memoryCache: [String: [String]] = [:]
    private var imageCache: [String: String] = [:]
    private var hasLoadedDiskCache = false

    private static let boilerplateTokens: [String] = [
        "cookie", "navigateur", "confidentialité", "abonnez-vous",
        "réservé à nos abonnés", "réservé aux abonnés", "newsletter",
        "subscribe", "sign up", "privacy policy", "terms of service",
        "terms of use", "all rights reserved", "advertisement", "publicité",
        "à lire aussi", "lire aussi", "read more", "en savoir plus", "suivez-nous",
        "crédit photo", "manage preferences", "consent", "black friday",
        "cyber monday", "on sale", "discount", "affiliate", "commission",
        "we may earn", "code promo", "téléchargez", "download the app",
        "soutenez", "support our", "cet article est réservé", "<p>", "href="
    ]

    private static let stopWords: Set<String> = [
        "that", "this", "with", "from", "have", "will", "what", "when", "where",
        "which", "about", "after", "amid", "into", "over", "says", "said", "more",
        "than", "their", "there", "they", "were", "been", "dans", "pour", "avec",
        "plus", "vous", "nous", "elles", "sont", "cette", "apres", "avant", "contre"
    ]

    func brief(for story: StoryItem) async -> StoryBriefResult {
        loadDiskCacheIfNeeded()

        let existingResume = story.resume ?? []
        let totalExistingChars = existingResume.reduce(0) { $0 + $1.count }
        let needsBrief = existingResume.count < 2 && totalExistingChars < 380
        let needsHDImage = Self.looksLowRes(story.imageUrl)
        let needsPrimary = story.primarySources == nil

        if !needsBrief && !needsHDImage && !needsPrimary {
            return StoryBriefResult(paragraphs: existingResume, hdImageURL: nil, primarySources: story.primarySources ?? [])
        }

        if let cachedParas = memoryCache[story.id], !cachedParas.isEmpty, !needsHDImage, !needsPrimary {
            return StoryBriefResult(paragraphs: cachedParas, hdImageURL: imageCache[story.id], primarySources: story.primarySources ?? [])
        }

        let directURLs = Array(
            story.articles
                .filter { !$0.url.contains("news.google.com") }
                .prefix(2)
                .compactMap { URL(string: $0.url) }
        )

        var extractedParagraphs: [String] = []
        var discoveredHDImage: String? = imageCache[story.id]
        var extractedPrimary: [PrimarySourceItem] = story.primarySources ?? []
        var seenPrimaryURLs = Set(extractedPrimary.map(\.url))

        await withTaskGroup(of: (paragraphs: [String], ogImage: String?, primarySources: [PrimarySourceItem]).self) { group in
            for url in directURLs {
                group.addTask {
                    await Self.fetchAndExtract(from: url)
                }
            }
            for await batch in group {
                extractedParagraphs.append(contentsOf: batch.paragraphs)
                if discoveredHDImage == nil, let og = batch.ogImage {
                    discoveredHDImage = og
                }
                for item in batch.primarySources where !seenPrimaryURLs.contains(item.url) && extractedPrimary.count < 4 {
                    seenPrimaryURLs.insert(item.url)
                    extractedPrimary.append(item)
                }
            }
        }

        if let hd = discoveredHDImage {
            imageCache[story.id] = hd
        }

        let finalPrimary = StoryEnrichmentAnalyzer.detectReferencedPrimarySources(
            title: story.title,
            summary: story.summary,
            paragraphs: existingResume + extractedParagraphs,
            existing: extractedPrimary
        )

        if !needsBrief {
            return StoryBriefResult(paragraphs: existingResume, hdImageURL: discoveredHDImage, primarySources: finalPrimary)
        }

        if let cachedParas = memoryCache[story.id], !cachedParas.isEmpty {
            return StoryBriefResult(paragraphs: cachedParas, hdImageURL: discoveredHDImage, primarySources: finalPrimary)
        }

        var combined = extractedParagraphs
        if combined.count < 2 {
            let rssFallback = story.articles
                .map(\.summary)
                .filter { $0.count >= 50 }
            combined.append(contentsOf: rssFallback)
        }
        if combined.isEmpty, let prebuilt = story.resume {
            combined.append(contentsOf: prebuilt)
        }
        if combined.isEmpty && !story.summary.isEmpty {
            combined.append(story.summary)
        }

        let selected = Self.selectSummaryParagraphs(
            candidates: combined,
            headline: story.title,
            leadSummary: story.summary
        )

        if selected.count >= 2 {
            memoryCache[story.id] = selected
            saveDiskCache()
        }

        let finalParas = selected.isEmpty ? (story.summary.isEmpty ? [] : [story.summary]) : selected
        let updatedPrimary = StoryEnrichmentAnalyzer.detectReferencedPrimarySources(
            title: story.title,
            summary: story.summary,
            paragraphs: finalParas,
            existing: finalPrimary
        )
        return StoryBriefResult(paragraphs: finalParas, hdImageURL: discoveredHDImage, primarySources: updatedPrimary)
    }

    private static func looksLowRes(_ url: String?) -> Bool {
        guard let url else { return true }
        let lower = url.lowercased()
        return lower.contains("432x243") || lower.contains("/240/") || lower.contains("/320/") || lower.contains("w=300")
    }

    static func fetchAndExtract(from url: URL) async -> (paragraphs: [String], ogImage: String?, primarySources: [PrimarySourceItem]) {
        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 6.0)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("fr-FR,fr;q=0.9,en-US;q=0.8,en;q=0.7", forHTTPHeaderField: "Accept-Language")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return ([], nil, [])
            }
            guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                return ([], nil, [])
            }

            let ogImage = extractOGImage(from: html)
            let primarySources = StoryEnrichmentAnalyzer.extractPrimarySourcesFromHTML(html, baseURL: url)
            var paragraphs = extractJSONLDArticleBody(from: html)
            if paragraphs.count < 3 {
                paragraphs.append(contentsOf: extractHTMLParagraphs(from: html))
            }
            return (paragraphs, ogImage, primarySources)
        } catch {
            return ([], nil, [])
        }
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

    private static func isSubstantiveParagraph(_ text: String) -> Bool {
        guard text.count >= 65 && text.count <= 900 else { return false }
        let lower = text.lowercased()
        for bad in boilerplateTokens {
            if lower.contains(bad) {
                return false
            }
        }
        return true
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

        guard unique.count > 4 else { return unique }

        let anchorTokens = tokens(in: "\(headline) \(leadSummary)")
        let scored = unique.enumerated().map { idx, para -> (idx: Int, score: Double, text: String) in
            let pTokens = tokens(in: para)
            let overlap = anchorTokens.isEmpty ? 0.0 : Double(pTokens.intersection(anchorTokens).count) / Double(max(1, anchorTokens.count))
            let positionBoost = max(0.0, 1.0 - (Double(idx) * 0.14))
            return (idx, overlap * 1.6 + positionBoost, para)
        }

        let topIndices = Set(
            scored.sorted(by: { $0.score > $1.score })
                .prefix(4)
                .map(\.idx)
        )

        var chosen: [String] = []
        var totalChars = 0
        for (idx, para) in unique.enumerated() where topIndices.contains(idx) {
            if totalChars > 1100 && chosen.count >= 2 { break }
            chosen.append(para)
            totalChars += para.count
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
              let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) else {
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
        return dir.appendingPathComponent("brief_cache.json")
    }
}
