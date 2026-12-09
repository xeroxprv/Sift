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
        formatter.locale = Locale(identifier: store.appLanguage == .fr ? "fr_FR" : "en_US_POSIX")
        formatter.dateFormat = store.appLanguage == .fr ? "EEEE d MMM" : "EEEE, MMM d"
        return formatter.string(from: Date()).uppercased()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                        mastheadHeader
                            .padding(.horizontal, 20)
                            .padding(.top, 12)
                            .padding(.bottom, 14)

                        filterStrip
                            .padding(.bottom, 12)

                        Divider()
                            .overlay(EditorialTheme.hairline)

                        if let error = store.lastError {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.circle")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .padding(.top, 1)
                                Text(error)
                                    .font(EditorialTheme.caption())
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(EditorialTheme.elevatedSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                            )
                            .padding(.horizontal, 20)
                            .padding(.top, 12)
                        }

                        let stories = store.visibleStories
                        if stories.isEmpty {
                            emptyState
                        } else {
                            if store.selectedFilter == .all && !store.briefStories.isEmpty {
                                morningBriefBanner
                                    .padding(.horizontal, 20)
                                    .padding(.top, 16)
                                    .padding(.bottom, 6)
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
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 24)
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .refreshable {
                await store.refresh()
            }
            .toolbar(.hidden, for: .navigationBar)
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
            .onReceive(NotificationCenter.default.publisher(for: .siftReplayOnboardingTour)) { _ in
                showingSettings = false
                showingMorningBrief = false
                store.showMorningBriefFromLink = false
                store.deepLinkedStory = nil
            }
        }
    }

    private var mastheadHeader: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(formattedToday)
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.5)
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Text("Sift")
                    .font(EditorialTheme.mastheadTitle())
                    .foregroundStyle(EditorialTheme.ink)
            }

            Spacer()

            HStack(spacing: 12) {
                if store.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                        .tint(EditorialTheme.secondaryInk)
                }

                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(EditorialTheme.ink)
                        .frame(width: 36, height: 36)
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                        )
                }
                .buttonStyle(EditorialPressButtonStyle())
                .accessibilityLabel("Feed settings")
            }
        }
    }

    private var filterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .center, spacing: 6) {
                Button {
                    if reduceMotion {
                        store.forYouOnly.toggle()
                    } else {
                        withAnimation(EditorialMotion.spring) {
                            store.forYouOnly.toggle()
                        }
                    }
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(store.t("For You", "Pour vous"))
                            .font(.system(size: 13, weight: store.forYouOnly ? .semibold : .medium))
                    }
                    .foregroundStyle(store.forYouOnly ? EditorialTheme.canvas : EditorialTheme.ink)
                    .padding(.horizontal, 12)
                    .frame(height: 31)
                    .background(store.forYouOnly ? EditorialTheme.ink : EditorialTheme.elevatedSurface)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(EditorialTheme.hairline, lineWidth: store.forYouOnly ? 0 : 0.6)
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(EditorialPressButtonStyle())
                .accessibilityLabel("For You personalized filter")
                .accessibilityAddTraits(store.forYouOnly ? .isSelected : [])

                Rectangle()
                    .fill(EditorialTheme.hairline)
                    .frame(width: 1, height: 15)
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
                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                            .padding(.horizontal, 12.5)
                            .frame(height: 31)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(EditorialTheme.ink)
                                        .matchedGeometryEffect(id: "activeFilter", in: filterNamespace)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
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
            VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .center, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: isCaughtUp ? "checkmark.circle.fill" : "sun.horizon")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(isCaughtUp ? EditorialTheme.ink : EditorialTheme.secondaryInk)
                        Text(store.briefEditionTitle.uppercased())
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.3)
                            .foregroundStyle(EditorialTheme.secondaryInk)
                    }

                    Spacer(minLength: 8)

                    Text(isCaughtUp ? store.t("Caught up", "À jour") : store.t("\(done)/\(total) read", "\(done)/\(total) lus"))
                        .font(.system(size: 11.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(isCaughtUp ? EditorialTheme.secondaryInk : EditorialTheme.tertiaryInk)
                }

                HStack(alignment: .center, spacing: 12) {
                    Text(
                        isCaughtUp
                            ? store.t("You’ve read today’s \(total) essential stories.", "Vous avez lu les \(total) sujets essentiels du jour.")
                            : store.t("Today’s \(total) essential stories, summarized.", "Les \(total) sujets essentiels du jour, résumés.")
                    )
                    .font(.system(size: 16, weight: .medium, design: .serif))
                    .foregroundStyle(EditorialTheme.ink)
                    .lineSpacing(2)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    Image(systemName: "arrow.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(EditorialTheme.ink)
                        .frame(width: 26, height: 26)
                        .background(EditorialTheme.canvas)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                        )
                }

                HStack(spacing: 4) {
                    ForEach(Array(briefItems.enumerated()), id: \.element.id) { _, item in
                        let read = store.completedBriefIDs.contains(item.id)
                        Capsule()
                            .fill(read ? EditorialTheme.ink : EditorialTheme.hairline)
                            .frame(height: 3)
                            .frame(maxWidth: .infinity)
                    }
                }
                .animation(reduceMotion ? .none : EditorialMotion.snappy, value: done)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(EditorialTheme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.6)
            )
        }
        .buttonStyle(EditorialPressButtonStyle())
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "newspaper")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(EditorialTheme.tertiaryInk)
                .padding(.bottom, 2)

            Text(store.t("No stories in this section yet", "Aucun article dans cette section"))
                .font(EditorialTheme.cardHeadline())
                .foregroundStyle(EditorialTheme.ink)
                .multilineTextAlignment(.center)

            Text(store.t("Pull down or tap below to refresh live sources.", "Tirez vers le bas ou touchez ci-dessous pour actualiser."))
                .font(EditorialTheme.summaryCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
                .multilineTextAlignment(.center)

            Button {
                Task { await store.refresh() }
            } label: {
                Label(store.t("Refresh", "Actualiser"), systemImage: "arrow.clockwise")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())
            }
            .buttonStyle(EditorialPressButtonStyle())
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .padding(.vertical, 72)
    }
}
