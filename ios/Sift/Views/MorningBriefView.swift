import SwiftUI

struct MorningBriefView: View {
    @EnvironmentObject private var store: NewsStore
    @Environment(\.dismiss) private var dismiss

    @State private var currentIndex: Int = 0
    @State private var detailStory: StoryItem?

    private var stories: [StoryItem] {
        store.briefStories
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topProgressHeader
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 12)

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
                        ForEach(Array(stories.enumerated()), id: \.element.id) { index, story in
                            BriefStoryPage(story: story) {
                                detailStory = story
                            }
                            .tag(index)
                        }

                        caughtUpPage
                            .tag(stories.count)
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .onChange(of: currentIndex) { _, newValue in
                        if newValue < stories.count {
                            store.markBriefStoryRead(stories[newValue].id)
                        }
                    }

                    bottomNavBar
                }
            }
            .background(EditorialTheme.canvas.ignoresSafeArea())
            .onAppear {
                if let first = stories.first {
                    store.markBriefStoryRead(first.id)
                }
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
        }
    }

    private var topProgressHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.briefEditionTitle.uppercased())
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.2)
                        .foregroundStyle(EditorialTheme.secondaryInk)

                    Text(currentIndex < stories.count
                         ? "Story \(currentIndex + 1) of \(stories.count)"
                         : "Edition Complete")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(EditorialTheme.ink)
                        .frame(width: 30, height: 30)
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(Circle())
                }
                .accessibilityLabel("Close brief")
            }

            HStack(spacing: 5) {
                ForEach(0..<max(1, stories.count), id: \.self) { idx in
                    let isRead = idx <= currentIndex
                    RoundedRectangle(cornerRadius: 2)
                        .fill(isRead ? EditorialTheme.ink : EditorialTheme.hairline)
                        .frame(height: 3)
                        .frame(maxWidth: .infinity)
                        .animation(.easeInOut(duration: 0.2), value: currentIndex)
                }
            }
        }
    }

    private var caughtUpPage: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "checkmark.circle")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(EditorialTheme.ink)

            Text("You’re all caught up")
                .font(EditorialTheme.heroHeadline())
                .foregroundStyle(EditorialTheme.ink)

            Text("You’ve read today’s \(stories.count) essential stories—with full context across perspectives.")
                .font(EditorialTheme.bodyCopy())
                .foregroundStyle(EditorialTheme.secondaryInk)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 36)

            Button {
                dismiss()
            } label: {
                Text("Back to Today")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 13)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())
            }
            .padding(.top, 8)

            Spacer()
        }
    }

    private var bottomNavBar: some View {
        HStack {
            Button {
                withAnimation {
                    currentIndex = max(0, currentIndex - 1)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Previous")
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(currentIndex > 0 ? EditorialTheme.ink : EditorialTheme.tertiaryInk)
            }
            .disabled(currentIndex == 0)

            Spacer()

            if currentIndex < stories.count - 1 {
                Button {
                    withAnimation {
                        currentIndex += 1
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("Next Story")
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())
                }
            } else if currentIndex == stories.count - 1 {
                Button {
                    withAnimation {
                        currentIndex = stories.count
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("Finish Brief")
                        Image(systemName: "checkmark")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(EditorialTheme.canvas)
        .overlay(alignment: .top) {
            Divider().overlay(EditorialTheme.hairline)
        }
    }
}

private struct BriefStoryPage: View {
    @EnvironmentObject private var store: NewsStore
    let story: StoryItem
    let onOpenFullStory: () -> Void

    @State private var paragraphs: [String] = []
    @State private var hdImageURL: String?

    private var displayedParagraphs: [String] {
        if !paragraphs.isEmpty { return paragraphs }
        if let pre = story.resume, !pre.isEmpty { return pre }
        return story.summary.isEmpty ? [] : [story.summary]
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 6) {
                        Text(story.categoryDisplay)
                            .font(EditorialTheme.metaLabel())
                            .tracking(1.1)
                            .foregroundStyle(EditorialTheme.secondaryInk)
                        Text("·")
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                        Text(story.publishedDisplay)
                            .font(EditorialTheme.metaLabel())
                            .foregroundStyle(EditorialTheme.tertiaryInk)
                    }
                    .lineLimit(1)

                    Text(story.title)
                        .font(EditorialTheme.detailHeadline())
                        .foregroundStyle(EditorialTheme.ink)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 8) {
                        Text(story.leadSource.name)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(EditorialTheme.secondaryInk)
                        if let ownership = story.leadSource.ownership {
                            OwnershipMicroLabel(ownership: ownership)
                        }
                    }

                    if let imgStr = hdImageURL ?? story.imageUrl,
                       let upgraded = ImageURLUpgrader.upgrade(imgStr),
                       let url = URL(string: upgraded) {
                        StoryHeroImage(url: url)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(displayedParagraphs.enumerated()), id: \.offset) { _, para in
                            Text(para)
                                .font(.system(size: 16.5, weight: .regular))
                                .foregroundStyle(EditorialTheme.ink.opacity(0.92))
                                .lineSpacing(5)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    HStack(spacing: 10) {
                        SubtleBiasTag(bias: story.visionComparison?.placedBias ?? story.leadSource.bias)
                        if story.biasBreakdown.totalSources >= 2 {
                            Text("\(story.biasBreakdown.totalSources) sources")
                                .font(EditorialTheme.caption())
                                .foregroundStyle(EditorialTheme.tertiaryInk)
                            MicroSpectrumBar(breakdown: story.biasBreakdown)
                        }
                        Spacer()
                        Button("Full Analysis →") {
                            onOpenFullStory()
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(EditorialTheme.ink)
                    }
                    .padding(14)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                    )
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(width: proxy.size.width, alignment: .leading)
            }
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
