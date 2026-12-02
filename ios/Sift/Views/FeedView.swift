import SwiftUI

struct FeedView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var filterNamespace
    @State private var showingSettings = false
    @State private var showingMorningBrief = false
    @State private var quickOpenArticle: ArticleItem?

    private var formattedToday: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter.string(from: Date()).uppercased()
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        mastheadHeader
                            .padding(.horizontal, 20)
                            .padding(.top, 10)
                            .padding(.bottom, 12)

                        filterStrip
                            .padding(.bottom, 6)

                        Divider()
                            .overlay(EditorialTheme.hairline)

                        if let error = store.lastError {
                            Text(error)
                                .font(EditorialTheme.caption())
                                .foregroundStyle(EditorialTheme.secondaryInk)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 10)
                        }

                        let stories = store.visibleStories
                        if stories.isEmpty {
                            emptyState
                        } else {
                            if store.selectedFilter == .all && !store.briefStories.isEmpty {
                                morningBriefBanner
                                    .padding(.horizontal, 20)
                                    .padding(.top, 14)
                                    .padding(.bottom, 4)
                            }

                            ForEach(Array(stories.enumerated()), id: \.element.id) { index, story in
                                NavigationLink(value: story) {
                                    StoryRow(
                                        story: story,
                                        showBias: store.showBiasInFeed,
                                        isHero: index == 0 && store.selectedFilter == .all,
                                        isRead: store.isRead(story)
                                    )
                                    .padding(.horizontal, 20)
                                }
                                .buttonStyle(EditorialPressButtonStyle())
                                .contextMenu {
                                    Button {
                                        store.toggleSave(story)
                                    } label: {
                                        Label(
                                            store.isSaved(story) ? "Remove Bookmark" : "Save Story",
                                            systemImage: store.isSaved(story) ? "bookmark.slash" : "bookmark"
                                        )
                                    }

                                    if let lead = story.articles.first {
                                        Button {
                                            store.recordArticleRead(lead)
                                            quickOpenArticle = lead
                                        } label: {
                                            Label("Read at \(lead.source.name)", systemImage: "safari")
                                        }
                                    }
                                }

                                if index < stories.count - 1 {
                                    Divider()
                                        .overlay(EditorialTheme.hairline)
                                        .padding(.horizontal, 20)
                                }
                            }
                        }
                    }
                    .frame(width: proxy.size.width, alignment: .leading)
                    .padding(.bottom, 24)
                }
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .refreshable {
                await store.refresh()
            }
            .navigationBarHidden(true)
            .navigationDestination(for: StoryItem.self) { story in
                StoryDetailView(story: story)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsSheet()
                    .environmentObject(store)
            }
            .fullScreenCover(isPresented: $showingMorningBrief) {
                MorningBriefView()
                    .environmentObject(store)
            }
            .fullScreenCover(isPresented: $store.showMorningBriefFromLink) {
                MorningBriefView()
                    .environmentObject(store)
            }
            .sheet(item: $store.deepLinkedStory) { story in
                NavigationStack {
                    StoryDetailView(story: story)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Done") {
                                    store.deepLinkedStory = nil
                                }
                            }
                        }
                }
            }
            .sheet(item: $quickOpenArticle) { article in
                if let url = URL(string: article.url) {
                    SafariView(url: url, entersReaderIfAvailable: store.openInReaderMode)
                        .ignoresSafeArea()
                }
            }
        }
    }

    private var mastheadHeader: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text(formattedToday)
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.4)
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Text("Sift")
                    .font(EditorialTheme.mastheadTitle())
                    .foregroundStyle(EditorialTheme.ink)
            }

            Spacer()

            HStack(spacing: 14) {
                if store.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                        .tint(EditorialTheme.secondaryInk)
                }

                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(EditorialTheme.ink)
                        .frame(width: 34, height: 34)
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(Circle())
                }
                .accessibilityLabel("Feed settings")
            }
        }
    }

    private var filterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    if reduceMotion {
                        store.forYouOnly.toggle()
                    } else {
                        withAnimation(EditorialMotion.spring) {
                            store.forYouOnly.toggle()
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .semibold))
                        Text("For You")
                            .font(.system(size: 13.5, weight: store.forYouOnly ? .semibold : .medium))
                    }
                    .foregroundStyle(store.forYouOnly ? EditorialTheme.canvas : EditorialTheme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                    .background(store.forYouOnly ? EditorialTheme.ink : EditorialTheme.elevatedSurface)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule().stroke(EditorialTheme.hairline, lineWidth: store.forYouOnly ? 0 : 0.6)
                    )
                }
                .buttonStyle(EditorialPressButtonStyle())
                .accessibilityLabel("For You personalized filter")
                .accessibilityAddTraits(store.forYouOnly ? .isSelected : [])

                Rectangle()
                    .fill(EditorialTheme.hairline)
                    .frame(width: 1, height: 16)
                    .padding(.horizontal, 2)

                ForEach(store.availableFilters) { filter in
                    let isSelected = store.selectedFilter == filter
                    Button {
                        if reduceMotion {
                            store.selectedFilter = filter
                        } else {
                            withAnimation(EditorialMotion.spring) {
                                store.selectedFilter = filter
                            }
                        }
                    } label: {
                        Text(filter.rawValue)
                            .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 6.5)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(EditorialTheme.ink)
                                        .matchedGeometryEffect(id: "activeFilter", in: filterNamespace)
                                }
                            }
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
        }
    }

    private var morningBriefBanner: some View {
        let briefItems = store.morningBriefStories()
        let total = briefItems.count
        let done = store.briefCompletedCount
        let isCaughtUp = total > 0 && done >= total

        return Button {
            showingMorningBrief = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: isCaughtUp ? "checkmark.circle.fill" : "sun.horizon")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                        Text(store.briefEditionTitle.uppercased())
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.1)
                            .foregroundStyle(EditorialTheme.secondaryInk)
                    }

                    Spacer()

                    Text(isCaughtUp ? store.t("Caught up", "À jour") : store.t("\(done)/\(total) read", "\(done)/\(total) lus"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }

                HStack {
                    Text(
                        isCaughtUp
                            ? store.t("You’ve read today’s \(total) essential stories.", "Vous avez lu les \(total) sujets essentiels du jour.")
                            : store.t("Today’s \(total) essential stories, summarized.", "Les \(total) sujets essentiels du jour, résumés.")
                    )
                        .font(.system(size: 15.5, weight: .medium, design: .serif))
                        .foregroundStyle(EditorialTheme.ink)
                        .lineLimit(1)

                    Spacer()

                    Image(systemName: "arrow.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                }

                HStack(spacing: 4) {
                    ForEach(Array(briefItems.enumerated()), id: \.element.id) { _, item in
                        let read = store.completedBriefIDs.contains(item.id)
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(read ? EditorialTheme.ink : EditorialTheme.hairline)
                            .frame(height: 2.5)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(14)
            .background(EditorialTheme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
        }
        .buttonStyle(EditorialPressButtonStyle())
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text("No stories in this section yet")
                .font(EditorialTheme.cardHeadline())
                .foregroundStyle(EditorialTheme.ink)
            Text("Pull down to refresh live sources.")
                .font(EditorialTheme.summaryCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
}
