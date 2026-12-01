import SwiftUI

struct StoryRow: View {
    let story: StoryItem
    let showBias: Bool
    var isHero: Bool = false
    var isRead: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: isHero ? 12 : 8) {
            if isHero, let imageString = story.imageUrl, let url = URL(string: imageString) {
                StoryHeroImage(url: url)
                    .opacity(isRead ? 0.85 : 1.0)
                    .padding(.bottom, 2)
            }

            HStack(spacing: 6) {
                Text(story.categoryDisplay)
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.1)
                    .foregroundStyle(EditorialTheme.secondaryInk)

                Text("·")
                    .font(EditorialTheme.metaLabel())
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Text(story.publishedDisplay)
                    .font(EditorialTheme.metaLabel())
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .lineLimit(1)

                Text("·")
                    .font(EditorialTheme.metaLabel())
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Text("~\(story.readMinutes) min read")
                    .font(EditorialTheme.metaLabel())
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .lineLimit(1)

                if showBias && story.biasBreakdown.isBlindspot {
                    Text("·")
                        .font(EditorialTheme.metaLabel())
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                    Text("BLINDSPOT")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(EditorialTheme.secondaryInk)
                }

                Spacer(minLength: 4)

                if isRead {
                    Text("READ")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.7)
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(EditorialTheme.elevatedSurface)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.5))
                        .fixedSize()
                }
            }
            .lineLimit(1)

            Text(story.title)
                .font(isHero ? EditorialTheme.heroHeadline() : EditorialTheme.cardHeadline())
                .foregroundStyle(EditorialTheme.ink.opacity(isRead ? 0.56 : 1.0))
                .lineSpacing(2)
                .lineLimit(isHero ? 4 : 3)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !story.summary.isEmpty {
                Text(story.summary)
                    .font(EditorialTheme.summaryCopy())
                    .foregroundStyle(EditorialTheme.secondaryInk.opacity(isRead ? 0.72 : 1.0))
                    .lineSpacing(2.5)
                    .lineLimit(isHero ? 3 : 2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            footerLine
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, isHero ? 16 : 14)
        .contentShape(Rectangle())
    }

    private var footerLine: some View {
        HStack(spacing: 8) {
            Text(story.leadSource.name)
                .font(EditorialTheme.caption())
                .foregroundStyle(EditorialTheme.secondaryInk)

            if showBias {
                if story.biasBreakdown.totalSources >= 2 {
                    Text("·")
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.tertiaryInk)

                    Text("\(story.biasBreakdown.totalSources) sources")
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.tertiaryInk)

                    MicroSpectrumBar(breakdown: story.biasBreakdown)
                } else {
                    Circle()
                        .fill(story.leadSource.bias.color)
                        .frame(width: 5, height: 5)
                        .accessibilityLabel("\(story.leadSource.bias.label) leaning outlet")
                }
            }

            Spacer(minLength: 6)

            if story.briefIsFullText == true {
                Text("FREE TEXT")
                    .font(.system(size: 9.5, weight: .medium))
                    .tracking(0.6)
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .lineLimit(1)
            }
        }
    }
}

struct StoryHeroImage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let url: URL

    @State private var loadedImage: UIImage?
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading || loadedImage != nil {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(EditorialTheme.elevatedSurface)
                        .frame(maxWidth: .infinity)
                        .frame(height: 196)

                    if let image = loadedImage {
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: 196)
                            .overlay {
                                Image(uiImage: image)
                                    .resizable()
                                    .interpolation(.high)
                                    .antialiased(true)
                                    .scaledToFill()
                            }
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                            )
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? .none : EditorialMotion.imageFade, value: loadedImage != nil)
            } else {
                EmptyView()
            }
        }
        .task(id: url) {
            await fetchHDImage()
        }
    }

    private func fetchHDImage() async {
        isLoading = true
        let upgradedURL = ImageURLUpgrader.upgrade(url.absoluteString).flatMap(URL.init) ?? url
        if let cached = StoryImageCache.shared.image(for: upgradedURL) {
            loadedImage = cached
            isLoading = false
            return
        }

        var request = URLRequest(url: upgradedURL, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 8.0)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                isLoading = false
                return
            }
            if let uiImage = UIImage(data: data) {
                let pixelWidth = uiImage.size.width * uiImage.scale
                if pixelWidth >= 440 {
                    StoryImageCache.shared.store(uiImage, for: upgradedURL)
                    if reduceMotion {
                        loadedImage = uiImage
                    } else {
                        withAnimation(EditorialMotion.imageFade) {
                            loadedImage = uiImage
                        }
                    }
                }
            }
        } catch {
            // Collapse cleanly rather than showing a broken or pixelated image
        }
        isLoading = false
    }
}

private final class StoryImageCache {
    static let shared = StoryImageCache()
    private let cache = NSCache<NSURL, UIImage>()

    init() {
        cache.countLimit = 80
    }

    func image(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    func store(_ image: UIImage, for url: URL) {
        cache.setObject(image, forKey: url as NSURL)
    }
}
