import SwiftUI

private struct ThinkerIdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct ThinkerDetailView: View {
    @EnvironmentObject private var politicsStore: PoliticsStore
    let thinker: ThinkerProfile

    @State private var activeSafariURL: ThinkerIdentifiableURL?
    @State private var liveStudies: [PolicySource] = []
    @State private var isLoadingLiveStudies = false
    @State private var hasLoadedLiveStudies = false

    private var syntheticParty: PoliticalParty {
        PoliticalParty(
            id: thinker.id,
            name: thinker.name,
            shortName: thinker.name,
            leader: thinker.role,
            spectrumLabel: "Research",
            officialProgramUrl: thinker.videos.first?.url ?? thinker.studies.first?.url ?? "",
            proposals: thinker.coreIdeas
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerSection

                if !thinker.videos.isEmpty {
                    videoSection
                }

                if !thinker.coreIdeas.isEmpty {
                    ideasSection
                }

                debatesSection

                studiesSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(EditorialTheme.canvas.ignoresSafeArea())
        .navigationTitle(thinker.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $activeSafariURL) { item in
            SafariView(url: item.url, entersReaderIfAvailable: false)
                .ignoresSafeArea()
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("THINKERS & ECONOMIC RESEARCH")
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.tertiaryInk)

            Text(thinker.name)
                .font(EditorialTheme.detailHeadline())
                .foregroundStyle(EditorialTheme.ink)

            Text(thinker.role)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(EditorialTheme.secondaryInk)

            Text(thinker.focusLabel)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(EditorialTheme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(EditorialTheme.elevatedSurface)
                .overlay(
                    Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.75)
                )
                .clipShape(Capsule())

            Text(thinker.bio)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(EditorialTheme.ink.opacity(0.9))
                .lineSpacing(4)
                .padding(.top, 4)
        }
    }

    private var videoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("FEATURED VIDEO SUMMARY")
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)

            ForEach(thinker.videos) { video in
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.rectangle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(EditorialTheme.biasRight)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(video.channel)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(EditorialTheme.secondaryInk)
                            Text(video.timestampLabel)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                        }
                        Spacer()
                    }

                    Text(video.title)
                        .font(.system(size: 17, weight: .bold, design: .serif))
                        .foregroundStyle(EditorialTheme.ink)

                    Text(video.summary)
                        .font(.system(size: 14.5, weight: .regular))
                        .foregroundStyle(EditorialTheme.ink.opacity(0.9))
                        .lineSpacing(4)

                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(Array(video.keyTakeaways.enumerated()), id: \.offset) { _, point in
                            HStack(alignment: .top, spacing: 8) {
                                Text("•")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                Text(point)
                                    .font(.system(size: 13.5, weight: .regular))
                                    .foregroundStyle(EditorialTheme.ink.opacity(0.88))
                                    .lineSpacing(3)
                            }
                        }
                    }

                    if let url = URL(string: video.url) {
                        Button {
                            activeSafariURL = ThinkerIdentifiableURL(url: url)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.circle.fill")
                                Text("Watch Full Interview on YouTube")
                                Spacer()
                                Image(systemName: "arrow.up.right")
                            }
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(EditorialTheme.canvas)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(EditorialTheme.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(EditorialPressButtonStyle())
                    }
                }
                .padding(14)
                .background(EditorialTheme.elevatedSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(EditorialTheme.hairline, lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private var ideasSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("KEY PROPOSALS & FEASIBILITY")
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)

            VStack(spacing: 10) {
                ForEach(thinker.coreIdeas) { idea in
                    NavigationLink {
                        ProposalDetailView(party: syntheticParty, proposal: idea)
                            .environmentObject(politicsStore)
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(idea.title)
                                    .font(.system(size: 15, weight: .semibold, design: .serif))
                                    .foregroundStyle(EditorialTheme.ink)
                                    .multilineTextAlignment(.leading)

                                Text(idea.summary)
                                    .font(.system(size: 13))
                                    .foregroundStyle(EditorialTheme.secondaryInk)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                                .padding(.top, 4)
                        }
                        .padding(12)
                        .background(EditorialTheme.elevatedSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(EditorialTheme.hairline, lineWidth: 0.75)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(EditorialPressButtonStyle())
                }
            }
        }
    }

    private var debatesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ECONOMIC DEBATES & LIMITS")
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)

            Text(thinker.academicDebates)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(EditorialTheme.ink.opacity(0.9))
                .lineSpacing(4)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EditorialTheme.elevatedSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(EditorialTheme.hairline, lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var studiesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("PEER-REVIEWED STUDIES & SOURCES")
                .font(EditorialTheme.metaLabel())
                .tracking(1.2)
                .foregroundStyle(EditorialTheme.secondaryInk)

            ForEach(thinker.studies) { src in
                sourceButton(src)
            }

            if let firstIdea = thinker.coreIdeas.first {
                Button {
                    Task {
                        isLoadingLiveStudies = true
                        liveStudies = await politicsStore.fetchLiveStudies(for: firstIdea)
                        hasLoadedLiveStudies = true
                        isLoadingLiveStudies = false
                    }
                } label: {
                    HStack(spacing: 8) {
                        if isLoadingLiveStudies {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "books.vertical.fill")
                        }
                        Text(hasLoadedLiveStudies ? "Refresh Live Studies (OpenAlex & Crossref)" : "Check Live Studies (OpenAlex & Crossref)")
                        Spacer()
                    }
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(EditorialTheme.elevatedSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.75)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(EditorialPressButtonStyle())
            }

            if !liveStudies.isEmpty {
                ForEach(liveStudies) { src in
                    sourceButton(src)
                }
            }
        }
    }

    private func sourceButton(_ src: PolicySource) -> some View {
        Button {
            if let url = URL(string: src.url) {
                activeSafariURL = ThinkerIdentifiableURL(url: url)
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(src.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(EditorialTheme.ink)
                        .multilineTextAlignment(.leading)

                    let yearStr = src.year.map { " · \($0)" } ?? ""
                    Text("\(src.publisherOrJournal)\(yearStr)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                }
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .padding(.top, 2)
            }
            .padding(12)
            .background(EditorialTheme.elevatedSurface)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(EditorialPressButtonStyle())
    }
}
