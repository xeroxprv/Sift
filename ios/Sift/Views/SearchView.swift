import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var store: NewsStore
    @State private var query = ""
    @State private var selectedAngle: AngleFilter = .all
    @State private var navigationPath = NavigationPath()
    @State private var isGeneratingLiveBrief = false
    @State private var liveSearchError: String?

    enum AngleFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case left = "Left"
        case center = "Center"
        case right = "Right"

        var id: String { rawValue }
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingLiveStories: [StoryItem] {
        guard !trimmedQuery.isEmpty else { return store.liveSearchStories }
        return store.liveSearchStories.filter {
            $0.title.localizedCaseInsensitiveContains(trimmedQuery)
                || $0.summary.localizedCaseInsensitiveContains(trimmedQuery)
        }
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

        guard !trimmedQuery.isEmpty else { return angleFiltered }

        return angleFiltered.filter { story in
            story.title.localizedCaseInsensitiveContains(trimmedQuery)
                || story.summary.localizedCaseInsensitiveContains(trimmedQuery)
                || (story.resume ?? []).joined(separator: " ").localizedCaseInsensitiveContains(trimmedQuery)
                || story.leadSource.name.localizedCaseInsensitiveContains(trimmedQuery)
                || story.articles.contains { $0.source.name.localizedCaseInsensitiveContains(trimmedQuery) }
        }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Search")
                        .font(EditorialTheme.mastheadTitle())
                        .foregroundStyle(EditorialTheme.ink)

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 14))
                            .foregroundStyle(EditorialTheme.tertiaryInk)

                        TextField("Any topic, headline, or outlet", text: $query)
                            .font(EditorialTheme.bodyCopy())
                            .foregroundStyle(EditorialTheme.ink)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .onSubmit {
                                triggerLiveSearch()
                            }

                        if !query.isEmpty {
                            Button {
                                query = ""
                                liveSearchError = nil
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
                        VStack(alignment: .leading, spacing: 0) {
                            if trimmedQuery.count >= 2 {
                                liveSearchCTACard
                                    .padding(.horizontal, 20)
                                    .padding(.top, 14)
                                    .padding(.bottom, 8)
                            }

                            if !matchingLiveStories.isEmpty {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text("RECENT LIVE DOSSIERS")
                                        .font(EditorialTheme.metaLabel())
                                        .tracking(1.2)
                                        .foregroundStyle(EditorialTheme.tertiaryInk)
                                        .padding(.horizontal, 20)
                                        .padding(.top, 12)
                                        .padding(.bottom, 4)

                                    ForEach(matchingLiveStories) { story in
                                        NavigationLink(value: story) {
                                            StoryRow(
                                                story: story,
                                                showBias: store.showBiasInFeed
                                            )
                                            .padding(.horizontal, 20)
                                        }
                                        .buttonStyle(.plain)

                                        Divider()
                                            .overlay(EditorialTheme.hairline)
                                            .padding(.horizontal, 20)
                                    }
                                }
                            }

                            if results.isEmpty && matchingLiveStories.isEmpty && trimmedQuery.count < 2 {
                                VStack(spacing: 8) {
                                    Text("Search any topic")
                                        .font(EditorialTheme.cardHeadline())
                                        .foregroundStyle(EditorialTheme.ink)
                                    Text("Type any subject—even if it isn’t in today’s feed—to build a live Sift brief with bias, framing, and sources.")
                                        .font(EditorialTheme.summaryCopy())
                                        .foregroundStyle(EditorialTheme.secondaryInk)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(width: proxy.size.width)
                                .padding(.horizontal, 28)
                                .padding(.vertical, 60)
                            } else if results.isEmpty && trimmedQuery.count >= 2 {
                                VStack(spacing: 6) {
                                    Text("Not in today’s edition")
                                        .font(EditorialTheme.cardHeadline())
                                        .foregroundStyle(EditorialTheme.ink)
                                    Text("Tap above to pull live press coverage and build an instant brief for “\(trimmedQuery)”.")
                                        .font(EditorialTheme.summaryCopy())
                                        .foregroundStyle(EditorialTheme.secondaryInk)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(width: proxy.size.width)
                                .padding(.horizontal, 28)
                                .padding(.vertical, 36)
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
                            }
                        }
                        .frame(width: proxy.size.width, alignment: .leading)
                        .padding(.bottom, 24)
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

    private var liveSearchCTACard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)

                Text("ON-DEMAND WEB DOSSIER")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.1)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                if isGeneratingLiveBrief {
                    ProgressView()
                        .controlSize(.small)
                        .tint(EditorialTheme.ink)
                }
            }

            Text("Build Live Sift Brief for “\(trimmedQuery)”")
                .font(.system(size: 16, weight: .semibold, design: .serif))
                .foregroundStyle(EditorialTheme.ink)

            Text("Scans global & French press in real time to assemble the summary, Left/Center/Right stand, loaded-word framing, country lens & primary sources.")
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(EditorialTheme.secondaryInk)
                .lineSpacing(2)

            if let liveSearchError {
                Text(liveSearchError)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(EditorialTheme.biasRight)
            }

            Button {
                triggerLiveSearch()
            } label: {
                HStack {
                    Text(isGeneratingLiveBrief ? "Assembling live brief…" : "Generate Live Brief")
                        .font(.system(size: 13.5, weight: .semibold))
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(EditorialTheme.canvas)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(EditorialTheme.ink)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(isGeneratingLiveBrief)
        }
        .padding(14)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.75)
        )
    }

    private func triggerLiveSearch() {
        let q = trimmedQuery
        guard q.count >= 2, !isGeneratingLiveBrief else { return }
        liveSearchError = nil
        isGeneratingLiveBrief = true

        Task {
            do {
                let story = try await LiveTopicSearchService.shared.searchTopic(
                    query: q,
                    includeFrench: store.includeFrenchNews
                )
                store.saveLiveSearchStory(story)
                isGeneratingLiveBrief = false
                navigationPath.append(story)
            } catch {
                liveSearchError = error.localizedDescription
                isGeneratingLiveBrief = false
            }
        }
    }
}
