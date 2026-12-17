import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var store: NewsStore
    @State private var query = ""
    @State private var selectedAngle: AngleFilter = .all
    @State private var navigationPath = NavigationPath()
    @State private var isGeneratingLiveBrief = false
    @State private var liveSearchError: String?
    @State private var archiveScope: ArchiveScope = .all
    @State private var archiveDays: Int = 14
    @State private var archiveVisibleCount: Int = 25

    enum ArchiveScope: String, CaseIterable, Identifiable {
        case all = "All"
        case france = "France"
        case world = "World"
        var id: String { rawValue }
    }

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

    private func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }

    private var matchingLiveStories: [StoryItem] {
        guard !trimmedQuery.isEmpty else { return store.liveSearchStories }
        let q = normalized(trimmedQuery)
        return store.liveSearchStories.filter {
            normalized($0.title).contains(q) || normalized($0.summary).contains(q)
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
        let q = normalized(trimmedQuery)

        return angleFiltered.filter { story in
            let hay = ([
                story.title,
                story.summary,
                story.leadSource.name
            ] + (story.tldr ?? []) + (story.resume ?? []) + story.articles.map(\.source.name))
                .joined(separator: " ")
            return normalized(hay).contains(q)
        }
    }

    private var filteredArchive: [ArchiveStoryItem] {
        let activeIDs = Set(results.map(\.id))
        let activeTitles = Set(results.map { normalized($0.title) })
        let cutoff = Date().addingTimeInterval(-Double(archiveDays) * 86400)
        let q = normalized(trimmedQuery)

        return store.archiveStories.filter { item in
            if !store.includeFrenchNews && item.region == "fr" { return false }
            if archiveScope == .france && item.region != "fr" { return false }
            if archiveScope == .world && item.region == "fr" { return false }
            if item.parsedDate < cutoff { return false }
            if selectedAngle != .all {
                let target = selectedAngle.rawValue.lowercased()
                let shareOK: Bool = {
                    switch selectedAngle {
                    case .left: return (item.leftShare ?? 0) > 0
                    case .center: return (item.centerShare ?? 0) > 0
                    case .right: return (item.rightShare ?? 0) > 0
                    case .all: return true
                    }
                }()
                let biasOK = (BiasRating(rawValue: item.bias ?? "center")?.bucket.rawValue == target)
                let srcOK = (item.sources ?? []).contains { (BiasRating(rawValue: $0.b ?? "center")?.bucket.rawValue == target) }
                if !shareOK && !biasOK && !srcOK { return false }
            }
            let normTitle = normalized(item.title)
            if activeIDs.contains(item.id) || activeTitles.contains(normTitle) { return false }
            guard trimmedQuery.count >= 2 else { return true }
            let srcHay = (item.sources ?? []).map { "\($0.o ?? "") \($0.t ?? "")" }.joined(separator: " ")
            let hay = "\(item.title) \(item.tldr ?? "") \(item.summary ?? "") \(item.outlet ?? "") \(srcHay)"
            return normalized(hay).contains(q)
        }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(EditorialTheme.inkBorder)
                            .frame(height: 8)
                        Text(store.t("ARCHIVE & LIVE PRESS", "ARCHIVES & PRESSE EN DIRECT"))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .tracking(1.1)
                            .foregroundStyle(EditorialTheme.siftAccentInk)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(EditorialTheme.siftAccent)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(EditorialTheme.inkBorder).frame(height: 1)
                            }
                        Text(store.t("Search", "Recherche"))
                            .font(.system(size: 32, weight: .heavy, design: .default))
                            .tracking(-0.7)
                            .foregroundStyle(EditorialTheme.ink)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 14)
                    }
                    .background(EditorialTheme.cardSurface)
                    .overlay(Rectangle().stroke(EditorialTheme.inkBorder, lineWidth: 1))
                    .shadow(color: EditorialTheme.hardShadow, radius: 0, x: 0, y: 4)
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 6) {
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
                        Rectangle()
                            .fill(EditorialTheme.hairline)
                            .frame(height: 0.75)
                    }
                    .padding(.vertical, 4)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 18) {
                            ForEach(AngleFilter.allCases) { angle in
                                let active = selectedAngle == angle
                                Button {
                                    selectedAngle = angle
                                } label: {
                                    VStack(spacing: 4) {
                                        Text(angle.rawValue)
                                            .font(.system(size: 13.5, weight: active ? .semibold : .regular))
                                            .foregroundStyle(active ? EditorialTheme.ink : EditorialTheme.secondaryInk)
                                        Rectangle()
                                            .fill(active ? EditorialTheme.ink : Color.clear)
                                            .frame(height: 1.5)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 6)

                Divider()
                    .overlay(EditorialTheme.hairline)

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
                                .frame(maxWidth: .infinity)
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
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 28)
                                .padding(.vertical, 36)
                            } else {
                                let visibleToday = trimmedQuery.count >= 2 ? results : Array(results.prefix(12))
                                LazyVStack(spacing: 0) {
                                    ForEach(Array(visibleToday.enumerated()), id: \.element.id) { index, story in
                                        NavigationLink(value: story) {
                                            StoryRow(
                                                story: story,
                                                showBias: store.showBiasInFeed
                                            )
                                            .padding(.horizontal, 20)
                                        }
                                        .buttonStyle(.plain)

                                        if index < visibleToday.count - 1 {
                                            Divider()
                                                .overlay(EditorialTheme.hairline)
                                                .padding(.horizontal, 20)
                                        }
                                    }
                                }
                            }

                            archiveSection
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 24)
                }
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .task {
                await store.loadArchiveIfNeeded()
            }
            .navigationDestination(for: StoryItem.self) { story in
                StoryDetailView(story: story)
            }
        }
    }

    private var liveSearchCTACard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)

                Text(store.t("PRESS DOSSIER", "DOSSIER PRESSE"))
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

    @ViewBuilder
    private var archiveSection: some View {
        let items = trimmedQuery.count >= 2
            ? Array(filteredArchive.prefix(30))
            : Array(filteredArchive.prefix(archiveVisibleCount))

        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(
                    trimmedQuery.count >= 2
                        ? store.t("14-DAY ARCHIVE (\(items.count))", "ARCHIVES 14 JOURS (\(items.count))")
                        : store.t("HISTORY · LAST \(archiveDays) DAYS", "HISTORIQUE · \(archiveDays) DERNIERS JOURS")
                )
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.tertiaryInk)

                Spacer()

                if trimmedQuery.count < 2 {
                    Text("\(filteredArchive.count)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 8)

            if trimmedQuery.count < 2 {
                HStack(spacing: 8) {
                    ForEach(ArchiveScope.allCases) { scope in
                        let active = archiveScope == scope
                        Button {
                            archiveScope = scope
                            archiveVisibleCount = 25
                        } label: {
                            Text(store.t(scope.rawValue, scope == .all ? "Tout" : (scope == .world ? "Monde" : "France")))
                                .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(active ? EditorialTheme.ink : EditorialTheme.elevatedSurface)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    ForEach([7, 14], id: \.self) { days in
                        let active = archiveDays == days
                        Button {
                            archiveDays = days
                            archiveVisibleCount = 25
                        } label: {
                            Text("\(days)\(store.t("d", "j"))")
                                .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? EditorialTheme.canvas : EditorialTheme.secondaryInk)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(active ? EditorialTheme.ink : EditorialTheme.elevatedSurface)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            }

            if items.isEmpty {
                if store.isLoadingArchive {
                    ProgressView()
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                } else if trimmedQuery.count < 2 {
                    Text(store.t("No archived stories for this filter.", "Aucune archive pour ce filtre."))
                        .font(EditorialTheme.summaryCopy())
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                }
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(items) { item in
                        NavigationLink(value: item.toStoryItem()) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    if let outlet = item.outlet, !outlet.isEmpty {
                                        Text(outlet)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(EditorialTheme.ink)
                                    }
                                    if let total = item.totalSources, total > 1 {
                                        Text("· \(total) sources")
                                            .font(.system(size: 11))
                                            .foregroundStyle(EditorialTheme.secondaryInk)
                                    }
                                    Spacer()
                                    Text(item.relativeTime)
                                        .font(.system(size: 11))
                                        .foregroundStyle(EditorialTheme.tertiaryInk)
                                }

                                Text(item.title)
                                    .font(.system(size: 14.5, weight: .semibold))
                                    .foregroundStyle(EditorialTheme.ink)
                                    .lineLimit(2)

                                let snippet = (item.tldr?.isEmpty == false ? item.tldr : item.summary) ?? ""
                                if !snippet.isEmpty {
                                    Text(snippet)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(EditorialTheme.secondaryInk)
                                        .lineLimit(2)
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)

                        Divider()
                            .overlay(EditorialTheme.hairline)
                            .padding(.horizontal, 20)
                    }

                    if trimmedQuery.count < 2 && filteredArchive.count > items.count {
                        Button {
                            archiveVisibleCount += 25
                        } label: {
                            Text(store.t("Show more (\(filteredArchive.count - items.count) older)", "Afficher plus (\(filteredArchive.count - items.count) plus anciens)"))
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.ink)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(EditorialTheme.elevatedSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                                )
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                    }
                }
            }
        }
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
