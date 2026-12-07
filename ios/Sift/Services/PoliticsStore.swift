import Foundation
import SwiftUI

@MainActor
final class PoliticsStore: ObservableObject {
    @Published var parties: [PoliticalParty] = []
    @Published var thinkers: [ThinkerProfile] = []
    @Published var generatedAt: String = ""
    @Published var country: String = "FR"
    @Published var isRefreshing: Bool = false
    @Published var lastError: String?
    @Published var savedProposalIDs: Set<String> = []

    private static let remoteURL = URL(string: "https://xeroxprv.github.io/Sift/politics_fr.json")!
    private static let cacheFileName = "politics_fr_cache_v15.json"
    private static let savedProposalsKey = "sift_saved_politics_proposals_v1"

    init() {
        loadSavedProposals()
        loadInitialDataset()
        Task {
            await refresh()
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        lastError = nil
        defer { isRefreshing = false }

        do {
            var request = URLRequest(url: Self.remoteURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
            request.setValue("SiftNews/1.0", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            let dataset = try JSONDecoder().decode(PoliticsDataset.self, from: data)
            guard !dataset.parties.isEmpty else { return }
            apply(dataset: dataset)
            saveCache(data: data)
        } catch {
            if parties.isEmpty {
                lastError = "Unable to load political programs right now."
            }
        }
    }

    func proposals(for theme: PoliticsTheme) -> [(party: PoliticalParty, proposal: PolicyProposal)] {
        parties.flatMap { party in
            party.proposals.compactMap { proposal in
                if theme == .all || proposal.politicsTheme == theme {
                    return (party: party, proposal: proposal)
                }
                return nil
            }
        }
    }

    func isSaved(_ proposal: PolicyProposal) -> Bool {
        savedProposalIDs.contains(proposal.id)
    }

    func toggleSaved(_ proposal: PolicyProposal) {
        if savedProposalIDs.contains(proposal.id) {
            savedProposalIDs.remove(proposal.id)
        } else {
            savedProposalIDs.insert(proposal.id)
        }
        persistSavedProposals()
    }

    func savedProposals() -> [(party: PoliticalParty, proposal: PolicyProposal)] {
        parties.flatMap { party in
            party.proposals.compactMap { proposal in
                savedProposalIDs.contains(proposal.id) ? (party: party, proposal: proposal) : nil
            }
        }
    }

    /// Queries OpenAlex and Crossref directly on-device with zero API key.
    func fetchLiveStudies(for proposal: PolicyProposal) async -> [PolicySource] {
        let rawQuery = proposal.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = rawQuery.isEmpty ? proposal.title : rawQuery
        let sanitized = sanitizeSearchQuery(query)
        guard sanitized.count >= 3 else { return [] }

        async let openAlexTask = fetchOpenAlexStudies(query: sanitized, perPage: 6)
        async let crossrefTask = fetchCrossrefStudies(query: sanitized, rows: 5)

        let combined = await openAlexTask + crossrefTask
        var seenURLs = Set<String>()
        var seenTitles = Set<String>()
        var deduped: [PolicySource] = []

        for source in combined {
            let normalizedURL = source.url.lowercased()
            let normalizedTitle = source.title.lowercased()
            guard !seenURLs.contains(normalizedURL), !seenTitles.contains(normalizedTitle) else {
                continue
            }
            seenURLs.insert(normalizedURL)
            seenTitles.insert(normalizedTitle)
            deduped.append(source)
        }

        return Array(deduped.prefix(8))
    }

    // MARK: - Saved Proposals

    private func loadSavedProposals() {
        let ids = UserDefaults.standard.stringArray(forKey: Self.savedProposalsKey) ?? []
        savedProposalIDs = Set(ids)
    }

    private func persistSavedProposals() {
        UserDefaults.standard.set(savedProposalIDs.sorted(), forKey: Self.savedProposalsKey)
    }

    // MARK: - Initial Load & Caching

    private func loadInitialDataset() {
        if let cacheURL = cacheFileURL(),
           let data = try? Data(contentsOf: cacheURL),
           let dataset = try? JSONDecoder().decode(PoliticsDataset.self, from: data),
           !dataset.parties.isEmpty {
            apply(dataset: dataset)
            return
        }

        if let bundleURL = Bundle.main.url(forResource: "politics_fr", withExtension: "json"),
           let data = try? Data(contentsOf: bundleURL),
           let dataset = try? JSONDecoder().decode(PoliticsDataset.self, from: data) {
            apply(dataset: dataset)
        }
    }

    private func apply(dataset: PoliticsDataset) {
        self.parties = dataset.parties.sorted { $0.resolvedLeaning < $1.resolvedLeaning }
        self.thinkers = dataset.thinkers ?? []
        self.generatedAt = dataset.generatedAt
        self.country = dataset.country
    }

    private func saveCache(data: Data) {
        guard let url = cacheFileURL() else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func cacheFileURL() -> URL? {
        appSupportDirectory()?.appendingPathComponent(Self.cacheFileName)
    }

    private func appSupportDirectory() -> URL? {
        let fm = FileManager.default
        guard let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = base.appendingPathComponent("Sift", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    // MARK: - OpenAlex & Crossref

    private func fetchOpenAlexStudies(query: String, perPage: Int) async -> [PolicySource] {
        var comps = URLComponents(string: "https://api.openalex.org/works")
        comps?.queryItems = [
            URLQueryItem(name: "filter", value: "type:article|review|book|report,title_and_abstract.search:\(query)"),
            URLQueryItem(name: "sort", value: "cited_by_count:desc"),
            URLQueryItem(name: "per-page", value: String(perPage)),
            URLQueryItem(name: "mailto", value: "sift@example.org")
        ]
        guard let url = comps?.url else { return [] }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10.0)
        request.setValue("SiftNewsReader/1.0 (mailto:sift@example.org)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return []
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]] else {
                return []
            }

            return results.compactMap { work -> PolicySource? in
                guard let rawTitle = work["title"] as? String else { return nil }
                let title = cleanWhitespace(rawTitle)
                guard title.count >= 6 else { return nil }

                let year = work["publication_year"] as? Int
                let venue = ((work["primary_location"] as? [String: Any])?["source"] as? [String: Any])?["display_name"] as? String
                let authorships = work["authorships"] as? [[String: Any]] ?? []
                let instName = ((authorships.first?["institutions"] as? [[String: Any]])?.first?["display_name"] as? String)
                let publisher = cleanWhitespace(venue ?? instName ?? "OpenAlex")

                let doi = (work["doi"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let landing = ((work["primary_location"] as? [String: Any])?["landing_page_url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let oaID = (work["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let canonicalURL = [doi, landing, oaID].compactMap { $0 }.first { $0.hasPrefix("https://") || $0.hasPrefix("http://") } ?? ""
                guard !canonicalURL.isEmpty else { return nil }

                return PolicySource(
                    title: title,
                    publisherOrJournal: publisher.isEmpty ? "OpenAlex" : publisher,
                    year: year,
                    url: canonicalURL,
                    kind: "study"
                )
            }
        } catch {
            return []
        }
    }

    private func fetchCrossrefStudies(query: String, rows: Int) async -> [PolicySource] {
        var comps = URLComponents(string: "https://api.crossref.org/works")
        comps?.queryItems = [
            URLQueryItem(name: "query.title", value: query),
            URLQueryItem(name: "rows", value: String(rows)),
            URLQueryItem(name: "filter", value: "type:report,type:monograph,type:book,type:journal-article")
        ]
        guard let url = comps?.url else { return [] }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10.0)
        request.setValue("SiftNewsReader/1.0 (mailto:sift@example.org)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return []
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let message = json["message"] as? [String: Any],
                  let items = message["items"] as? [[String: Any]] else {
                return []
            }

            return items.compactMap { item -> PolicySource? in
                guard let titles = item["title"] as? [String], let rawTitle = titles.first else { return nil }
                let title = cleanWhitespace(rawTitle)
                guard title.count >= 6 else { return nil }

                let container = (item["container-title"] as? [String])?.first
                let publisherRaw = container ?? (item["publisher"] as? String) ?? "Crossref"
                let publisher = cleanWhitespace(publisherRaw)

                var year: Int?
                if let dateParts = (item["issued"] as? [String: Any])?["date-parts"] as? [[Int]],
                   let firstYear = dateParts.first?.first {
                    year = firstYear
                }

                let doi = (item["DOI"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let itemURL = (item["URL"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let canonicalURL: String
                if let itemURL, itemURL.hasPrefix("https://") || itemURL.hasPrefix("http://") {
                    canonicalURL = itemURL
                } else if let doi, !doi.isEmpty {
                    canonicalURL = "https://doi.org/\(doi)"
                } else {
                    return nil
                }

                return PolicySource(
                    title: title,
                    publisherOrJournal: publisher.isEmpty ? "Crossref" : publisher,
                    year: year,
                    url: canonicalURL,
                    kind: "study"
                )
            }
        } catch {
            return []
        }
    }

    private func sanitizeSearchQuery(_ query: String) -> String {
        let cleaned = query
            .replacingOccurrences(of: "[,:|]", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleanWhitespace(cleaned)
    }

    private func cleanWhitespace(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
