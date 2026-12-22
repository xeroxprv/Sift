import SwiftUI

private struct IdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct StoryDetailView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var disciplineNamespace
    let story: StoryItem

    private enum ActiveSheet: Identifiable {
        case article(ArticleItem)
        case freeArticle(URL)
        case primaryURL(URL)
        case visionGuide
        case feedback

        var id: String {
            switch self {
            case .article(let item): return "article-\(item.id)"
            case .freeArticle(let url): return "free-\(url.absoluteString)"
            case .primaryURL(let url): return "primary-\(url.absoluteString)"
            case .visionGuide: return "visionGuide"
            case .feedback: return "feedback"
            }
        }
    }

    @State private var activeSheet: ActiveSheet?
    @State private var resumeParagraphs: [String] = []
    @State private var briefSourceName: String?
    @State private var briefIsFullText: Bool?
    @State private var isBriefExpanded = false
    @State private var discoveredPrimarySources: [PrimarySourceItem] = []
    @State private var hdImageURL: String?
    @State private var isLoadingBrief = false
    @State private var visionComparison: VisionComparison?
    @State private var isLoadingVision = false
    @State private var researchReport: ResearchConfrontationReport?
    @State private var isLoadingResearch = false
    @State private var researchError: String?
    @State private var customResearchQuery = ""
    @State private var isEditingResearchQuery = false
    @State private var selectedDisciplineFilter = "All"
    @State private var timelineRevealed = false
    @State private var showFramingDrawer = false
    @State private var showCountriesDrawer = false
    @State private var showTimelineDrawer = false
    @State private var showPrimaryDrawer = false
    @State private var showResearchDrawer = false
    @State private var overrideOriginalLang: Bool? = nil

    private var effectivePrimarySources: [PrimarySourceItem] {
        if let prebuilt = story.primarySources, !prebuilt.isEmpty {
            return prebuilt
        }
        return discoveredPrimarySources
    }

    private var effectiveFraming: FramingComparison? {
        story.framingComparison ?? StoryEnrichmentAnalyzer.framingComparison(for: story)
    }

    private var effectiveCountries: [CountryPerspectiveItem]? {
        story.countryPerspectives ?? StoryEnrichmentAnalyzer.countryPerspectives(for: story.articles, isFrench: story.region == "fr")
    }

    private var displayedParagraphs: [String] {
        let base: [String]
        if !resumeParagraphs.isEmpty {
            base = resumeParagraphs
        } else if let prebuilt = story.resume, !prebuilt.isEmpty {
            base = prebuilt
        } else {
            base = story.summary.isEmpty ? [] : [story.summary]
        }
        return store.displayResume(for: story, fallback: base, overrideOriginal: overrideOriginalLang)
    }

    private var effectiveBriefSourceName: String {
        briefSourceName ?? story.briefSourceName ?? story.leadSource.name
    }

    private var effectiveBriefIsFullText: Bool {
        if let loaded = briefIsFullText { return loaded }
        if let preset = story.briefIsFullText { return preset }
        if let lead = story.articles.first, lead.effectivelyPaywalled { return false }
        return displayedParagraphs.count >= 2 && displayedParagraphs.reduce(0, { $0 + $1.count }) >= 360
    }

    private var freeAlternative: (article: ArticleItem?, url: URL, sourceName: String)? {
        if let freeURLStr = story.freeArticleUrl, let freeURL = URL(string: freeURLStr) {
            if let matched = story.articles.first(where: { $0.url == freeURLStr }) {
                return (matched, freeURL, story.freeArticleSourceName ?? matched.source.name)
            }
            return (nil, freeURL, story.freeArticleSourceName ?? "Free Source")
        }
        let nonPaywalled = story.articles.filter { !$0.effectivelyPaywalled && $0.source.access != "paywall" }
        if let best = nonPaywalled.first(where: { $0.source.access == "free" }) ?? nonPaywalled.first,
           let url = URL(string: best.url) {
            return (best, url, best.source.name)
        }
        return nil
    }

    private var effectiveImageURL: URL? {
        let candidate = hdImageURL ?? story.imageUrl
        return candidate.flatMap { ImageURLUpgrader.upgrade($0) }.flatMap(URL.init)
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 22) {
                    headerSection

                    if let url = effectiveImageURL {
                        StoryHeroImage(url: url, height: 235)
                    }

                    let chapoLines: [String] = {
                        if let t = store.displayTldr(for: story, overrideOriginal: overrideOriginalLang)?
                            .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
                            .filter({ !$0.isEmpty }), !t.isEmpty {
                            return t
                        }
                        let sum = store.displaySummary(for: story, overrideOriginal: overrideOriginalLang)
                        if !sum.isEmpty, displayedParagraphs.count >= 2, displayedParagraphs.first != sum {
                            return [sum]
                        }
                        return []
                    }()

                    if !chapoLines.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(store.t("KEY TAKEAWAYS", "L’ESSENTIEL"))
                                    .font(.system(size: 10.5, weight: .bold))
                                    .tracking(1.3)
                                    .foregroundStyle(EditorialTheme.ink)
                                Spacer()
                                Text(store.t("SUMMARY", "RÉSUMÉ"))
                                    .font(.system(size: 10, weight: .medium))
                                    .tracking(1.0)
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                            }

                            Divider().overlay(EditorialTheme.hairline)

                            if chapoLines.count == 1, let single = chapoLines.first {
                                Text(single)
                                    .font(.system(size: 16, weight: .regular, design: .serif))
                                    .foregroundStyle(EditorialTheme.ink)
                                    .lineSpacing(4.5)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else {
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(Array(chapoLines.enumerated()), id: \.offset) { idx, line in
                                        if idx > 0 {
                                            Divider()
                                                .overlay(EditorialTheme.hairline)
                                                .padding(.vertical, 9)
                                        }
                                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                                            Text(String(format: "%02d", idx + 1))
                                                .font(.system(size: 14, weight: .semibold, design: .serif))
                                                .italic()
                                                .monospacedDigit()
                                                .foregroundStyle(EditorialTheme.tertiaryInk)
                                                .frame(width: 22, alignment: .leading)
                                            Text(line)
                                                .font(.system(size: 16, weight: .regular, design: .serif))
                                                .foregroundStyle(EditorialTheme.ink)
                                                .lineSpacing(4.5)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                        )
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(EditorialTheme.ink)
                                .frame(width: 2.5)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    }

                    storyResumeSection
                        .id("sec-brief")

                    sectionDivider
                    visionComparisonSection
                        .id("sec-perspectives")

                    if story.articles.count > 1 {
                        sectionDivider
                        allSourcesSection
                            .id("sec-sources")
                    }

                    sectionDivider
                    VStack(alignment: .leading, spacing: 10) {
                        Text(store.t("FURTHER CONTEXT", "ANALYSE & CONTEXTE"))
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.2)
                            .foregroundStyle(EditorialTheme.secondaryInk)

                        if let framing = effectiveFraming, !framing.items.isEmpty {
                            DisclosureGroup(
                                store.t("How Words Shift", "Glissement de vocabulaire"),
                                isExpanded: $showFramingDrawer
                            ) {
                                framingComparisonSection(framing: framing)
                                    .padding(.top, 8)
                            }
                            .tint(EditorialTheme.ink)
                            Divider().overlay(EditorialTheme.hairline)
                        }

                        if let countries = effectiveCountries, countries.count >= 2 {
                            DisclosureGroup(
                                store.t("International Lens (\(countries.count))", "Regard international (\(countries.count))"),
                                isExpanded: $showCountriesDrawer
                            ) {
                                internationalLensSection(countries: countries)
                                    .padding(.top, 8)
                            }
                            .tint(EditorialTheme.ink)
                            Divider().overlay(EditorialTheme.hairline)
                        }

                        if let timeline = story.timeline, timeline.count >= 2 {
                            DisclosureGroup(
                                store.t("Timeline", "Chronologie"),
                                isExpanded: $showTimelineDrawer
                            ) {
                                storySoFarSection(timeline: timeline)
                                    .padding(.top, 8)
                            }
                            .tint(EditorialTheme.ink)
                            Divider().overlay(EditorialTheme.hairline)
                        }

                        if !effectivePrimarySources.isEmpty {
                            DisclosureGroup(
                                store.t("Primary Sources (\(effectivePrimarySources.count))", "Sources primaires (\(effectivePrimarySources.count))"),
                                isExpanded: $showPrimaryDrawer
                            ) {
                                primarySourcesSection(items: effectivePrimarySources)
                                    .padding(.top, 8)
                            }
                            .tint(EditorialTheme.ink)
                            Divider().overlay(EditorialTheme.hairline)
                        }

                        DisclosureGroup(
                            store.t("Academic Literature", "Travaux de recherche"),
                            isExpanded: $showResearchDrawer
                        ) {
                            researchConfrontationSection
                                .padding(.top, 8)
                        }
                        .tint(EditorialTheme.ink)
                    }

                    sectionDivider
                    Button {
                        activeSheet = .feedback
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "bubble.left.and.exclamationmark.bubble.right")
                                .font(.system(size: 13))
                            Text(store.t("Report an issue or send feedback on this story", "Signaler une erreur ou donner un avis sur cet article"))
                                .font(EditorialTheme.caption())
                        }
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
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
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .article(let article):
                if let url = URL(string: article.url) {
                    SafariView(url: url, entersReaderIfAvailable: store.openInReaderMode)
                        .ignoresSafeArea()
                }
            case .freeArticle(let url):
                SafariView(url: url, entersReaderIfAvailable: true)
                    .ignoresSafeArea()
            case .primaryURL(let url):
                SafariView(url: url, entersReaderIfAvailable: false)
                    .ignoresSafeArea()
            case .visionGuide:
                VisionGuideSheet(story: story)
            case .feedback:
                FeedbackSheet(context: FeedbackContext(id: story.id, type: "story", title: story.title))
                    .environmentObject(store)
            }
        }
        .onAppear {
            store.markAsRead(story)
        }
        .task(id: story.id) {
            store.markAsRead(story)
            customResearchQuery = AcademicConfrontationService.buildAcademicQuery(for: story)
            if let cachedResearch = await AcademicConfrontationService.shared.cachedReport(for: story.id) {
                researchReport = cachedResearch
            }

            let initial = story.resume ?? []
            if !initial.isEmpty {
                resumeParagraphs = initial
            }
            briefSourceName = story.briefSourceName
            briefIsFullText = story.briefIsFullText
            if let prePrimary = story.primarySources {
                discoveredPrimarySources = prePrimary
            }
            visionComparison = story.visionComparison ?? VisionAnalysisService.fallbackVision(for: story, briefParagraphs: initial)

            isLoadingBrief = true
            let briefResult = await StoryBriefService.shared.brief(for: story)
            if !briefResult.paragraphs.isEmpty {
                resumeParagraphs = briefResult.paragraphs
            }
            if let resolvedSource = briefResult.briefSourceName {
                briefSourceName = resolvedSource
            }
            if let resolvedFull = briefResult.briefIsFullText {
                briefIsFullText = resolvedFull
            }
            if let upgraded = briefResult.hdImageURL {
                hdImageURL = upgraded
            }
            if !briefResult.primarySources.isEmpty {
                discoveredPrimarySources = briefResult.primarySources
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

    private var sectionDivider: some View {
        Rectangle()
            .fill(EditorialTheme.ink)
            .frame(height: 1.5)
            .padding(.top, 6)
            .padding(.bottom, 2)
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                if story.isLiveSearch == true {
                    Text("LIVE DOSSIER")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(EditorialTheme.ink)
                }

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

            Text(store.displayTitle(for: story, overrideOriginal: overrideOriginalLang))
                .font(.system(size: 28, weight: .bold, design: .serif))
                .foregroundStyle(EditorialTheme.ink)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            if store.hasFrenchTranslation(story) {
                let isTranslated = store.shouldTranslate(story, overrideOriginal: overrideOriginalLang)
                HStack(spacing: 6) {
                    Text(
                        isTranslated
                            ? store.t("Translated from English", "Traduit de l’anglais")
                            : store.t("Original English edition", "Version originale (EN)")
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(EditorialTheme.secondaryInk)

                    Text("·")
                        .font(.system(size: 12))
                        .foregroundStyle(EditorialTheme.tertiaryInk)

                    Button {
                        overrideOriginalLang = isTranslated
                    } label: {
                        Text(
                            isTranslated
                                ? store.t("View original (EN)", "Voir l’original (VO)")
                                : store.t("Translate to French", "Traduire en français")
                        )
                        .font(.system(size: 12, weight: .semibold))
                        .underline()
                        .foregroundStyle(EditorialTheme.ink)
                    }
                    .buttonStyle(.plain)
                }
            }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var storyResumeSection: some View {
        let freeAccent = Color(red: 0.24, green: 0.52, blue: 0.38)
        let statusTint = effectiveBriefIsFullText ? freeAccent : EditorialTheme.biasRight
        let leadArticle = story.articles.first
        let leadIsPaywalled = (leadArticle?.effectivelyPaywalled ?? (story.leadSource.access == "paywall")) || !effectiveBriefIsFullText

        return VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Text(store.t("STORY BRIEF", "L’ESSENTIEL"))
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.2)
                        .foregroundStyle(EditorialTheme.secondaryInk)

                    Spacer(minLength: 8)

                    if isLoadingBrief {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(EditorialTheme.tertiaryInk)
                    }
                }

                if effectiveBriefIsFullText {
                    Text(effectiveBriefSourceName)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(statusTint)

                        Text("\(effectiveBriefSourceName) · \(store.t("Paywall", "Abonnés"))")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }

            if !displayedParagraphs.isEmpty {
                let previewLimit = 4
                let remainingCount = max(0, displayedParagraphs.count - previewLimit)
                let hasMore = remainingCount > 0
                let visibleParagraphs = (hasMore && !isBriefExpanded)
                    ? Array(displayedParagraphs.prefix(previewLimit))
                    : displayedParagraphs

                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(Array(visibleParagraphs.enumerated()), id: \.offset) { _, paragraph in
                            Text(paragraph)
                                .font(.system(size: 18, weight: .regular, design: .serif))
                                .foregroundStyle(EditorialTheme.ink.opacity(0.94))
                                .lineSpacing(6.5)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .transition(.opacity)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if hasMore && !isBriefExpanded {
                            LinearGradient(
                                colors: [EditorialTheme.canvas.opacity(0), EditorialTheme.canvas.opacity(0.92)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 28)
                            .allowsHitTesting(false)
                        }
                    }

                    if hasMore {
                        Button {
                            if reduceMotion {
                                isBriefExpanded.toggle()
                            } else {
                                withAnimation(EditorialMotion.spring) {
                                    isBriefExpanded.toggle()
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(freeAccent)
                                    .frame(width: 6, height: 6)

                                Text(isBriefExpanded ? "Show less" : "Read full article")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(EditorialTheme.ink)

                                if !isBriefExpanded {
                                    Text("+\(remainingCount) \(remainingCount == 1 ? "paragraph" : "paragraphs")")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(EditorialTheme.tertiaryInk)
                                        .monospacedDigit()
                                }

                                Spacer(minLength: 6)

                                Image(systemName: "chevron.down")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .rotationEffect(.degrees(isBriefExpanded ? 180 : 0))
                            }
                            .padding(.vertical, 10)
                            .overlay(alignment: .top) {
                                Divider().overlay(EditorialTheme.hairline)
                            }
                            .overlay(alignment: .bottom) {
                                Divider().overlay(EditorialTheme.hairline)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(EditorialPressButtonStyle())
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                if leadIsPaywalled, let freeAlt = freeAlternative {
                    Button {
                        if let matched = freeAlt.article {
                            store.recordArticleRead(matched)
                        }
                        activeSheet = .freeArticle(freeAlt.url)
                    } label: {
                        HStack(spacing: 8) {
                            Text("Read Free Full Article at \(freeAlt.sourceName)")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.canvas)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 6)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.canvas.opacity(0.85))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12.5)
                        .background(EditorialTheme.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                    }
                    .buttonStyle(EditorialPressButtonStyle())

                    if let leadArticle, leadArticle.url != freeAlt.url.absoluteString {
                        Button {
                            open(article: leadArticle)
                        } label: {
                            HStack(spacing: 6) {
                                Text("Original at \(leadArticle.source.name) (Subscriber)")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer(minLength: 6)
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10.5)
                            .background(Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 2, style: .continuous)
                                    .stroke(EditorialTheme.hairline, lineWidth: 1)
                            )
                        }
                        .buttonStyle(EditorialPressButtonStyle())
                    }
                } else if let leadArticle {
                    Button {
                        open(article: leadArticle)
                    } label: {
                        HStack {
                            Text(
                                leadArticle.effectivelyPaywalled
                                    ? "Read original at \(leadArticle.source.name) (Paywall)"
                                    : "Read full original at \(leadArticle.source.name)"
                            )
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            Spacer(minLength: 6)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11.5)
                        .background(Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .stroke(EditorialTheme.hairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
            }
            .padding(.top, 2)
        }
    }

    private var visionComparisonSection: some View {
        let baseVision = visionComparison ?? VisionAnalysisService.fallbackVision(for: story, briefParagraphs: displayedParagraphs)
        let vision = store.displayVision(for: story, base: baseVision, overrideOriginal: overrideOriginalLang)
        let bd = story.effectiveBiasBreakdown
        let leftOutlets = uniqueOutletNames(for: .left)
        let centerOutlets = uniqueOutletNames(for: .center)
        let rightOutlets = uniqueOutletNames(for: .right)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(store.t("ACROSS NEWSROOMS", "D’UNE RÉDACTION À L’AUTRE"))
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
                    activeSheet = .visionGuide
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11.5))
                        Text("Guide")
                            .font(EditorialTheme.caption())
                    }
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                    )
                }
                .buttonStyle(EditorialPressButtonStyle())
            }

            VStack(alignment: .leading, spacing: 14) {
                if bd.totalSources >= 2 {
                    CoverageSpectrumBar(
                        leftShare: bd.leftShare,
                        centerShare: bd.centerShare,
                        rightShare: bd.rightShare
                    )
                    Divider()
                        .overlay(EditorialTheme.hairline)
                }

                if let pid = story.crossRegionPairId,
                   let twinStory = store.stories.first(where: { $0.crossRegionPairId == pid && $0.id != story.id }) {
                    let twinCount = max(1, twinStory.articles.count)
                    NavigationLink(value: twinStory) {
                        HStack(spacing: 6) {
                            Text(
                                twinStory.region == "fr"
                                    ? store.t("See French coverage (\(twinCount) outlets)", "Voir la couverture française (\(twinCount) sources)")
                                    : store.t("See international coverage (\(twinCount) outlets)", "Voir la couverture internationale (\(twinCount) sources)")
                            )
                            .font(.system(size: 12.5, weight: .semibold))
                            .underline()
                            .foregroundStyle(EditorialTheme.ink)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(EditorialTheme.ink)
                        }
                    }
                    .buttonStyle(.plain)
                }

                ArticlePlacementTrack(
                    placedBias: vision.placedBias,
                    leadOutletName: story.leadSource.name
                )

                Text(vision.keyDifference)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(EditorialTheme.ink.opacity(0.92))
                    .lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !leftOutlets.isEmpty, let lv = vision.leftVision, !lv.isEmpty {
                    Divider().overlay(EditorialTheme.hairline)
                    visionBlock(
                        label: store.t("LEFT", "GAUCHE"),
                        outlets: leftOutlets,
                        color: EditorialTheme.biasLeft,
                        text: lv,
                        emptyNote: "",
                        isPlacedHere: false
                    )
                }

                if !centerOutlets.isEmpty, let cv = vision.centerVision, !cv.isEmpty {
                    Divider().overlay(EditorialTheme.hairline.opacity(0.7))
                    visionBlock(
                        label: store.t("CENTER", "CENTRE"),
                        outlets: centerOutlets,
                        color: EditorialTheme.biasCenter,
                        text: cv,
                        emptyNote: "",
                        isPlacedHere: false
                    )
                }

                if !rightOutlets.isEmpty, let rv = vision.rightVision, !rv.isEmpty {
                    Divider().overlay(EditorialTheme.hairline.opacity(0.7))
                    visionBlock(
                        label: store.t("RIGHT", "DROITE"),
                        outlets: rightOutlets,
                        color: EditorialTheme.biasRight,
                        text: rv,
                        emptyNote: "",
                        isPlacedHere: false
                    )
                }
            }
            .padding(.vertical, 8)
            .overlay(alignment: .top) {
                Divider().overlay(EditorialTheme.hairline)
            }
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
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(store.t("COVERAGE", "COUVERTURE"))
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                if story.biasBreakdown.totalSources >= 2 {
                    Text("\(story.biasBreakdown.totalSources) \(store.t("outlets", "médias"))")
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                        .monospacedDigit()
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
                            Text("\(store.t("Coverage note:", "Note de couverture :")) \(label)")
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
            .padding(.vertical, 8)
            .overlay(alignment: .top) {
                Divider().overlay(EditorialTheme.hairline)
            }
        }
    }

    private var allSourcesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.t("ALL SOURCES (\(story.articles.count))", "TOUTES LES SOURCES (\(story.articles.count))"))
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)
                .padding(.top, 2)

            VStack(spacing: 0) {
                ForEach(Array(story.articles.enumerated()), id: \.element.id) { idx, article in
                    let isPaywalled = article.effectivelyPaywalled || article.source.access == "paywall"
                    Button {
                        open(article: article)
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(article.source.bias.color)
                                        .frame(width: 6, height: 6)
                                    if let flag = article.source.countryFlag {
                                        Text(flag)
                                            .font(.system(size: 11))
                                    }
                                    Text(article.source.name)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(EditorialTheme.ink)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .layoutPriority(1)
                                    accessMicroPill(isPaywalled: isPaywalled)
                                    Spacer(minLength: 4)
                                    Text(article.publishedDisplay)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(EditorialTheme.tertiaryInk)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                }

                                HStack(spacing: 5) {
                                    Text(article.source.bias.label)
                                        .font(EditorialTheme.caption())
                                        .foregroundStyle(EditorialTheme.secondaryInk)
                                        .lineLimit(1)
                                    if let ownership = article.source.ownership, !ownership.isEmpty {
                                        Text("·")
                                            .font(.system(size: 11))
                                            .foregroundStyle(EditorialTheme.tertiaryInk)
                                        Text(ownership)
                                            .font(.system(size: 11, weight: .regular))
                                            .foregroundStyle(EditorialTheme.tertiaryInk)
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                    }
                                }

                                Text(article.title)
                                    .font(.system(size: 14, weight: .regular))
                                    .foregroundStyle(EditorialTheme.ink.opacity(0.84))
                                    .lineSpacing(2)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                                .padding(.top, 4)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(EditorialPressButtonStyle())

                    if idx < story.articles.count - 1 {
                        Divider()
                            .overlay(EditorialTheme.hairline)
                            .padding(.horizontal, 14)
                    }
                }
            }
            .background(EditorialTheme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
        }
    }

    private func accessMicroPill(isPaywalled: Bool) -> some View {
        let tint = isPaywalled
            ? EditorialTheme.biasRight
            : Color(red: 0.24, green: 0.52, blue: 0.38)
        return Text(isPaywalled ? "PAYWALL" : "FREE")
            .font(.system(size: 9, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(tint)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 2)
            .background(tint.opacity(0.11))
            .clipShape(Capsule())
            .fixedSize()
    }

    private func storySoFarSection(timeline: [TimelineMilestone]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.t("STORY SO FAR", "CHRONOLOGIE"))
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(timeline.enumerated()), id: \.element.id) { idx, item in
                    let isLatest = idx == timeline.count - 1
                    let shown = timelineRevealed || reduceMotion
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 0) {
                            Circle()
                                .fill(isLatest ? EditorialTheme.ink : EditorialTheme.tertiaryInk)
                                .frame(width: isLatest ? 7 : 5.5, height: isLatest ? 7 : 5.5)
                                .scaleEffect(shown ? 1.0 : 0.4)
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
                    .opacity(shown ? 1.0 : 0.0)
                    .offset(y: shown ? 0 : 6)
                    .animation(
                        reduceMotion ? .none : EditorialMotion.spring.delay(Double(min(idx, 5)) * 0.055),
                        value: timelineRevealed
                    )
                }
            }
            .padding(.vertical, 8)
            .overlay(alignment: .top) {
                Divider().overlay(EditorialTheme.hairline)
            }
            .onAppear {
                guard !timelineRevealed else { return }
                if reduceMotion {
                    timelineRevealed = true
                } else {
                    withAnimation(EditorialMotion.spring) {
                        timelineRevealed = true
                    }
                }
            }
        }
    }

    private func primarySourcesSection(items: [PrimarySourceItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.t("PRIMARY SOURCES & DOCUMENTS", "SOURCES PRIMAIRES & DOCUMENTS"))
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    Button {
                        if let url = URL(string: item.url) {
                            activeSheet = .primaryURL(url)
                        }
                    } label: {
                        HStack(alignment: .center, spacing: 11) {
                            Image(systemName: item.isDirectLink ? "doc.text" : "building.columns")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(EditorialTheme.secondaryInk)
                                .frame(width: 26, height: 26)
                                .background(EditorialTheme.canvas)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                                )

                            VStack(alignment: .leading, spacing: 2.5) {
                                Text(item.title)
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(EditorialTheme.ink)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)

                                HStack(spacing: 5) {
                                    Text(item.kind.uppercased())
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .tracking(0.6)
                                        .foregroundStyle(EditorialTheme.secondaryInk)
                                    Text("· \(item.domain)")
                                        .font(.system(size: 11))
                                        .foregroundStyle(EditorialTheme.tertiaryInk)
                                        .lineLimit(1)
                                }
                            }

                            Spacer(minLength: 6)

                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(EditorialPressButtonStyle())

                    if idx < items.count - 1 {
                        Divider()
                            .overlay(EditorialTheme.hairline)
                    }
                }
            }
            .overlay(alignment: .top) {
                Divider().overlay(EditorialTheme.hairline)
            }
            .overlay(alignment: .bottom) {
                Divider().overlay(EditorialTheme.hairline)
            }
        }
        .padding(.top, 2)
    }

    private func framingComparisonSection(framing: FramingComparison) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.t("HOW WORDS SHIFT", "GLISSEMENT DE VOCABULAIRE"))
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)

            VStack(alignment: .leading, spacing: 14) {
                Text(framing.overview)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(EditorialTheme.ink.opacity(0.92))
                    .lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Divider()
                    .overlay(EditorialTheme.hairline)

                ForEach(Array(framing.items.enumerated()), id: \.element.id) { idx, item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(item.bias.color)
                                .frame(width: 6, height: 6)
                            if let c = item.country {
                                Text(CountryFlagMapper.flag(for: c))
                                    .font(.system(size: 11))
                            }
                            Text(item.sourceName)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.ink)
                                .lineLimit(1)
                            Spacer()
                            Text(item.framingCue.uppercased())
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.6)
                                .foregroundStyle(EditorialTheme.secondaryInk)
                        }

                        Text("“\(item.quote)”")
                            .font(.system(size: 13.5, weight: .regular, design: .serif))
                            .foregroundStyle(EditorialTheme.ink.opacity(0.88))
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)

                        if !item.highlightedTerms.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    Text(store.t("Framing words:", "Mots de cadrage :"))
                                        .font(.system(size: 11))
                                        .foregroundStyle(EditorialTheme.tertiaryInk)
                                    ForEach(item.highlightedTerms, id: \.self) { term in
                                        Text(term)
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundStyle(item.bias.color)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(item.bias.color.opacity(0.11))
                                            .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                                    }
                                }
                            }
                        }
                    }

                    if idx < framing.items.count - 1 {
                        Divider()
                            .overlay(EditorialTheme.hairline)
                    }
                }
            }
            .padding(.vertical, 8)
            .overlay(alignment: .top) {
                Divider().overlay(EditorialTheme.hairline)
            }
        }
    }

    private func internationalLensSection(countries: [CountryPerspectiveItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(store.t("INTERNATIONAL LENS", "REGARD INTERNATIONAL"))
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Spacer()
                Text("\(countries.count) \(store.t("countries", "pays"))")
                    .font(EditorialTheme.caption())
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .monospacedDigit()
            }

            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(countries.enumerated()), id: \.element.id) { idx, item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(item.flag)
                                .font(.system(size: 13))
                            Text("\(item.country) Press")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(EditorialTheme.ink)
                            Text("· \(item.outlets.prefix(2).joined(separator: ", "))\(item.outlets.count > 2 ? " +\(item.outlets.count - 2)" : "")")
                                .font(.system(size: 11.5))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                                .lineLimit(1)
                        }

                        Text(item.angleSummary)
                            .font(.system(size: 13.5, weight: .regular))
                            .foregroundStyle(EditorialTheme.ink.opacity(0.86))
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if idx < countries.count - 1 {
                        Divider()
                            .overlay(EditorialTheme.hairline)
                    }
                }
            }
            .padding(.vertical, 8)
            .overlay(alignment: .top) {
                Divider().overlay(EditorialTheme.hairline)
            }
        }
    }

    private var researchConfrontationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ACADEMIC & EXPERT CONFRONTATION")
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.2)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Spacer()

                if isLoadingResearch {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(EditorialTheme.tertiaryInk)
                }
            }

            if let report = researchReport {
                researchReportView(report: report)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Confront Media Stance with Research & Books")
                        .font(.system(size: 16.5, weight: .semibold, design: .serif))
                        .foregroundStyle(EditorialTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Searches peer-reviewed studies, meta-analyses, working papers & books from economists, sociologists, and scientists—then compares their findings against this media coverage.")
                        .font(.system(size: 13.5, weight: .regular))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .lineSpacing(3.5)
                        .fixedSize(horizontal: false, vertical: true)

                    queryEditorBar

                    if let researchError {
                        Text(researchError)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.biasRight)
                    }

                    Button {
                        runResearchConfrontation()
                    } label: {
                        HStack {
                            Text(isLoadingResearch ? "Searching OpenAlex & Open Library…" : "Build Research Confrontation")
                                .font(.system(size: 13.5, weight: .semibold))
                            Spacer()
                            Image(systemName: "arrow.right")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(EditorialTheme.canvas)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(EditorialTheme.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                    .disabled(isLoadingResearch)
                }
                .padding(16)
                .background(EditorialTheme.elevatedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                )
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? .none : EditorialMotion.spring, value: researchReport != nil)
    }

    private var queryEditorBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isEditingResearchQuery {
                HStack(spacing: 8) {
                    TextField("Academic topic keywords", text: $customResearchQuery)
                        .font(.system(size: 13))
                        .foregroundStyle(EditorialTheme.ink)
                        .textFieldStyle(.plain)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7.5)
                        .background(EditorialTheme.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(EditorialTheme.hairline, lineWidth: 0.5))
                        .submitLabel(.search)
                        .onSubmit {
                            isEditingResearchQuery = false
                            runResearchConfrontation()
                        }

                    Button {
                        isEditingResearchQuery = false
                        runResearchConfrontation()
                    } label: {
                        Text(isLoadingResearch ? "…" : "Run")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(EditorialTheme.canvas)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7.5)
                            .background(EditorialTheme.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                    .disabled(isLoadingResearch)
                }
            } else {
                HStack(spacing: 6) {
                    Text("Query: “\(customResearchQuery)”")
                        .font(.system(size: 11.5))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                        .lineLimit(1)

                    Spacer()

                    Button {
                        isEditingResearchQuery = true
                    } label: {
                        Text("Refine query")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func verdictColor(_ verdict: ResearchAlignmentVerdict) -> Color {
        switch verdict {
        case .supported: return Color(red: 0.24, green: 0.52, blue: 0.38)
        case .nuanced, .contested: return EditorialTheme.biasLeft
        case .overstated: return EditorialTheme.biasRight
        }
    }

    private func researchDisciplineOptions(for works: [AcademicWorkItem]) -> [String] {
        var opts = ["All"]
        if works.contains(where: { $0.tier == .metaAnalysis }) {
            opts.append("Meta-Analyses")
        }
        var seen = Set<String>()
        for w in works where seen.insert(w.discipline).inserted {
            opts.append(w.discipline)
        }
        if works.contains(where: { $0.tier == .scholarlyBook }) {
            opts.append("Books")
        }
        return opts
    }

    private func filteredWorks(from works: [AcademicWorkItem]) -> [AcademicWorkItem] {
        switch selectedDisciplineFilter {
        case "All": return works
        case "Meta-Analyses": return works.filter { $0.tier == .metaAnalysis }
        case "Books": return works.filter { $0.tier == .scholarlyBook }
        default: return works.filter { $0.discipline == selectedDisciplineFilter }
        }
    }

    private func researchReportView(report: ResearchConfrontationReport) -> some View {
        let vColor = verdictColor(report.verdict)
        let verdictLabel = story.region == "fr" ? report.verdict.labelFR : report.verdict.label
        let options = researchDisciplineOptions(for: report.works)
        let displayedWorks = filteredWorks(from: report.works)

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(vColor)
                            .frame(width: 6.5, height: 6.5)
                        Text(verdictLabel)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(vColor)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(vColor.opacity(0.12))
                    .clipShape(Capsule())

                    Spacer()

                    Text("\(report.works.count) works")
                        .font(.system(size: 11.5))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("SUBJECT ANALYZED · \(report.subjectLabel.uppercased())")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(report.coreQuestion)
                        .font(.system(size: 15, weight: .medium, design: .serif))
                        .foregroundStyle(EditorialTheme.ink)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 2)

                queryEditorBar

                Divider().overlay(EditorialTheme.hairline)

                VStack(alignment: .leading, spacing: 4) {
                    Text("MEDIA STANCE & FRAMING")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(EditorialTheme.secondaryInk)
                    Text(report.mediaStanceSummary)
                        .font(.system(size: 13.5))
                        .foregroundStyle(EditorialTheme.ink.opacity(0.9))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider().overlay(EditorialTheme.hairline)

                VStack(alignment: .leading, spacing: 4) {
                    Text("WHAT STUDIES, REPORTS & SCHOLARS SHOW")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(EditorialTheme.secondaryInk)
                    Text(report.researchConsensusSummary)
                        .font(.system(size: 13.5))
                        .foregroundStyle(EditorialTheme.ink.opacity(0.92))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !report.nuancesAndOmissions.isEmpty {
                    Divider().overlay(EditorialTheme.hairline)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("KEY NUANCES & OMISSIONS")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(EditorialTheme.secondaryInk)

                        ForEach(report.nuancesAndOmissions, id: \.self) { bullet in
                            HStack(alignment: .top, spacing: 8) {
                                Text("•")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                Text(bullet)
                                    .font(.system(size: 13))
                                    .foregroundStyle(EditorialTheme.ink.opacity(0.86))
                                    .lineSpacing(2.5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 8)
            .overlay(alignment: .top) {
                Divider().overlay(EditorialTheme.hairline)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(options, id: \.self) { opt in
                        let active = selectedDisciplineFilter == opt
                        Button {
                            if reduceMotion {
                                selectedDisciplineFilter = opt
                            } else {
                                withAnimation(EditorialMotion.spring) {
                                    selectedDisciplineFilter = opt
                                }
                            }
                        } label: {
                            Text(opt)
                                .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5.5)
                                .background {
                                    if active {
                                        Capsule()
                                            .fill(EditorialTheme.ink)
                                            .matchedGeometryEffect(id: "activeDiscipline", in: disciplineNamespace)
                                    } else {
                                        Capsule()
                                            .fill(EditorialTheme.elevatedSurface)
                                            .overlay(Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.5))
                                    }
                                }
                        }
                        .buttonStyle(EditorialPressButtonStyle())
                    }
                }
            }

            VStack(spacing: 12) {
                ForEach(displayedWorks) { work in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text(work.tier.badge)
                                .font(.system(size: 9.5, weight: .semibold))
                                .tracking(0.6)
                                .foregroundStyle(EditorialTheme.ink)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2.5)
                                .background(EditorialTheme.canvas)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.5))

                            Text(work.discipline.uppercased())
                                .font(.system(size: 9.5, weight: .semibold))
                                .tracking(0.6)
                                .foregroundStyle(EditorialTheme.secondaryInk)
                                .lineLimit(1)

                            Spacer()

                            if work.citationCount > 0 {
                                Text("Cited by \(work.citationCount)")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(EditorialTheme.tertiaryInk)
                                    .monospacedDigit()
                            }
                        }

                        Text(work.title)
                            .font(.system(size: 14.5, weight: .semibold, design: .serif))
                            .foregroundStyle(EditorialTheme.ink)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("\(work.authors)\(work.institution.map { " · \($0)" } ?? "")\(work.year.map { " · \($0)" } ?? "")")
                            .font(.system(size: 11.5))
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(work.keyFinding)
                            .font(.system(size: 13))
                            .foregroundStyle(EditorialTheme.ink.opacity(0.86))
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Button {
                                    if let url = URL(string: work.url) {
                                        activeSheet = .primaryURL(url)
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(work.tier == .scholarlyBook ? "Book Page" : "Original Study")
                                            .font(.system(size: 12, weight: .medium))
                                        Image(systemName: "arrow.up.right")
                                            .font(.system(size: 10, weight: .medium))
                                    }
                                    .foregroundStyle(EditorialTheme.ink)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(EditorialTheme.canvas)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(EditorialTheme.hairline, lineWidth: 0.5))
                                }
                                .buttonStyle(EditorialPressButtonStyle())

                                if let pdf = work.pdfURL, let pdfURL = URL(string: pdf) {
                                    Button {
                                        activeSheet = .primaryURL(pdfURL)
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text("Open PDF")
                                                .font(.system(size: 12, weight: .medium))
                                            Image(systemName: "doc.text")
                                                .font(.system(size: 10, weight: .medium))
                                        }
                                        .foregroundStyle(EditorialTheme.biasLeft)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(EditorialTheme.biasLeft.opacity(0.1))
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    }
                                    .buttonStyle(EditorialPressButtonStyle())
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                    )
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .animation(reduceMotion ? .none : EditorialMotion.spring, value: selectedDisciplineFilter)
        }
    }

    private func runResearchConfrontation() {
        guard !isLoadingResearch else { return }
        isLoadingResearch = true
        researchError = nil
        selectedDisciplineFilter = "All"

        let q = customResearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do {
                let report = try await AcademicConfrontationService.shared.confront(
                    story: story,
                    customQuery: q.isEmpty ? nil : q
                )
                if reduceMotion {
                    researchReport = report
                } else {
                    withAnimation(EditorialMotion.spring) {
                        researchReport = report
                    }
                }
                customResearchQuery = report.researchQuery
                isLoadingResearch = false
            } catch {
                researchError = error.localizedDescription
                isLoadingResearch = false
            }
        }
    }

    private func open(article: ArticleItem) {
        store.recordArticleRead(article)
        activeSheet = .article(article)
    }
}

private struct ArticlePlacementTrack: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("sift.appLanguage") private var appLang: String = "en"
    let placedBias: BiasRating
    let leadOutletName: String

    @State private var hasAppeared = false
    private let steps: [BiasRating] = [.left, .leanLeft, .center, .leanRight, .right]

    var body: some View {
        let revealed = hasAppeared || reduceMotion
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(appLang == "fr" ? "Position · \(leadOutletName)" : "\(leadOutletName) Stand")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Spacer()
                SubtleBiasTag(bias: placedBias)
            }

            HStack(spacing: 4) {
                ForEach(Array(steps.enumerated()), id: \.element.rawValue) { idx, step in
                    let isActive = step == placedBias
                    RoundedRectangle(cornerRadius: 2)
                        .fill(isActive ? step.color : EditorialTheme.hairline)
                        .frame(height: (isActive && revealed) ? 6 : 3)
                        .frame(maxWidth: .infinity)
                        .scaleEffect(x: revealed ? 1.0 : 0.0, y: 1.0, anchor: .leading)
                        .animation(
                            reduceMotion ? .none : EditorialMotion.spring.delay(Double(idx) * 0.035),
                            value: hasAppeared
                        )
                }
            }
            .frame(height: 6)
            .onAppear {
                guard !hasAppeared else { return }
                if reduceMotion {
                    hasAppeared = true
                } else {
                    withAnimation(EditorialMotion.spring) {
                        hasAppeared = true
                    }
                }
            }

            HStack {
                Text(appLang == "fr" ? "Gauche" : "Left")
                Spacer()
                Text(appLang == "fr" ? "Centre" : "Center")
                Spacer()
                Text(appLang == "fr" ? "Droite" : "Right")
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(EditorialTheme.tertiaryInk)
        }
    }
}
