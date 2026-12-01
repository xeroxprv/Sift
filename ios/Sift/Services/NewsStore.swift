import Foundation
import SwiftUI

@MainActor
final class NewsStore: ObservableObject {
    @Published var stories: [StoryItem] = []
    @Published var generatedAt: String = ""
    @Published var isRefreshing: Bool = false
    @Published var lastError: String?
    @Published var selectedFilter: FeedFilter = .all
    @Published var savedStories: [StoryItem] = []
    @Published var liveSearchStories: [StoryItem] = []
    @Published var readingBalance: ReadingBalance = ReadingBalance()
    @Published var completedBriefIDs: Set<String> = []
    @Published var deepLinkedStory: StoryItem?
    @Published var showMorningBriefFromLink: Bool = false

    @Published var showBiasInFeed: Bool {
        didSet { defaults.set(showBiasInFeed, forKey: Keys.showBiasInFeed) }
    }
    @Published var openInReaderMode: Bool {
        didSet { defaults.set(openInReaderMode, forKey: Keys.openInReaderMode) }
    }
    @Published var includeFrenchNews: Bool {
        didSet {
            defaults.set(includeFrenchNews, forKey: Keys.includeFrenchNews)
            if !includeFrenchNews && selectedFilter == .france {
                selectedFilter = .all
            }
        }
    }
    @Published var cloudFeedURL: String {
        didSet { defaults.set(cloudFeedURL, forKey: Keys.cloudFeedURL) }
    }

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let showBiasInFeed = "sift.showBiasInFeed"
        static let openInReaderMode = "sift.openInReaderMode.v2"
        static let includeFrenchNews = "sift.includeFrenchNews"
        static let cloudFeedURL = "sift.cloudFeedURL"
        static let readingBalance = "sift.readingBalance"
        static let briefDate = "sift.briefDate"
        static let briefCompletedIDs = "sift.briefCompletedIDs"
    }

    init() {
        defaults.register(defaults: [
            Keys.showBiasInFeed: true,
            Keys.openInReaderMode: true,
            Keys.includeFrenchNews: true,
            Keys.cloudFeedURL: ""
        ])

        self.showBiasInFeed = defaults.bool(forKey: Keys.showBiasInFeed)
        self.openInReaderMode = defaults.bool(forKey: Keys.openInReaderMode)
        self.includeFrenchNews = defaults.bool(forKey: Keys.includeFrenchNews)
        self.cloudFeedURL = defaults.string(forKey: Keys.cloudFeedURL) ?? ""

        if let balanceData = defaults.data(forKey: Keys.readingBalance),
           let decoded = try? JSONDecoder().decode(ReadingBalance.self, from: balanceData) {
            self.readingBalance = decoded
        }

        let todayKey = Self.todayDateKey()
        if defaults.string(forKey: Keys.briefDate) == todayKey,
           let savedBriefIDs = defaults.array(forKey: Keys.briefCompletedIDs) as? [String] {
            self.completedBriefIDs = Set(savedBriefIDs)
        } else {
            defaults.set(todayKey, forKey: Keys.briefDate)
            defaults.set([String](), forKey: Keys.briefCompletedIDs)
        }

        self.savedStories = loadSavedStories()
        self.liveSearchStories = loadLiveSearchStories()
        loadInitialFeed()

        Task {
            await refresh()
        }
    }

    var briefEditionTitle: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 { return "Morning Brief" }
        if hour < 18 { return "Afternoon Brief" }
        return "Evening Brief"
    }

    var briefStories: [StoryItem] {
        let pool = stories.filter { includeFrenchNews || $0.region != "fr" }
        let sorted = pool.sorted { a, b in
            let aMulti = a.biasBreakdown.totalSources >= 2 ? 1 : 0
            let bMulti = b.biasBreakdown.totalSources >= 2 ? 1 : 0
            if aMulti != bMulti { return aMulti > bMulti }
            let aHasBrief = (a.resume?.count ?? 0) >= 2 ? 1 : 0
            let bHasBrief = (b.resume?.count ?? 0) >= 2 ? 1 : 0
            if aHasBrief != bHasBrief { return aHasBrief > bHasBrief }
            return a.parsedDate > b.parsedDate
        }

        var chosen: [StoryItem] = []
        var catCounts: [String: Int] = [:]
        for story in sorted {
            let cat = story.category.lowercased()
            if catCounts[cat, default: 0] >= 2 { continue }
            chosen.append(story)
            catCounts[cat, default: 0] += 1
            if chosen.count == 5 { return chosen }
        }
        for story in sorted where !chosen.contains(where: { $0.id == story.id }) {
            chosen.append(story)
            if chosen.count == 5 { break }
        }
        return chosen
    }

    var briefCompletedCount: Int {
        let ids = Set(briefStories.map(\.id))
        return ids.intersection(completedBriefIDs).count
    }

    func markBriefStoryRead(_ storyID: String) {
        let todayKey = Self.todayDateKey()
        if defaults.string(forKey: Keys.briefDate) != todayKey {
            completedBriefIDs.removeAll()
            defaults.set(todayKey, forKey: Keys.briefDate)
        }
        if completedBriefIDs.insert(storyID).inserted {
            defaults.set(Array(completedBriefIDs), forKey: Keys.briefCompletedIDs)
        }
    }

    func handleDeepLink(_ url: URL) {
        guard url.scheme == "sift" else { return }
        if url.host == "brief" {
            showMorningBriefFromLink = true
            return
        }
        if url.host == "story" {
            let storyID = url.pathComponents.dropFirst().first ?? ""
            if let match = stories.first(where: { $0.id == storyID })
                ?? savedStories.first(where: { $0.id == storyID })
                ?? liveSearchStories.first(where: { $0.id == storyID }) {
                deepLinkedStory = match
            } else if let first = stories.first {
                deepLinkedStory = first
            }
        }
    }

    private static func todayDateKey() -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        return df.string(from: Date())
    }

    var availableFilters: [FeedFilter] {
        includeFrenchNews
            ? FeedFilter.allCases
            : FeedFilter.allCases.filter { $0 != .france }
    }

    var visibleStories: [StoryItem] {
        let regionFiltered = stories.filter { includeFrenchNews || $0.region != "fr" }
        switch selectedFilter {
        case .all:
            return regionFiltered
        case .perspectives:
            return regionFiltered.filter { $0.biasBreakdown.totalSources >= 2 }
        case .world:
            return regionFiltered.filter { $0.category.lowercased() == "world" }
        case .business:
            return regionFiltered.filter { $0.category.lowercased() == "business" }
        case .tech:
            return regionFiltered.filter { $0.category.lowercased() == "tech" }
        case .france:
            return regionFiltered.filter { $0.category.lowercased() == "france" || $0.region == "fr" }
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        lastError = nil
        defer { isRefreshing = false }

        let trimmedCloud = cloudFeedURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedCloud.isEmpty, let url = URL(string: trimmedCloud), url.scheme == "https" {
            do {
                var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
                request.setValue("SiftNews/1.0", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw URLError(.badServerResponse)
                }
                let payload = try JSONDecoder().decode(FeedPayload.self, from: data)
                apply(payload: payload)
                saveFeedCache(data: data)
                return
            } catch {
                lastError = "Cloud feed unavailable; fell back to live RSS."
            }
        }

        let livePayload = await OnDeviceRSSService.fetchLiveFeed(includeFrench: includeFrenchNews)
        if !livePayload.stories.isEmpty {
            apply(payload: livePayload)
            if let encoded = try? JSONEncoder().encode(livePayload) {
                saveFeedCache(data: encoded)
            }
        } else if stories.isEmpty {
            lastError = "Unable to refresh feeds right now."
        }
    }

    func isSaved(_ story: StoryItem) -> Bool {
        savedStories.contains { $0.id == story.id }
    }

    func toggleSave(_ story: StoryItem) {
        if let idx = savedStories.firstIndex(where: { $0.id == story.id }) {
            savedStories.remove(at: idx)
        } else {
            savedStories.insert(story, at: 0)
        }
        persistSavedStories()
    }

    func saveLiveSearchStory(_ story: StoryItem) {
        liveSearchStories.removeAll { $0.id == story.id || $0.title.caseInsensitiveCompare(story.title) == .orderedSame }
        liveSearchStories.insert(story, at: 0)
        if liveSearchStories.count > 10 {
            liveSearchStories = Array(liveSearchStories.prefix(10))
        }
        persistLiveSearchStories()
    }

    func recordArticleRead(_ article: ArticleItem) {
        readingBalance.record(bias: article.source.bias)
        if let encoded = try? JSONEncoder().encode(readingBalance) {
            defaults.set(encoded, forKey: Keys.readingBalance)
        }
    }

    func resetReadingBalance() {
        readingBalance = ReadingBalance()
        defaults.removeObject(forKey: Keys.readingBalance)
    }

    private func apply(payload: FeedPayload) {
        self.stories = payload.stories
        self.generatedAt = payload.generatedAt
    }

    private func loadInitialFeed() {
        if let cacheURL = cacheFileURL(),
           let data = try? Data(contentsOf: cacheURL),
           let payload = try? JSONDecoder().decode(FeedPayload.self, from: data),
           !payload.stories.isEmpty {
            apply(payload: payload)
            return
        }

        if let seedURL = Bundle.main.url(forResource: "seed_feed", withExtension: "json"),
           let data = try? Data(contentsOf: seedURL),
           let payload = try? JSONDecoder().decode(FeedPayload.self, from: data) {
            apply(payload: payload)
        }
    }

    private func saveFeedCache(data: Data) {
        guard let url = cacheFileURL() else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func cacheFileURL() -> URL? {
        appSupportDirectory()?.appendingPathComponent("feed_cache_v10.json")
    }

    private func savedFileURL() -> URL? {
        appSupportDirectory()?.appendingPathComponent("saved_stories.json")
    }

    private func liveSearchFileURL() -> URL? {
        appSupportDirectory()?.appendingPathComponent("live_searches.json")
    }

    private func loadSavedStories() -> [StoryItem] {
        guard let url = savedFileURL(),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([StoryItem].self, from: data) else {
            return []
        }
        return decoded
    }

    private func persistSavedStories() {
        guard let url = savedFileURL(),
              let data = try? JSONEncoder().encode(savedStories) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func loadLiveSearchStories() -> [StoryItem] {
        guard let url = liveSearchFileURL(),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([StoryItem].self, from: data) else {
            return []
        }
        return decoded
    }

    private func persistLiveSearchStories() {
        guard let url = liveSearchFileURL(),
              let data = try? JSONEncoder().encode(liveSearchStories) else { return }
        try? data.write(to: url, options: .atomic)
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
}
