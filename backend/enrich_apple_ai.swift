#!/usr/bin/env swift
import Foundation
import FoundationModels

@Generable
struct StoryVisionOutput {
    @Guide(description: "Exactly one of: left, lean_left, center, lean_right, right — based on the stand, framing, and wording of the lead article itself.")
    var placedBias: String

    @Guide(description: "1-2 neutral sentences explaining what stand the lead article takes based on what it actually says, and how other outlets in this cluster compare if multiple outlets exist.")
    var keyDifference: String

    @Guide(description: "1-2 sentences summarizing what the Left/Lean-Left articles in this cluster actually wrote or emphasized. Leave empty string if no Left/Lean-Left outlet covered it.")
    var leftVision: String

    @Guide(description: "1-2 sentences summarizing what the Center articles in this cluster actually wrote or emphasized. Leave empty string if no Center outlet covered it.")
    var centerVision: String

    @Guide(description: "1-2 sentences summarizing what the Right/Lean-Right articles in this cluster actually wrote or emphasized. Leave empty string if no Right/Lean-Right outlet covered it.")
    var rightVision: String
}

func run() async throws {
    guard CommandLine.arguments.count >= 2 else {
        fputs("Usage: enrich_apple_ai.swift <feed.json>\n", stderr)
        return
    }

    guard case .available = SystemLanguageModel.default.availability else {
        fputs("[info] Apple Intelligence model unavailable on host, keeping article-grounded comparisons.\n", stderr)
        return
    }

    let path = CommandLine.arguments[1]
    let url = URL(fileURLWithPath: path)
    let data = try Data(contentsOf: url)
    guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          var stories = root["stories"] as? [[String: Any]] else {
        return
    }

    let validBiases: Set<String> = ["left", "lean_left", "center", "lean_right", "right"]
    var enrichedCount = 0
    let limit = min(25, stories.count)

    for idx in 0..<limit {
        var story = stories[idx]
        let title = (story["title"] as? String) ?? ""
        let summary = (story["summary"] as? String) ?? ""
        let region = (story["region"] as? String) ?? "global"
        let leadSource = (story["leadSource"] as? [String: Any]) ?? [:]
        let leadName = (leadSource["name"] as? String) ?? "Outlet"
        let leadBaseline = (leadSource["bias"] as? String) ?? "center"
        let resumeList = (story["resume"] as? [String]) ?? []
        let brief = (resumeList.isEmpty ? summary : resumeList.joined(separator: " ")).prefix(1100)
        let articles = (story["articles"] as? [[String: Any]]) ?? []
        let outletContext = articles.prefix(8).compactMap { art -> String? in
            guard let t = art["title"] as? String,
                  let src = art["source"] as? [String: Any],
                  let name = src["name"] as? String,
                  let bias = src["bias"] as? String else { return nil }
            let sum = (art["summary"] as? String) ?? ""
            return sum.isEmpty ? "- \(name) [\(bias)]: \(t)" : "- \(name) [\(bias)]: \(t) — \(sum)"
        }.joined(separator: "\n")

        let langRule = region == "fr" ? "Respond strictly in French." : "Respond strictly in English."
        let session = LanguageModelSession(
            instructions: """
            You are a neutral media analyst. Base your analysis STRICTLY on what the articles actually say—never invent generic textbook ideology.
            Determine where the lead article's stand sits (left, lean_left, center, lean_right, right), explain what it said, and summarize what each side's articles actually wrote (or leave empty string if no article from that side is listed). \(langRule)
            """
        )
        let prompt = """
        Lead Outlet: \(leadName) (baseline: \(leadBaseline))
        Lead Headline: \(title)
        Article Brief: \(brief)

        Articles covering this story:
        \(outletContext)

        Classify the lead article's stand and summarize what each side's articles actually reported or argued.
        """

        do {
            let res = try await session.respond(to: prompt, generating: StoryVisionOutput.self)
            let rawBias = res.content.placedBias.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let placed = validBiases.contains(rawBias) ? rawBias : leadBaseline
            let keyDiff = res.content.keyDifference.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !keyDiff.isEmpty else { continue }

            let left = res.content.leftVision.trimmingCharacters(in: .whitespacesAndNewlines)
            let center = res.content.centerVision.trimmingCharacters(in: .whitespacesAndNewlines)
            let right = res.content.rightVision.trimmingCharacters(in: .whitespacesAndNewlines)

            var dict: [String: Any] = [
                "placedBias": placed,
                "keyDifference": keyDiff,
                "isAIGenerated": true
            ]
            if !left.isEmpty { dict["leftVision"] = left }
            if !center.isEmpty { dict["centerVision"] = center }
            if !right.isEmpty { dict["rightVision"] = right }

            story["visionComparison"] = dict
            stories[idx] = story
            enrichedCount += 1
        } catch {
            continue
        }
    }

    root["stories"] = stories
    let outData = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted])
    try outData.write(to: url, options: .atomic)
    print("[info] Enriched \(enrichedCount)/\(limit) top stories with article-grounded Apple Intelligence.")
}

try await run()
