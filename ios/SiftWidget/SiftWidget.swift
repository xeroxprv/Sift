import SwiftUI
import UIKit
import WidgetKit

// MARK: - Models

struct WidgetStory: Codable, Identifiable {
    let id: String
    let title: String
    let category: String
    let publishedAt: String
    let leadSource: WidgetSource
    let biasBreakdown: WidgetBiasBreakdown
}

struct WidgetSource: Codable {
    let name: String
    let bias: String
}

struct WidgetBiasBreakdown: Codable {
    let leftShare: Double
    let centerShare: Double
    let rightShare: Double
    let totalSources: Int
}

struct WidgetFeedPayload: Codable {
    let stories: [WidgetStory]
}

// MARK: - Theme

private enum WidgetTheme {
    static let canvas = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.047, green: 0.047, blue: 0.055, alpha: 1.0)
            : UIColor(red: 0.980, green: 0.976, blue: 0.965, alpha: 1.0)
    })

    static let ink = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.953, green: 0.949, blue: 0.933, alpha: 1.0)
            : UIColor(red: 0.071, green: 0.071, blue: 0.078, alpha: 1.0)
    })

    static let secondaryInk = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.620, green: 0.616, blue: 0.600, alpha: 1.0)
            : UIColor(red: 0.361, green: 0.357, blue: 0.341, alpha: 1.0)
    })

    static let tertiaryInk = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.408, green: 0.404, blue: 0.388, alpha: 1.0)
            : UIColor(red: 0.557, green: 0.553, blue: 0.533, alpha: 1.0)
    })

    static let hairline = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.141, green: 0.141, blue: 0.161, alpha: 1.0)
            : UIColor(red: 0.894, green: 0.882, blue: 0.855, alpha: 1.0)
    })

    static let biasLeft = Color(red: 0.337, green: 0.451, blue: 0.612)
    static let biasCenter = Color(red: 0.549, green: 0.545, blue: 0.522)
    static let biasRight = Color(red: 0.710, green: 0.412, blue: 0.357)
}

// MARK: - Timeline Provider

struct SiftWidgetEntry: TimelineEntry {
    let date: Date
    let stories: [WidgetStory]
}

struct SiftTimelineProvider: TimelineProvider {
    private static let feedURL = URL(string: "https://raw.githubusercontent.com/xeroxprv/Sift/main/docs/feed.json")!

    func placeholder(in context: Context) -> SiftWidgetEntry {
        SiftWidgetEntry(date: Date(), stories: Self.sampleStories())
    }

    func getSnapshot(in context: Context, completion: @escaping (SiftWidgetEntry) -> Void) {
        let bundled = Self.loadBundledStories()
        completion(SiftWidgetEntry(date: Date(), stories: bundled.isEmpty ? Self.sampleStories() : bundled))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SiftWidgetEntry>) -> Void) {
        Task {
            let stories = await Self.fetchStories()
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
            let entry = SiftWidgetEntry(date: Date(), stories: stories)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    private static func fetchStories() async -> [WidgetStory] {
        var req = URLRequest(url: feedURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4.5)
        req.setValue("SiftWidget/1.0", forHTTPHeaderField: "User-Agent")
        if let (data, response) = try? await URLSession.shared.data(for: req),
           let http = response as? HTTPURLResponse,
           (200...299).contains(http.statusCode),
           let payload = try? JSONDecoder().decode(WidgetFeedPayload.self, from: data),
           !payload.stories.isEmpty {
            return Array(payload.stories.prefix(5))
        }

        let bundled = loadBundledStories()
        return bundled.isEmpty ? sampleStories() : bundled
    }

    private static func loadBundledStories() -> [WidgetStory] {
        guard let url = Bundle.main.url(forResource: "seed_feed", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(WidgetFeedPayload.self, from: data) else {
            return []
        }
        return Array(payload.stories.prefix(5))
    }

    private static func sampleStories() -> [WidgetStory] {
        [
            WidgetStory(
                id: "sample-1",
                title: "Global summits open with focus on trade, energy security, and multilateral talks",
                category: "world",
                publishedAt: "2026-11-29T09:00:00Z",
                leadSource: WidgetSource(name: "BBC News", bias: "center"),
                biasBreakdown: WidgetBiasBreakdown(leftShare: 0.33, centerShare: 0.34, rightShare: 0.33, totalSources: 6)
            ),
            WidgetStory(
                id: "sample-2",
                title: "Central banks signal measured pace as inflation pressures ease across Europe",
                category: "business",
                publishedAt: "2026-11-29T08:30:00Z",
                leadSource: WidgetSource(name: "Financial Times", bias: "center"),
                biasBreakdown: WidgetBiasBreakdown(leftShare: 0.25, centerShare: 0.50, rightShare: 0.25, totalSources: 4)
            )
        ]
    }
}

// MARK: - Views

struct SiftWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SiftWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall:
            smallView
        case .systemMedium:
            mediumView
        case .accessoryRectangular:
            lockScreenView
        default:
            mediumView
        }
    }

    private var smallView: some View {
        let story = entry.stories.first
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Sift")
                    .font(.system(size: 16, weight: .bold, design: .serif))
                    .foregroundStyle(WidgetTheme.ink)
                Spacer()
                if let bd = story?.biasBreakdown, bd.totalSources >= 2 {
                    WidgetSpectrumBar(breakdown: bd, width: 28, height: 3)
                } else {
                    WidgetSpectrumBar(
                        breakdown: WidgetBiasBreakdown(leftShare: 0.33, centerShare: 0.34, rightShare: 0.33, totalSources: 1),
                        width: 22,
                        height: 2.5
                    )
                }
            }

            Spacer(minLength: 2)

            if let story {
                Text(story.title)
                    .font(.system(size: 13.5, weight: .semibold, design: .serif))
                    .foregroundStyle(WidgetTheme.ink)
                    .lineLimit(4)
                    .lineSpacing(1.5)

                Spacer(minLength: 2)

                Text("\(story.leadSource.name) · \(WidgetDateFormatter.format(story.publishedAt))")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(WidgetTheme.tertiaryInk)
                    .lineLimit(1)
            }
        }
        .widgetURL(URL(string: "sift://story/\(story?.id ?? "")"))
        .containerBackground(WidgetTheme.canvas, for: .widget)
    }

    private var mediumView: some View {
        let topTwo = Array(entry.stories.prefix(2))
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("SIFT · TODAY’S BRIEF")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(WidgetTheme.secondaryInk)
                Spacer()
                Text(WidgetDateFormatter.todayHeader())
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(WidgetTheme.tertiaryInk)
            }

            ForEach(Array(topTwo.enumerated()), id: \.element.id) { idx, story in
                Link(destination: URL(string: "sift://story/\(story.id)")!) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(story.title)
                            .font(.system(size: 13.5, weight: .semibold, design: .serif))
                            .foregroundStyle(WidgetTheme.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        HStack(spacing: 6) {
                            Text("\(story.leadSource.name) · \(WidgetDateFormatter.format(story.publishedAt))")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(WidgetTheme.tertiaryInk)
                                .lineLimit(1)
                            Spacer()
                            if story.biasBreakdown.totalSources >= 2 {
                                Text("\(story.biasBreakdown.totalSources) sources")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(WidgetTheme.tertiaryInk)
                                WidgetSpectrumBar(breakdown: story.biasBreakdown, width: 26, height: 2.5)
                            }
                        }
                    }
                }

                if idx == 0 && topTwo.count > 1 {
                    Rectangle()
                        .fill(WidgetTheme.hairline)
                        .frame(height: 0.5)
                }
            }
            Spacer(minLength: 0)
        }
        .widgetURL(URL(string: "sift://brief"))
        .containerBackground(WidgetTheme.canvas, for: .widget)
    }

    private var lockScreenView: some View {
        let story = entry.stories.first
        return VStack(alignment: .leading, spacing: 2) {
            Text("SIFT · \(story?.leadSource.name.uppercased() ?? "NEWS")")
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
            Text(story?.title ?? "Open Sift for today’s top brief")
                .font(.system(size: 12.5, weight: .semibold, design: .serif))
                .lineLimit(2)
        }
        .widgetURL(URL(string: "sift://story/\(story?.id ?? "")"))
        .containerBackground(.clear, for: .widget)
    }
}

private struct WidgetSpectrumBar: View {
    let breakdown: WidgetBiasBreakdown
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 1) {
                if breakdown.leftShare > 0 {
                    Rectangle()
                        .fill(WidgetTheme.biasLeft)
                        .frame(width: max(2, geo.size.width * breakdown.leftShare))
                }
                if breakdown.centerShare > 0 {
                    Rectangle()
                        .fill(WidgetTheme.biasCenter)
                        .frame(width: max(2, geo.size.width * breakdown.centerShare))
                }
                if breakdown.rightShare > 0 {
                    Rectangle()
                        .fill(WidgetTheme.biasRight)
                        .frame(width: max(2, geo.size.width * breakdown.rightShare))
                }
            }
            .clipShape(Capsule())
        }
        .frame(width: width, height: height)
    }
}

private enum WidgetDateFormatter {
    private static let isoFormatter: ISO8601DateFormatter = {
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime]
        return fmt
    }()

    private static let shortDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_GB")
        df.dateFormat = "d MMM · HH:mm"
        return df
    }()

    private static let headerFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US")
        df.dateFormat = "EEE, MMM d"
        return df
    }()

    static func format(_ iso: String) -> String {
        guard let date = isoFormatter.date(from: iso) else { return "" }
        return shortDateFormatter.string(from: date)
    }

    static func todayHeader() -> String {
        headerFormatter.string(from: Date()).uppercased()
    }
}

@main
struct SiftWidget: Widget {
    let kind: String = "SiftWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SiftTimelineProvider()) { entry in
            SiftWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Sift")
        .description("Minimalist headline & multi-source coverage brief.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
