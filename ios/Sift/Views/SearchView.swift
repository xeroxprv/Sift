import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var store: NewsStore
    @State private var query = ""
    @State private var selectedAngle: AngleFilter = .all

    enum AngleFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case left = "Left"
        case center = "Center"
        case right = "Right"

        var id: String { rawValue }
    }

    private var results: [StoryItem] {
        let base = store.stories.filter { store.includeFrenchNews || $0.region != "fr" }

        let angleFiltered: [StoryItem]
        switch selectedAngle {
        case .all:
            angleFiltered = base
        case .left:
            angleFiltered = base.filter { $0.articles.contains { $0.source.bias.bucket == .left } }
        case .center:
            angleFiltered = base.filter { $0.articles.contains { $0.source.bias.bucket == .center } }
        case .right:
            angleFiltered = base.filter { $0.articles.contains { $0.source.bias.bucket == .right } }
        }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return angleFiltered }

        return angleFiltered.filter { story in
            story.title.localizedCaseInsensitiveContains(trimmed)
                || story.summary.localizedCaseInsensitiveContains(trimmed)
                || (story.resume ?? []).joined(separator: " ").localizedCaseInsensitiveContains(trimmed)
                || story.leadSource.name.localizedCaseInsensitiveContains(trimmed)
                || story.articles.contains { $0.source.name.localizedCaseInsensitiveContains(trimmed) }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Search")
                        .font(EditorialTheme.mastheadTitle())
                        .foregroundStyle(EditorialTheme.ink)

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 14))
                            .foregroundStyle(EditorialTheme.tertiaryInk)

                        TextField("Topics, headlines, or outlets", text: $query)
                            .font(EditorialTheme.bodyCopy())
                            .foregroundStyle(EditorialTheme.ink)
                            .autocorrectionDisabled()

                        if !query.isEmpty {
                            Button {
                                query = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                    )

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(AngleFilter.allCases) { angle in
                                let active = selectedAngle == angle
                                Button {
                                    selectedAngle = angle
                                } label: {
                                    Text(angle.rawValue)
                                        .font(.system(size: 12, weight: active ? .semibold : .medium))
                                        .foregroundStyle(active ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(active ? EditorialTheme.ink : EditorialTheme.elevatedSurface)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)

                Divider()
                    .overlay(EditorialTheme.hairline)

                GeometryReader { proxy in
                    ScrollView {
                        if results.isEmpty {
                            VStack(spacing: 8) {
                                Text("No matching stories")
                                    .font(EditorialTheme.cardHeadline())
                                    .foregroundStyle(EditorialTheme.ink)
                                Text("Try another keyword or perspective filter.")
                                    .font(EditorialTheme.summaryCopy())
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                            }
                            .frame(width: proxy.size.width)
                            .padding(.vertical, 60)
                        } else {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(results.enumerated()), id: \.element.id) { index, story in
                                    NavigationLink(value: story) {
                                        StoryRow(
                                            story: story,
                                            showBias: store.showBiasInFeed
                                        )
                                        .padding(.horizontal, 20)
                                    }
                                    .buttonStyle(.plain)

                                    if index < results.count - 1 {
                                        Divider()
                                            .overlay(EditorialTheme.hairline)
                                            .padding(.horizontal, 20)
                                    }
                                }
                            }
                            .frame(width: proxy.size.width, alignment: .leading)
                            .padding(.bottom, 24)
                        }
                    }
                }
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .navigationBarHidden(true)
            .navigationDestination(for: StoryItem.self) { story in
                StoryDetailView(story: story)
            }
        }
    }
}
