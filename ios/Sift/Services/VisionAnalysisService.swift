import Foundation

#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, *)
@Generable
private struct GeneratedSpectrumVision {
    @Guide(description: "Exactly one of: left, lean_left, center, lean_right, right — based on the stand, framing, and claims in the lead article itself.")
    var placedBias: String

    @Guide(description: "1-2 neutral sentences explaining what stand the lead article takes based on what it actually says, and how other outlets in this cluster compare if multiple outlets exist.")
    var keyDifference: String

    @Guide(description: "1-2 sentences summarizing what the Left/Lean-Left articles on this story actually wrote or argued. Return empty string if no Left/Lean-Left outlet covered it.")
    var leftVision: String

    @Guide(description: "1-2 sentences summarizing what the Center articles on this story actually wrote or emphasized. Return empty string if no Center outlet covered it.")
    var centerVision: String

    @Guide(description: "1-2 sentences summarizing what the Right/Lean-Right articles on this story actually wrote or argued. Return empty string if no Right/Lean-Right outlet covered it.")
    var rightVision: String
}
#endif

actor VisionAnalysisService {
    static let shared = VisionAnalysisService()

    private var memoryCache: [String: VisionComparison] = [:]
    private var hasLoadedDiskCache = false

    func vision(for story: StoryItem, briefParagraphs: [String]) async -> VisionComparison {
        loadDiskCacheIfNeeded()

        if let existing = story.visionComparison, existing.isAIGenerated == true {
            return existing
        }

        if let cached = memoryCache[story.id] {
            return cached
        }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability,
               let generated = await generateWithAppleIntelligence(for: story, briefParagraphs: briefParagraphs) {
                memoryCache[story.id] = generated
                saveDiskCache()
                return generated
            }
        }
        #endif

        if let existing = story.visionComparison {
            return existing
        }

        return Self.fallbackVision(for: story, briefParagraphs: briefParagraphs)
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private func generateWithAppleIntelligence(for story: StoryItem, briefParagraphs: [String]) async -> VisionComparison? {
        let isFrench = story.region == "fr"
        let languageHint = isFrench ? "Respond strictly in French." : "Respond strictly in English."
        let briefText = (briefParagraphs.isEmpty ? [story.summary] : briefParagraphs).joined(separator: " ").prefix(1200)
        let outletLines = story.articles.prefix(8).map { article in
            article.summary.isEmpty
                ? "- \(article.source.name) [\(article.source.bias.rawValue)]: \(article.title)"
                : "- \(article.source.name) [\(article.source.bias.rawValue)]: \(article.title) — \(article.summary)"
        }.joined(separator: "\n")

        let session = LanguageModelSession(
            instructions: """
            You are a neutral media analyst. Base your analysis STRICTLY on what the articles actually say—never invent generic textbook ideology.
            Determine where the lead article's stand sits (left, lean_left, center, lean_right, right), explain what it said, and summarize what each side's articles actually wrote (or return empty string if no article from that side is listed). \(languageHint)
            """
        )

        let prompt = """
        Lead Outlet: \(story.leadSource.name) (baseline: \(story.leadSource.bias.rawValue))
        Lead Headline: \(story.title)
        Article Brief: \(briefText)

        Articles covering this story:
        \(outletLines)

        Classify the lead article's stand and summarize what each side's articles actually reported or argued.
        """

        do {
            let response = try await session.respond(to: prompt, generating: GeneratedSpectrumVision.self)
            let rawBias = response.content.placedBias.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let placed = BiasRating(rawValue: rawBias) ?? story.leadSource.bias
            let keyDiff = response.content.keyDifference.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !keyDiff.isEmpty else { return nil }

            let left = response.content.leftVision.trimmingCharacters(in: .whitespacesAndNewlines)
            let center = response.content.centerVision.trimmingCharacters(in: .whitespacesAndNewlines)
            let right = response.content.rightVision.trimmingCharacters(in: .whitespacesAndNewlines)

            return VisionComparison(
                placedBias: placed,
                keyDifference: keyDiff,
                leftVision: left.isEmpty ? nil : left,
                centerVision: center.isEmpty ? nil : center,
                rightVision: right.isEmpty ? nil : right,
                isAIGenerated: true
            )
        } catch {
            return nil
        }
    }
    #endif

    static func fallbackVision(for story: StoryItem, briefParagraphs: [String] = []) -> VisionComparison {
        let isFrench = story.region == "fr"
        let placed = assessArticleStand(story: story, briefParagraphs: briefParagraphs)

        let leftArticles = story.articles.filter { $0.source.bias.bucket == .left }
        let centerArticles = story.articles.filter { $0.source.bias.bucket == .center }
        let rightArticles = story.articles.filter { $0.source.bias.bucket == .right }

        var leftText = summarizeBucket(leftArticles, isFrench: isFrench)
        var centerText = summarizeBucket(centerArticles, isFrench: isFrench)
        var rightText = summarizeBucket(rightArticles, isFrench: isFrench)

        let leadClaim = (briefParagraphs.first ?? story.resume?.first ?? story.summary)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let shortClaim = leadClaim.count > 200 ? String(leadClaim.prefix(197)) + "…" : leadClaim

        let leadSummaryLine = isFrench
            ? "\(story.leadSource.name) (« \(story.title) »)\(shortClaim.isEmpty ? "" : " : \(shortClaim)")"
            : "\(story.leadSource.name) (“\(story.title)”)\(shortClaim.isEmpty ? "" : " — \(shortClaim)")"

        switch placed.bucket {
        case .left where leftText == nil: leftText = leadSummaryLine
        case .center where centerText == nil: centerText = leadSummaryLine
        case .right where rightText == nil: rightText = leadSummaryLine
        default: break
        }

        let keyDifference: String
        if isFrench {
            if !shortClaim.isEmpty {
                keyDifference = "Positionné à \(placed.label) d’après son propos : \(shortClaim)"
            } else {
                keyDifference = "Cet article de \(story.leadSource.name) adopte un angle \(placed.label) centré sur « \(story.title) »."
            }
        } else {
            if !shortClaim.isEmpty {
                keyDifference = "Placed in \(placed.label) based on what it states: \(shortClaim)"
            } else {
                keyDifference = "This \(story.leadSource.name) article takes a \(placed.label) framing centered on “\(story.title)”."
            }
        }

        return VisionComparison(
            placedBias: placed,
            keyDifference: keyDifference,
            leftVision: leftText,
            centerVision: centerText,
            rightVision: rightText,
            isAIGenerated: false
        )
    }

    private static func assessArticleStand(story: StoryItem, briefParagraphs: [String]) -> BiasRating {
        let text = "\(story.title) \(story.summary) \(briefParagraphs.prefix(2).joined(separator: " "))".lowercased()
        let leftCues = [
            "inequality", "inégalités", "workers", "travailleurs", "union", "syndicat",
            "climate crisis", "marginalized", "civil rights", "droits fondamentaux",
            "corporate greed", "social justice", "justice sociale", "ultra-riches",
            "public services", "services publics", "austerity", "austérité"
        ]
        let rightCues = [
            "taxpayer", "contribuable", "deregulation", "déficit", "border security",
            "illegal immigrant", "law and order", "ordre public", "fermeté",
            "free market", "dépense publique", "fiscal restraint", "woke", "sovereignty",
            "souveraineté", "soft on crime", "government overreach"
        ]

        let leftHits = leftCues.filter { text.contains($0) }.count
        let rightHits = rightCues.filter { text.contains($0) }.count

        let order: [BiasRating] = [.left, .leanLeft, .center, .leanRight, .right]
        var idx = order.firstIndex(of: story.leadSource.bias) ?? 2

        if leftHits >= rightHits + 2 && idx > 0 {
            idx -= 1
        } else if rightHits >= leftHits + 2 && idx < 4 {
            idx += 1
        }
        return order[idx]
    }

    private static func summarizeBucket(_ articles: [ArticleItem], isFrench: Bool) -> String? {
        guard !articles.isEmpty else { return nil }
        let parts = articles.prefix(2).map { art -> String in
            let summary = art.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            if !summary.isEmpty && !art.title.lowercased().contains(summary.lowercased()) {
                let firstSentence = summary.components(separatedBy: ". ").first ?? summary
                let clipped = firstSentence.count > 150 ? String(firstSentence.prefix(147)) + "…" : firstSentence
                return isFrench
                    ? "\(art.source.name) (« \(art.title) ») : \(clipped)"
                    : "\(art.source.name) (“\(art.title)”) — \(clipped)"
            }
            return isFrench
                ? "\(art.source.name) : « \(art.title) »"
                : "\(art.source.name): “\(art.title)”"
        }

        if articles.count > 2 {
            let extra = articles.count - 2
            let suffix = isFrench ? " (+\(extra) autre\(extra > 1 ? "s" : ""))" : " (+\(extra) more)"
            return parts.joined(separator: " | ") + suffix
        }
        return parts.joined(separator: " | ")
    }

    private func loadDiskCacheIfNeeded() {
        guard !hasLoadedDiskCache else { return }
        hasLoadedDiskCache = true
        guard let url = cacheFileURL(),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: VisionComparison].self, from: data) else {
            return
        }
        memoryCache = decoded
    }

    private func saveDiskCache() {
        guard let url = cacheFileURL() else { return }
        if memoryCache.count > 160 {
            memoryCache = Dictionary(uniqueKeysWithValues: Array(memoryCache.prefix(120)))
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
        return dir.appendingPathComponent("vision_cache_v2.json")
    }
}
