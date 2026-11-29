import SwiftUI

struct FeedView: View {
    @EnvironmentObject private var store: NewsStore
    @State private var showingSettings = false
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
                            ForEach(Array(stories.enumerated()), id: \.element.id) { index, story in
                                NavigationLink(value: story) {
                                    StoryRow(
                                        story: story,
                                        showBias: store.showBiasInFeed,
                                        isHero: index == 0 && store.selectedFilter == .all
                                    )
                                    .padding(.horizontal, 20)
                                }
                                .buttonStyle(.plain)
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
            HStack(spacing: 20) {
                ForEach(store.availableFilters) { filter in
                    let isSelected = store.selectedFilter == filter
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            store.selectedFilter = filter
                        }
                    } label: {
                        VStack(spacing: 6) {
                            Text(filter.rawValue)
                                .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? EditorialTheme.ink : EditorialTheme.secondaryInk)

                            Rectangle()
                                .fill(isSelected ? EditorialTheme.ink : Color.clear)
                                .frame(height: 1.5)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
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
