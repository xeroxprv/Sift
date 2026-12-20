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
    @Published var archiveStories: [ArchiveStoryItem] = []
    @Published var isLoadingArchive: Bool = false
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
    @Published var preferredCategories: Set<NewsCategory> {
        didSet {
            defaults.set(preferredCategories.map(\.rawValue), forKey: Keys.preferredCategories)
        }
    }
    @Published var followedKeywords: [String] {
        didSet {
            defaults.set(followedKeywords, forKey: Keys.followedKeywords)
        }
    }
    @Published var mutedKeywords: [String] {
        didSet {
            defaults.set(mutedKeywords, forKey: Keys.mutedKeywords)
        }
    }
    @Published var morningBriefLength: Int {
        didSet {
            let clamped = min(10, max(5, morningBriefLength))
            if clamped != morningBriefLength {
                morningBriefLength = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.morningBriefLength)
            if morningBriefReminderEnabled {
                syncMorningBriefNotification()
            }
        }
    }
    @Published var forYouOnly: Bool {
        didSet { defaults.set(forYouOnly, forKey: Keys.forYouOnly) }
    }
    @Published var readStoryIDs: Set<String> {
        didSet { defaults.set(Array(readStoryIDs), forKey: Keys.readStoryIDs) }
    }
    @Published var morningBriefReminderEnabled: Bool {
        didSet {
            defaults.set(morningBriefReminderEnabled, forKey: Keys.briefReminderEnabled)
            syncMorningBriefNotification()
        }
    }
    @Published var morningBriefReminderHour: Int {
        didSet {
            let clamped = min(23, max(0, morningBriefReminderHour))
            if clamped != morningBriefReminderHour {
                morningBriefReminderHour = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.briefReminderHour)
            if morningBriefReminderEnabled {
                syncMorningBriefNotification()
            }
        }
    }
    @Published var morningBriefReminderMinute: Int {
        didSet {
            let clamped = min(59, max(0, morningBriefReminderMinute))
            if clamped != morningBriefReminderMinute {
                morningBriefReminderMinute = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.briefReminderMinute)
            if morningBriefReminderEnabled {
                syncMorningBriefNotification()
            }
        }
    }
    @Published var appLanguage: AppLanguage {
        didSet { defaults.set(appLanguage.rawValue, forKey: Keys.appLanguage) }
    }
    @Published var translateEnglishToFrench: Bool {
        didSet { defaults.set(translateEnglishToFrench, forKey: Keys.translateEnglishToFrench) }
    }

    func t(_ en: String, _ fr: String) -> String {
        L10n.t(en, fr, lang: appLanguage)
    }

    func hasFrenchTranslation(_ story: StoryItem) -> Bool {
        story.region != "fr" && !(story.fr?.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    func shouldTranslate(_ story: StoryItem, overrideOriginal: Bool? = nil) -> Bool {
        guard hasFrenchTranslation(story) else { return false }
        if let overrideOriginal { return !overrideOriginal }
        return appLanguage == .fr && translateEnglishToFrench
    }

    func displayTitle(for story: StoryItem, overrideOriginal: Bool? = nil) -> String {
        if shouldTranslate(story, overrideOriginal: overrideOriginal), let t = story.fr?.title, !t.isEmpty {
            return t
        }
        return story.title
    }

    func displaySummary(for story: StoryItem, overrideOriginal: Bool? = nil) -> String {
        if shouldTranslate(story, overrideOriginal: overrideOriginal), let s = story.fr?.summary, !s.isEmpty {
            return s
        }
        return story.summary
    }

    func displayTldr(for story: StoryItem, overrideOriginal: Bool? = nil) -> [String]? {
        if shouldTranslate(story, overrideOriginal: overrideOriginal), let list = story.fr?.tldr, !list.isEmpty {
            return list
        }
        return story.tldr
    }

    func displayResume(for story: StoryItem, fallback: [String], overrideOriginal: Bool? = nil) -> [String] {
        if shouldTranslate(story, overrideOriginal: overrideOriginal), let list = story.fr?.resume, !list.isEmpty {
            return list
        }
        return fallback
    }

    func displayVision(for story: StoryItem, base: VisionComparison, overrideOriginal: Bool? = nil) -> VisionComparison {
        guard shouldTranslate(story, overrideOriginal: overrideOriginal), let frVc = story.fr?.visionComparison else {
            return base
        }
        return VisionComparison(
            placedBias: base.placedBias,
            placementReason: frVc.placementReason ?? base.placementReason,
            keyDifference: frVc.keyDifference ?? base.keyDifference,
            leftVision: base.leftVision != nil ? (frVc.leftVision ?? base.leftVision) : nil,
            centerVision: base.centerVision != nil ? (frVc.centerVision ?? base.centerVision) : nil,
            rightVision: base.rightVision != nil ? (frVc.rightVision ?? base.rightVision) : nil,
            isAIGenerated: base.isAIGenerated
        )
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
        static let preferredCategories = "sift.preferredCategories"
        static let followedKeywords = "sift.followedKeywords"
        static let mutedKeywords = "sift.mutedKeywords"
        static let morningBriefLength = "sift.morningBriefLength"
        static let forYouOnly = "sift.forYouOnly"
        static let readStoryIDs = "sift.readStoryIDs"
        static let briefReminderEnabled = "sift.briefReminderEnabled"
        static let briefReminderHour = "sift.briefReminderHour"
        static let briefReminderMinute = "sift.briefReminderMinute"
        static let appLanguage = "sift.appLanguage"
        static let translateEnglishToFrench = "sift.translateEnglishToFrench.v1"
    }

    init() {
        defaults.register(defaults: [
            Keys.showBiasInFeed: true,
            Keys.openInReaderMode: true,
            Keys.includeFrenchNews: true,
            Keys.cloudFeedURL: "",
            Keys.morningBriefLength: 5,
            Keys.forYouOnly: false,
            Keys.briefReminderEnabled: false,
            Keys.briefReminderHour: 8,
            Keys.briefReminderMinute: 0,
            Keys.appLanguage: AppLanguage.en.rawValue,
            Keys.translateEnglishToFrench: true
        ])

        self.showBiasInFeed = defaults.bool(forKey: Keys.showBiasInFeed)
        self.openInReaderMode = defaults.bool(forKey: Keys.openInReaderMode)
        self.includeFrenchNews = defaults.bool(forKey: Keys.includeFrenchNews)
        self.cloudFeedURL = defaults.string(forKey: Keys.cloudFeedURL) ?? ""
        self.appLanguage = AppLanguage(rawValue: defaults.string(forKey: Keys.appLanguage) ?? "en") ?? .en
        self.translateEnglishToFrench = defaults.bool(forKey: Keys.translateEnglishToFrench)
        let rawCategories = defaults.stringArray(forKey: Keys.preferredCategories) ?? []
        self.preferredCategories = Set(rawCategories.compactMap(NewsCategory.init(rawValue:)))
        self.followedKeywords = defaults.stringArray(forKey: Keys.followedKeywords) ?? []
        self.mutedKeywords = defaults.stringArray(forKey: Keys.mutedKeywords) ?? []
        self.morningBriefLength = min(10, max(5, defaults.integer(forKey: Keys.morningBriefLength)))
        self.forYouOnly = defaults.bool(forKey: Keys.forYouOnly)
        self.readStoryIDs = Set(defaults.stringArray(forKey: Keys.readStoryIDs) ?? [])
        self.morningBriefReminderEnabled = defaults.bool(forKey: Keys.briefReminderEnabled)
        self.morningBriefReminderHour = min(23, max(0, defaults.integer(forKey: Keys.briefReminderHour)))
        self.morningBriefReminderMinute = min(59, max(0, defaults.integer(forKey: Keys.briefReminderMinute)))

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

        if morningBriefReminderEnabled {
            syncMorningBriefNotification()
        }

        Task {
            await refresh()
        }
    }

    var briefEditionTitle: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 { return t("Morning Edition", "L’essentiel du matin") }
        if hour < 18 { return t("Midday Edition", "L’essentiel de la mi-journée") }
        return t("Evening Edition", "L’essentiel du soir")
    }

    var briefStories: [StoryItem] {
        morningBriefStories()
    }

    func markAsRead(_ story: StoryItem) {
        readStoryIDs.insert(story.id)
    }

    func isRead(_ story: StoryItem) -> Bool {
        readStoryIDs.contains(story.id)
    }

    func addFollowedKeyword(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard !followedKeywords.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else { return }
        followedKeywords.append(trimmed)
    }

    func removeFollowedKeyword(_ keyword: String) {
        followedKeywords.removeAll { $0.caseInsensitiveCompare(keyword) == .orderedSame }
    }

    func addMutedKeyword(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard !mutedKeywords.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else { return }
        mutedKeywords.append(trimmed)
    }

    func removeMutedKeyword(_ keyword: String) {
        mutedKeywords.removeAll { $0.caseInsensitiveCompare(keyword) == .orderedSame }
    }

    func syncMorningBriefNotification() {
        let enabled = morningBriefReminderEnabled
        let hour = morningBriefReminderHour
        let minute = morningBriefReminderMinute
        let count = morningBriefLength
        Task {
            if enabled {
                let scheduled = await NotificationService.shared.scheduleMorningBrief(
                    hour: hour,
                    minute: minute,
                    storyCount: count
                )
                if !scheduled {
                    self.morningBriefReminderEnabled = false
                }
            } else {
                NotificationService.shared.cancelMorningBrief()
            }
        }
    }

    func personalizedStories(from source: [StoryItem]) -> [StoryItem] {
        let filtered = source.filter { !matchesAnyKeyword($0, keywords: mutedKeywords) }
        guard !preferredCategories.isEmpty || !followedKeywords.isEmpty else {
            return filtered
        }
        return filtered
            .enumerated()
            .sorted { lhs, rhs in
                let leftScore = personalizationScore(for: lhs.element)
                let rightScore = personalizationScore(for: rhs.element)
                if leftScore != rightScore {
                    return leftScore > rightScore
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    private func dedupeCrossRegionForLanguage(_ list: [StoryItem]) -> [StoryItem] {
        guard list.count > 1 else { return list }
        let prefRegion = appLanguage == .fr ? "fr" : "global"
        var regionsByPair: [String: Set<String>] = [:]
        for s in list {
            if let pid = s.crossRegionPairId, !pid.isEmpty {
                regionsByPair[pid, default: []].insert(s.region)
            }
        }
        guard !regionsByPair.isEmpty else { return list }
        return list.filter { s in
            guard let pid = s.crossRegionPairId, let regs = regionsByPair[pid], regs.count >= 2 else {
                return true
            }
            return s.region == prefRegion
        }
    }

    func morningBriefStories() -> [StoryItem] {
        let targetCount = min(10, max(5, morningBriefLength))
        let pool = dedupeCrossRegionForLanguage(
            stories
                .filter { includeFrenchNews || $0.region != "fr" }
                .filter { !matchesAnyKeyword($0, keywords: mutedKeywords) }
        )

        let sorted = pool.sorted { a, b in
            let aPref = personalizationScore(for: a)
            let bPref = personalizationScore(for: b)
            if aPref != bPref { return aPref > bPref }

            let aMulti = a.biasBreakdown.totalSources >= 2 ? 1 : 0
            let bMulti = b.biasBreakdown.totalSources >= 2 ? 1 : 0
            if aMulti != bMulti { return aMulti > bMulti }

            if a.biasBreakdown.totalSources != b.biasBreakdown.totalSources {
                return a.biasBreakdown.totalSources > b.biasBreakdown.totalSources
            }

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
            if chosen.count == targetCount { return chosen }
        }
        for story in sorted where !chosen.contains(where: { $0.id == story.id }) {
            chosen.append(story)
            if chosen.count == targetCount { break }
        }
        return chosen
    }

    private func searchableText(for story: StoryItem) -> String {
        let resumeText = story.resume?.joined(separator: " ") ?? ""
        return "\(story.title) \(story.summary) \(resumeText) \(story.category)"
    }

    private func matchesAnyKeyword(_ story: StoryItem, keywords: [String]) -> Bool {
        let cleaned = keywords
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return false }
        let haystack = searchableText(for: story)
        return cleaned.contains { haystack.localizedCaseInsensitiveContains($0) }
    }

    private func personalizationScore(for story: StoryItem) -> Int {
        var score = 0
        if !preferredCategories.isEmpty, let cat = story.newsCategory, preferredCategories.contains(cat) {
            score += 2
        }
        let cleanedFollowed = followedKeywords
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !cleanedFollowed.isEmpty {
            let haystack = searchableText(for: story)
            for keyword in cleanedFollowed where haystack.localizedCaseInsensitiveContains(keyword) {
                score += 3
            }
        }
        return score
    }

    private func matchesForYou(_ story: StoryItem) -> Bool {
        let hasCategoryPrefs = !preferredCategories.isEmpty
        let hasKeywordPrefs = followedKeywords.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard hasCategoryPrefs || hasKeywordPrefs else { return true }
        let categoryMatch = hasCategoryPrefs && (story.newsCategory.map { preferredCategories.contains($0) } ?? false)
        let keywordMatch = hasKeywordPrefs && matchesAnyKeyword(story, keywords: followedKeywords)
        return categoryMatch || keywordMatch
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
        let categoryFiltered: [StoryItem]
        switch selectedFilter {
        case .all:
            categoryFiltered = dedupeCrossRegionForLanguage(regionFiltered)
        case .perspectives:
            categoryFiltered = dedupeCrossRegionForLanguage(regionFiltered.filter { $0.biasBreakdown.totalSources >= 2 })
        case .world:
            categoryFiltered = dedupeCrossRegionForLanguage(regionFiltered.filter { $0.category.lowercased() == "world" })
        case .business:
            categoryFiltered = dedupeCrossRegionForLanguage(regionFiltered.filter { $0.category.lowercased() == "business" })
        case .tech:
            categoryFiltered = dedupeCrossRegionForLanguage(regionFiltered.filter { $0.category.lowercased() == "tech" })
        case .france:
            categoryFiltered = regionFiltered.filter { $0.category.lowercased() == "france" }
        }
        let personalized = personalizedStories(from: categoryFiltered)
        if forYouOnly {
            return personalized.filter { matchesForYou($0) }
        }
        return personalized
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

    func loadArchiveIfNeeded() async {
        guard archiveStories.isEmpty, !isLoadingArchive else { return }
        isLoadingArchive = true
        defer { isLoadingArchive = false }

        let archiveURLString: String
        let trimmedCloud = cloudFeedURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedCloud.isEmpty, trimmedCloud.hasSuffix("feed.json") {
            archiveURLString = String(trimmedCloud.dropLast("feed.json".count)) + "archive.json"
        } else {
            archiveURLString = "https://xeroxprv.github.io/Sift/archive.json"
        }
        guard let url = URL(string: archiveURLString), url.scheme == "https" else { return }

        do {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            request.setValue("SiftNews/1.0", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            let decoded = try JSONDecoder().decode([ArchiveStoryItem].self, from: data)
            let now = Date()
            archiveStories = decoded.filter { $0.parsedDate <= now.addingTimeInterval(7200) }
            if let cacheURL = archiveCacheURL {
                try? data.write(to: cacheURL, options: .atomic)
            }
        } catch {
            if let cacheURL = archiveCacheURL,
               let cached = try? Data(contentsOf: cacheURL),
               let decoded = try? JSONDecoder().decode([ArchiveStoryItem].self, from: cached) {
                archiveStories = decoded
            }
        }
    }

    private var archiveCacheURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("sift_archive.json")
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
