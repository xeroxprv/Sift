import SwiftUI

struct FeedView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var filterNamespace
    @AppStorage("sift.hasCompletedOnboarding.v1") private var hasCompletedOnboarding = false
    @AppStorage("sift.appOpenCount.v1") private var appOpenCount = 0
    @State private var dismissedWelcomeHeaderSession = false
    @State private var showingSettings = false
    @State private var showingMorningBrief = false
    @State private var quickOpenArticle: ArticleItem?

    private var formattedToday: String {
        let formatter = DateFormatter()
        let isFr = store.appLanguage == .fr
        formatter.locale = Locale(identifier: isFr ? "fr_FR" : "en_US_POSIX")
        formatter.dateFormat = isFr ? "EEE d MMM" : "EEE, MMM d"
        let datePart = formatter.string(from: Date()).replacingOccurrences(of: ".", with: "").uppercased()
        if let gen = EditorialDateParser.parse(store.generatedAt) {
            let tf = DateFormatter()
            tf.dateFormat = isFr ? "HH'h'mm" : "HH:mm"
            let timeStr = tf.string(from: gen)
            return isFr ? "\(datePart) · ÉDITION \(timeStr)" : "\(datePart) · \(timeStr) EDITION"
        }
        return datePart
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                        if !hasCompletedOnboarding && appOpenCount <= 10 && !dismissedWelcomeHeaderSession {
                            welcomeTourHeader
                        }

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
                                        isFeatured: index > 0 && index % 4 == 0 && store.selectedFilter == .all,
                                        isRead: store.isRead(story),
                                        showThumbnail: true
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

                            VStack(spacing: 4) {
                                Rectangle()
                                    .fill(EditorialTheme.ink)
                                    .frame(height: 1.25)
                                    .padding(.bottom, 10)
                                Text("Sift")
                                    .font(.system(size: 18, weight: .bold, design: .serif))
                                    .foregroundStyle(EditorialTheme.ink)
                                Text(store.t("Independent, ad-free edition · 95 newsrooms", "Édition indépendante, sans publicité · 95 rédactions"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 20)
                            .padding(.top, 20)
                            .padding(.bottom, 8)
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

    private var welcomeTourHeader: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.t("WELCOME TO SIFT", "BIENVENUE SUR SIFT"))
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Text(store.t(
                    "See how we compare Left, Center & Right and track 2027 programs.",
                    "Découvrez comment comparer Gauche, Centre & Droite et les programmes 2027."
                ))
                .font(.system(size: 12))
                .foregroundStyle(EditorialTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button {
                dismissedWelcomeHeaderSession = true
                NotificationCenter.default.post(name: .siftReplayOnboardingTour, object: nil)
            } label: {
                Text(store.t("Take tour", "Découvrir Sift"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(EditorialTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
            }
            .buttonStyle(EditorialPressButtonStyle())

            Button {
                dismissedWelcomeHeaderSession = true
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .frame(width: 26, height: 26)
                    .overlay(
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.t("Hide for this session", "Masquer pour cette session"))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(EditorialTheme.elevatedSurface)
        .overlay(alignment: .bottom) {
            Divider().overlay(EditorialTheme.hairline)
        }
    }

    private var mastheadHeader: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(EditorialTheme.ink)
                .frame(height: 1.5)

            HStack(alignment: .center) {
                Text(formattedToday)
                    .font(.system(size: 10.5, weight: .medium))
                    .tracking(0.9)
                    .monospacedDigit()
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineLimit(1)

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
                            .font(.system(size: 15, weight: .regular))
                            .foregroundStyle(EditorialTheme.ink.opacity(0.82))
                            .padding(4)
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                    .accessibilityLabel("Feed settings")
                }
            }
            .padding(.top, 7)

            Text("Sift")
                .font(.system(size: 38, weight: .bold, design: .serif))
                .tracking(-0.8)
                .foregroundStyle(EditorialTheme.ink)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 2)
                .padding(.bottom, 10)

            Rectangle()
                .fill(EditorialTheme.ink)
                .frame(height: 1.25)

            Rectangle()
                .fill(EditorialTheme.hairline)
                .frame(height: 0.5)
                .padding(.top, 2.5)
        }
    }

    private var filterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .center, spacing: 20) {
                Button {
                    if reduceMotion {
                        store.forYouOnly.toggle()
                    } else {
                        withAnimation(EditorialMotion.spring) {
                            store.forYouOnly.toggle()
                        }
                    }
                } label: {
                    VStack(spacing: 5) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(store.forYouOnly ? EditorialTheme.ink : EditorialTheme.tertiaryInk.opacity(0.45))
                                .frame(width: 5, height: 5)
                            Text(store.t("For You", "Pour vous"))
                                .font(.system(size: 13.5, weight: store.forYouOnly ? .semibold : .regular))
                                .foregroundStyle(store.forYouOnly ? EditorialTheme.ink : EditorialTheme.secondaryInk)
                        }
                        Rectangle()
                            .fill(store.forYouOnly ? EditorialTheme.ink : Color.clear)
                            .frame(height: 1.5)
                    }
                }
                .buttonStyle(EditorialPressButtonStyle())
                .accessibilityLabel("For You personalized filter")
                .accessibilityAddTraits(store.forYouOnly ? .isSelected : [])

                Rectangle()
                    .fill(EditorialTheme.hairline)
                    .frame(width: 0.75, height: 13)
                    .padding(.bottom, 5)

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
                        VStack(spacing: 5) {
                            Text(filter.rawValue)
                                .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? EditorialTheme.ink : EditorialTheme.secondaryInk)
                            Rectangle()
                                .fill(isSelected ? EditorialTheme.ink : Color.clear)
                                .frame(height: 1.5)
                        }
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
        }
    }

    private var morningBriefBanner: some View {
        let briefItems = store.morningBriefStories()
        let total = briefItems.count
        let done = store.briefCompletedCount
        let isCaughtUp = total > 0 && done >= total
        let previewItems = Array(briefItems.prefix(3))
        let remaining = max(0, total - previewItems.count)
        let statusLabel = isCaughtUp
            ? store.t("Read", "Lu")
            : (done > 0 ? store.t("\(done)/\(total) read", "\(done)/\(total) lus") : store.t("\(total) stories", "\(total) sujets"))

        return Button {
            showingMorningBrief = true
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Rectangle()
                    .fill(EditorialTheme.ink)
                    .frame(height: 1.5)

                HStack(alignment: .firstTextBaseline) {
                    Text(store.briefEditionTitle.uppercased())
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(EditorialTheme.secondaryInk)

                    Spacer(minLength: 8)

                    Text(statusLabel)
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }
                .padding(.top, 10)
                .padding(.bottom, 8)

                ForEach(Array(previewItems.enumerated()), id: \.element.id) { idx, item in
                    let isRead = store.completedBriefIDs.contains(item.id)
                    Divider()
                        .overlay(EditorialTheme.hairline)

                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(String(format: "%02d", idx + 1))
                            .font(.system(size: 12.5, weight: .regular, design: .serif))
                            .italic()
                            .monospacedDigit()
                            .foregroundStyle(EditorialTheme.tertiaryInk)

                        Text(item.title)
                            .font(.system(size: 15.5, weight: .medium, design: .serif))
                            .foregroundStyle(isRead ? EditorialTheme.secondaryInk : EditorialTheme.ink)
                            .lineLimit(1)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(.vertical, 7)
                }

                Divider()
                    .overlay(EditorialTheme.hairline)

                HStack {
                    if remaining > 0 {
                        Text(store.t("+ \(remaining) more", "+ \(remaining) autres sujets"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                    }

                    Spacer()

                    Text(
                        isCaughtUp
                            ? store.t("Review edition →", "Relire l’édition →")
                            : store.t("Read all \(total) stories →", "Lire les \(total) sujets →")
                    )
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                }
                .padding(.top, 8)
                .padding(.bottom, 10)

                Divider()
                    .overlay(EditorialTheme.hairline)
            }
            .contentShape(Rectangle())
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
