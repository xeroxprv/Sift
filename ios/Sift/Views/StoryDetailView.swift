import SwiftUI

struct StoryDetailView: View {
    @EnvironmentObject private var store: NewsStore
    let story: StoryItem

    @State private var activeArticle: ArticleItem?
    @State private var resumeParagraphs: [String] = []
    @State private var hdImageURL: String?
    @State private var isLoadingBrief = false
    @State private var visionComparison: VisionComparison?
    @State private var isLoadingVision = false
    @State private var showingVisionGuide = false

    private var displayedParagraphs: [String] {
        if !resumeParagraphs.isEmpty {
            return resumeParagraphs
        }
        if let prebuilt = story.resume, !prebuilt.isEmpty {
            return prebuilt
        }
        return story.summary.isEmpty ? [] : [story.summary]
    }

    private var effectiveImageURL: URL? {
        let candidate = hdImageURL ?? story.imageUrl
        return candidate.flatMap { ImageURLUpgrader.upgrade($0) }.flatMap(URL.init)
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 20) {
                    headerSection

                    if let url = effectiveImageURL {
                        StoryHeroImage(url: url)
                    }

                    storyResumeSection

                    if let timeline = story.timeline, timeline.count >= 2 {
                        Divider()
                            .overlay(EditorialTheme.hairline)
                            .padding(.vertical, 2)

                        storySoFarSection(timeline: timeline)
                    }

                    Divider()
                        .overlay(EditorialTheme.hairline)
                        .padding(.vertical, 2)

                    visionComparisonSection

                    Divider()
                        .overlay(EditorialTheme.hairline)
                        .padding(.vertical, 2)

                    coverageSection

                    if story.articles.count > 1 {
                        allSourcesSection
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 36)
                .frame(width: proxy.size.width, alignment: .leading)
            }
        }
        .background(EditorialTheme.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 14) {
                    if let url = story.leadArticleURL {
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 15))
                                .foregroundStyle(EditorialTheme.ink)
                        }
                    }

                    Button {
                        store.toggleSave(story)
                    } label: {
                        Image(systemName: store.isSaved(story) ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 15))
                            .foregroundStyle(EditorialTheme.ink)
                    }
                    .accessibilityLabel(store.isSaved(story) ? "Remove bookmark" : "Save story")
                }
            }
        }
        .sheet(item: $activeArticle) { article in
            if let url = URL(string: article.url) {
                SafariView(url: url, entersReaderIfAvailable: store.openInReaderMode)
                    .ignoresSafeArea()
            }
        }
        .sheet(isPresented: $showingVisionGuide) {
            VisionGuideSheet()
        }
        .task(id: story.id) {
            let initial = story.resume ?? []
            if !initial.isEmpty {
                resumeParagraphs = initial
            }
            visionComparison = story.visionComparison ?? VisionAnalysisService.fallbackVision(for: story, briefParagraphs: initial)

            isLoadingBrief = true
            let briefResult = await StoryBriefService.shared.brief(for: story)
            if !briefResult.paragraphs.isEmpty {
                resumeParagraphs = briefResult.paragraphs
            }
            if let upgraded = briefResult.hdImageURL {
                hdImageURL = upgraded
            }
            isLoadingBrief = false

            if story.visionComparison?.isAIGenerated != true {
                isLoadingVision = true
                let briefForAnalysis = !resumeParagraphs.isEmpty ? resumeParagraphs : initial
                visionComparison = await VisionAnalysisService.shared.vision(
                    for: story,
                    briefParagraphs: briefForAnalysis
                )
                isLoadingVision = false
            }
        }
    }

    private var headerSection: some View {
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
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Text("·")
                    .font(EditorialTheme.metaLabel())
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Text(story.leadSource.name)
                    .font(EditorialTheme.metaLabel())
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .lineLimit(1)
            }
            .lineLimit(1)

            Text(story.title)
                .font(EditorialTheme.detailHeadline())
                .foregroundStyle(EditorialTheme.ink)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var storyResumeSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("STORY BRIEF")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                if isLoadingBrief {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(EditorialTheme.tertiaryInk)
                }
            }

            if !displayedParagraphs.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(displayedParagraphs.enumerated()), id: \.offset) { _, paragraph in
                        Text(paragraph)
                            .font(.system(size: 16.5, weight: .regular))
                            .foregroundStyle(EditorialTheme.ink.opacity(0.92))
                            .lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

            if let leadArticle = story.articles.first {
                Button {
                    open(article: leadArticle)
                } label: {
                    HStack {
                        Text("Read full original at \(leadArticle.source.name)")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
    }

    private var visionComparisonSection: some View {
        let vision = visionComparison ?? VisionAnalysisService.fallbackVision(for: story, briefParagraphs: displayedParagraphs)
        let leftOutlets = uniqueOutletNames(for: .left)
        let centerOutlets = uniqueOutletNames(for: .center)
        let rightOutlets = uniqueOutletNames(for: .right)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text("ARTICLE STAND & PERSPECTIVES")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                if isLoadingVision {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(EditorialTheme.tertiaryInk)
                }

                Spacer()

                Button {
                    showingVisionGuide = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11.5))
                        Text("Guide")
                            .font(EditorialTheme.caption())
                    }
                    .foregroundStyle(EditorialTheme.secondaryInk)
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 14) {
                ArticlePlacementTrack(
                    placedBias: vision.placedBias,
                    leadOutletName: story.leadSource.name
                )

                Text(vision.keyDifference)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(EditorialTheme.ink.opacity(0.92))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Divider()
                    .overlay(EditorialTheme.hairline)

                visionBlock(
                    label: "LEFT",
                    outlets: leftOutlets,
                    color: EditorialTheme.biasLeft,
                    text: vision.leftVision,
                    emptyNote: "No Left-leaning source in this cluster yet.",
                    isPlacedHere: vision.placedBias.bucket == .left
                )

                visionBlock(
                    label: "CENTER",
                    outlets: centerOutlets,
                    color: EditorialTheme.biasCenter,
                    text: vision.centerVision,
                    emptyNote: "No Center source in this cluster yet.",
                    isPlacedHere: vision.placedBias.bucket == .center
                )

                visionBlock(
                    label: "RIGHT",
                    outlets: rightOutlets,
                    color: EditorialTheme.biasRight,
                    text: vision.rightVision,
                    emptyNote: "No Right-leaning source in this cluster yet.",
                    isPlacedHere: vision.placedBias.bucket == .right
                )
            }
            .padding(16)
            .background(EditorialTheme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
        }
    }

    private func uniqueOutletNames(for bucket: BiasBucket) -> [String] {
        var seen = Set<String>()
        var names: [String] = []
        for art in story.articles where art.source.bias.bucket == bucket {
            if seen.insert(art.source.name).inserted {
                names.append(art.source.name)
            }
        }
        return names
    }

    private func visionBlock(
        label: String,
        outlets: [String],
        color: Color,
        text: String?,
        emptyNote: String,
        isPlacedHere: Bool
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(text == nil ? color.opacity(0.3) : color)
                .frame(width: 2.5)
                .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(label)
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(EditorialTheme.secondaryInk)

                    if isPlacedHere {
                        Text("LEAD STAND")
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(color.opacity(0.12))
                            .clipShape(Capsule())
                    }

                    if !outlets.isEmpty {
                        Text("· \(outlets.prefix(2).joined(separator: ", "))\(outlets.count > 2 ? " +\(outlets.count - 2)" : "")")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                            .lineLimit(1)
                    }
                }

                if let text, !text.isEmpty {
                    Text(text)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(EditorialTheme.ink.opacity(0.88))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(emptyNote)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var coverageSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("COVERAGE")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                if story.biasBreakdown.totalSources >= 2 {
                    Text("\(story.biasBreakdown.totalSources) outlets")
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                if story.biasBreakdown.totalSources >= 2 {
                    CoverageSpectrumBar(
                        leftShare: story.biasBreakdown.leftShare,
                        centerShare: story.biasBreakdown.centerShare,
                        rightShare: story.biasBreakdown.rightShare
                    )

                    if let label = story.biasBreakdown.blindspotLabel {
                        HStack(spacing: 6) {
                            Image(systemName: "eye.slash")
                                .font(.system(size: 11))
                                .foregroundStyle(EditorialTheme.secondaryInk)
                            Text("Coverage note: \(label)")
                                .font(EditorialTheme.caption())
                                .foregroundStyle(EditorialTheme.secondaryInk)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(story.leadSource.name)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(EditorialTheme.ink)
                            Spacer()
                            SubtleBiasTag(bias: story.leadSource.bias)
                            FactualityBadge(factuality: story.leadSource.factuality)
                        }
                        if let ownership = story.leadSource.ownership {
                            OwnershipMicroLabel(ownership: ownership)
                        }
                    }
                }
            }
            .padding(16)
            .background(EditorialTheme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
        }
    }

    private var allSourcesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ALL SOURCES (\(story.articles.count))")
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)
                .padding(.top, 4)

            VStack(spacing: 0) {
                ForEach(Array(story.articles.enumerated()), id: \.element.id) { idx, article in
                    Button {
                        open(article: article)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(article.source.bias.color)
                                        .frame(width: 6, height: 6)
                                    Text(article.source.name)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(EditorialTheme.ink)
                                    Text("·")
                                        .foregroundStyle(EditorialTheme.tertiaryInk)
                                    Text(article.source.bias.label)
                                        .font(EditorialTheme.caption())
                                        .foregroundStyle(EditorialTheme.secondaryInk)
                                    Spacer()
                                    Text(article.publishedDisplay)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(EditorialTheme.tertiaryInk)
                                        .lineLimit(1)
                                }

                                if let ownership = article.source.ownership {
                                    OwnershipMicroLabel(ownership: ownership)
                                }

                                Text(article.title)
                                    .font(.system(size: 14, weight: .regular))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)
                            }

                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                                .padding(.top, 4)
                        }
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if idx < story.articles.count - 1 {
                        Divider()
                            .overlay(EditorialTheme.hairline)
                    }
                }
            }
        }
    }

    private func storySoFarSection(timeline: [TimelineMilestone]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("STORY SO FAR")
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(timeline.enumerated()), id: \.element.id) { idx, item in
                    let isLatest = idx == timeline.count - 1
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 0) {
                            Circle()
                                .fill(isLatest ? EditorialTheme.ink : EditorialTheme.tertiaryInk)
                                .frame(width: isLatest ? 7 : 5.5, height: isLatest ? 7 : 5.5)
                                .padding(.top, 5)

                            if idx < timeline.count - 1 {
                                Rectangle()
                                    .fill(EditorialTheme.hairline)
                                    .frame(width: 1)
                                    .frame(maxHeight: .infinity)
                                    .padding(.top, 3)
                            }
                        }
                        .frame(width: 10)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(item.dateLabel.uppercased())
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .tracking(0.6)
                                    .foregroundStyle(isLatest ? EditorialTheme.ink : EditorialTheme.secondaryInk)

                                if let outlet = item.outlet {
                                    Text("· \(outlet)")
                                        .font(.system(size: 11))
                                        .foregroundStyle(EditorialTheme.tertiaryInk)
                                }
                            }

                            Text(item.text)
                                .font(.system(size: 14, weight: isLatest ? .medium : .regular))
                                .foregroundStyle(EditorialTheme.ink.opacity(isLatest ? 0.94 : 0.84))
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.bottom, idx < timeline.count - 1 ? 14 : 0)
                    }
                }
            }
            .padding(16)
            .background(EditorialTheme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
        }
    }

    private func open(article: ArticleItem) {
        store.recordArticleRead(article)
        activeArticle = article
    }
}

private struct ArticlePlacementTrack: View {
    let placedBias: BiasRating
    let leadOutletName: String

    private let steps: [BiasRating] = [.left, .leanLeft, .center, .leanRight, .right]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(leadOutletName) Stand")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Spacer()
                SubtleBiasTag(bias: placedBias)
            }

            HStack(spacing: 4) {
                ForEach(steps, id: \.rawValue) { step in
                    let isActive = step == placedBias
                    RoundedRectangle(cornerRadius: 2)
                        .fill(isActive ? step.color : EditorialTheme.hairline)
                        .frame(height: isActive ? 6 : 3)
                        .frame(maxWidth: .infinity)
                }
            }

            HStack {
                Text("Left")
                Spacer()
                Text("Center")
                Spacer()
                Text("Right")
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(EditorialTheme.tertiaryInk)
        }
    }
}
