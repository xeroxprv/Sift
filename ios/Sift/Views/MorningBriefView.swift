import SwiftUI

struct MorningBriefView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var currentIndex: Int = 0
    @State private var stepDirection: Int = 1
    @State private var detailStory: StoryItem?
    @State private var showingSettings = false
    @State private var showingFeedback = false
    @State private var cachedStories: [StoryItem] = []

    private var stories: [StoryItem] {
        cachedStories.isEmpty ? store.morningBriefStories() : cachedStories
    }

    private func navigate(to newIndex: Int) {
        let clamped = max(0, min(stories.count, newIndex))
        guard clamped != currentIndex else { return }
        if reduceMotion {
            currentIndex = clamped
        } else {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                currentIndex = clamped
            }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topProgressHeader
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 9)

                Divider()
                    .overlay(EditorialTheme.hairline)

                if stories.isEmpty {
                    Spacer()
                    Text("No stories loaded yet.")
                        .font(EditorialTheme.summaryCopy())
                        .foregroundStyle(EditorialTheme.secondaryInk)
                    Spacer()
                } else {
                    TabView(selection: $currentIndex) {
                        ForEach(Array(stories.enumerated()), id: \.element.id) { idx, story in
                            BriefStoryPage(
                                story: story,
                                onOpenFullStory: {
                                    detailStory = story
                                },
                                onTapPrevious: {
                                    navigate(to: idx - 1)
                                },
                                onTapNext: {
                                    navigate(to: idx + 1)
                                }
                            )
                            .tag(idx)
                        }

                        caughtUpPage
                            .tag(stories.count)
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .task(id: currentIndex) {
                        guard currentIndex < stories.count else { return }
                        let story = stories[currentIndex]
                        try? await Task.sleep(nanoseconds: 320_000_000)
                        guard !Task.isCancelled else { return }
                        store.markBriefStoryRead(story.id)
                        store.markAsRead(story)
                    }
                    .onChange(of: stories.count) { _, newCount in
                        if currentIndex > newCount {
                            currentIndex = max(0, newCount)
                        }
                    }

                    bottomNavBar
                }
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                if cachedStories.isEmpty {
                    cachedStories = store.morningBriefStories()
                }
                if let first = stories.first {
                    store.markBriefStoryRead(first.id)
                    store.markAsRead(first)
                }
            }
            .sheet(isPresented: $showingSettings, onDismiss: {
                cachedStories = store.morningBriefStories()
                if currentIndex > cachedStories.count {
                    currentIndex = max(0, cachedStories.count)
                }
            }) {
                SettingsSheet()
                    .environmentObject(store)
            }
            .sheet(item: $detailStory) { story in
                NavigationStack {
                    StoryDetailView(story: story)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Close") {
                                    detailStory = nil
                                }
                            }
                        }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .siftReplayOnboardingTour)) { _ in
                showingSettings = false
                detailStory = nil
                dismiss()
            }
        }
        .sheet(isPresented: $showingFeedback) {
            FeedbackSheet(context: FeedbackContext(id: "brief", type: "brief", title: store.briefEditionTitle))
        }
    }

    private var topProgressHeader: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.briefEditionTitle.uppercased())
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.3)
                        .foregroundStyle(EditorialTheme.secondaryInk)

                    Text(currentIndex < stories.count
                         ? store.t("Story \(currentIndex + 1) of \(stories.count)", "Sujet \(currentIndex + 1) sur \(stories.count)")
                         : store.t("Edition Complete", "Édition terminée"))
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? .none : EditorialMotion.snappy, value: currentIndex)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)
                            .frame(width: 34, height: 34)
                            .background(EditorialTheme.elevatedSurface)
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                            )
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                    .accessibilityLabel("Customize Morning Brief")

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(EditorialTheme.ink)
                            .frame(width: 34, height: 34)
                            .background(EditorialTheme.elevatedSurface)
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                            )
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                    .accessibilityLabel("Close brief")
                }
            }

            HStack(spacing: 5) {
                ForEach(0..<max(1, stories.count), id: \.self) { idx in
                    let isRead = idx <= currentIndex
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(EditorialTheme.hairline)
                        Capsule()
                            .fill(EditorialTheme.ink)
                            .scaleEffect(x: isRead ? 1 : 0, y: 1, anchor: .leading)
                            .animation(reduceMotion ? .none : EditorialMotion.snappy, value: currentIndex)
                    }
                    .frame(height: 3)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if idx < stories.count {
                            navigate(to: idx)
                        }
                    }
                }
            }
        }
    }

    private var caughtUpPage: some View {
        GeometryReader { proxy in
            VStack(spacing: 14) {
                Spacer()

                Image(systemName: "checkmark")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(EditorialTheme.ink)
                    .frame(width: 56, height: 56)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                    )
                    .padding(.bottom, 4)

                Text(store.briefEditionTitle.uppercased())
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.4)
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Text(store.t("You’re all caught up", "Vous êtes à jour"))
                    .font(EditorialTheme.heroHeadline())
                    .foregroundStyle(EditorialTheme.ink)

                Text(store.t(
                    "You’ve read today’s \(stories.count) essential stories—with full context across perspectives.",
                    "Vous avez lu les \(stories.count) sujets essentiels du jour avec le contexte complet."
                ))
                    .font(EditorialTheme.bodyCopy())
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 36)

                Button {
                    dismiss()
                } label: {
                    Text(store.t("Back to Today", "Retour à la une"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(EditorialTheme.canvas)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 13)
                        .background(EditorialTheme.ink)
                        .clipShape(Capsule())
                }
                .buttonStyle(EditorialPressButtonStyle())
                .padding(.top, 10)

                Button {
                    showingFeedback = true
                } label: {
                    Label(store.t("Send feedback on today’s brief", "Donner votre avis sur ce brief"), systemImage: "bubble.left.and.text.bubble.right")
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.secondaryInk)
                }
                .buttonStyle(.plain)
                .padding(.top, 6)

                Spacer()
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .background {
                StoryEdgeTapZones(
                    totalWidth: proxy.size.width,
                    onTapPrevious: { navigate(to: currentIndex - 1) },
                    onTapNext: { navigate(to: currentIndex + 1) }
                )
            }
        }
    }

    private var bottomNavBar: some View {
        HStack(alignment: .center) {
            Button {
                navigate(to: currentIndex - 1)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                    Text(store.t("Previous", "Précédent"))
                        .font(.system(size: 14, weight: .medium))
                }
                .foregroundStyle(currentIndex > 0 ? EditorialTheme.ink : EditorialTheme.tertiaryInk)
                .padding(.vertical, 9)
                .padding(.trailing, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(EditorialPressButtonStyle())
            .disabled(currentIndex == 0)

            Spacer()

            if currentIndex < stories.count - 1 {
                Button {
                    navigate(to: currentIndex + 1)
                } label: {
                    HStack(spacing: 5) {
                        Text(store.t("Next Story", "Suivant"))
                            .font(.system(size: 14, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())
                }
                .buttonStyle(EditorialPressButtonStyle())
            } else if currentIndex == stories.count - 1 {
                Button {
                    navigate(to: stories.count)
                } label: {
                    HStack(spacing: 5) {
                        Text(store.t("Finish Brief", "Terminer"))
                            .font(.system(size: 14, weight: .semibold))
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())
                }
                .buttonStyle(EditorialPressButtonStyle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 14)
        .background(EditorialTheme.canvas)
        .overlay(alignment: .top) {
            Divider().overlay(EditorialTheme.hairline)
        }
    }
}

private struct StoryEdgeTapZones: View {
    let totalWidth: CGFloat
    let onTapPrevious: () -> Void
    let onTapNext: () -> Void

    var body: some View {
        let edgeWidth = max(0, totalWidth * 0.22)
        HStack(spacing: 0) {
            Color.clear
                .frame(width: edgeWidth)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: onTapPrevious)

            Spacer(minLength: 0)

            Color.clear
                .frame(width: edgeWidth)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: onTapNext)
        }
        .accessibilityHidden(true)
    }
}

private struct BriefStoryPage: View {
    @EnvironmentObject private var store: NewsStore
    let story: StoryItem
    let onOpenFullStory: () -> Void
    let onTapPrevious: () -> Void
    let onTapNext: () -> Void

    @State private var paragraphs: [String] = []
    @State private var hdImageURL: String?
    @State private var showingVisionGuide = false

    private var displayedParagraphs: [String] {
        if !paragraphs.isEmpty { return paragraphs }
        if let pre = story.resume, !pre.isEmpty { return pre }
        return story.summary.isEmpty ? [] : [story.summary]
    }

    private var resolvedHeroURL: URL? {
        guard let imgStr = hdImageURL ?? story.imageUrl,
              let upgraded = ImageURLUpgrader.upgrade(imgStr) else {
            return nil
        }
        return URL(string: upgraded)
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Text(story.categoryDisplay)
                                .font(EditorialTheme.metaLabel())
                                .tracking(1.2)
                                .foregroundStyle(EditorialTheme.secondaryInk)
                            Text("·")
                                .font(EditorialTheme.metaLabel())
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                            Text(story.publishedDisplay)
                                .font(EditorialTheme.metaLabel())
                                .monospacedDigit()
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                        .lineLimit(1)

                        Text(story.title)
                            .font(EditorialTheme.detailHeadline())
                            .tracking(-0.25)
                            .foregroundStyle(EditorialTheme.ink)
                            .lineSpacing(3.5)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        HStack(alignment: .center, spacing: 6) {
                            Text(story.leadSource.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(EditorialTheme.secondaryInk)
                                .lineLimit(1)
                            if let ownership = story.leadSource.ownership {
                                Text("·")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                                OwnershipMicroLabel(ownership: ownership)
                            }
                        }
                        .padding(.top, 2)
                    }

                    if let url = resolvedHeroURL {
                        StoryHeroImage(url: url, height: 210)
                    } else {
                        Divider()
                            .overlay(EditorialTheme.hairline)
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(Array(displayedParagraphs.enumerated()), id: \.offset) { _, para in
                            Text(para)
                                .font(.system(size: 16.5, weight: .regular))
                                .foregroundStyle(EditorialTheme.ink.opacity(0.90))
                                .lineSpacing(6)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .center, spacing: 8) {
                            Text("PERSPECTIVE")
                                .font(EditorialTheme.metaLabel())
                                .tracking(1.2)
                                .foregroundStyle(EditorialTheme.tertiaryInk)

                            Spacer(minLength: 6)

                            if story.biasBreakdown.totalSources >= 2 {
                                Text("\(story.biasBreakdown.totalSources) sources")
                                    .font(EditorialTheme.caption())
                                    .monospacedDigit()
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                                MicroSpectrumBar(breakdown: story.biasBreakdown, width: 42, height: 3.5)
                            }
                        }

                        Divider()
                            .overlay(EditorialTheme.hairline)

                        HStack(alignment: .center, spacing: 10) {
                            HStack(spacing: 6) {
                                SubtleBiasTag(bias: story.visionComparison?.placedBias ?? story.leadSource.bias)
                                Button {
                                    showingVisionGuide = true
                                } label: {
                                    Image(systemName: "info.circle")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(EditorialTheme.secondaryInk)
                                        .padding(2)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(EditorialPressButtonStyle())
                                .accessibilityLabel("Placement & methodology details")
                            }

                            Spacer(minLength: 8)

                            Button {
                                onOpenFullStory()
                            } label: {
                                HStack(spacing: 5) {
                                    Text("Full Analysis")
                                        .font(.system(size: 13.5, weight: .semibold))
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .foregroundStyle(EditorialTheme.ink)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(EditorialPressButtonStyle())
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                    )
                    .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 32)
                .frame(width: proxy.size.width, alignment: .topLeading)
                .frame(minHeight: proxy.size.height, alignment: .topLeading)
                .background {
                    StoryEdgeTapZones(
                        totalWidth: proxy.size.width,
                        onTapPrevious: onTapPrevious,
                        onTapNext: onTapNext
                    )
                }
            }
        }
        .sheet(isPresented: $showingVisionGuide) {
            VisionGuideSheet(story: story)
        }
        .task(id: story.id) {
            let initial = story.resume ?? []
            if !initial.isEmpty { paragraphs = initial }
            let total = initial.reduce(0) { $0 + $1.count }
            if total < 380 {
                let res = await StoryBriefService.shared.brief(for: story)
                if !res.paragraphs.isEmpty { paragraphs = res.paragraphs }
                if let hd = res.hdImageURL { hdImageURL = hd }
            }
        }
    }
}
