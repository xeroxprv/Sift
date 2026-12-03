import SwiftUI

struct StoryRow: View {
    let story: StoryItem
    let showBias: Bool
    var isHero: Bool = false
    var isRead: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: isHero ? 10 : 8) {
            if isHero, let imageString = story.imageUrl, let url = URL(string: imageString) {
                StoryHeroImage(url: url, height: 204)
                    .opacity(isRead ? 0.82 : 1.0)
                    .padding(.bottom, 4)
            }

            HStack(alignment: .center, spacing: 6) {
                Text(story.categoryDisplay)
                    .font(EditorialTheme.metaLabel())
                    .tracking(1.15)
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineLimit(1)
                    .layoutPriority(2)

                Text("·")
                    .font(EditorialTheme.metaLabel())
                    .foregroundStyle(EditorialTheme.tertiaryInk)

                Text(story.publishedDisplay)
                    .font(EditorialTheme.metaLabel())
                    .monospacedDigit()
                    .foregroundStyle(EditorialTheme.tertiaryInk)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if showBias && story.biasBreakdown.isBlindspot {
                    Text("·")
                        .font(EditorialTheme.metaLabel())
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                    Text("BLINDSPOT")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.85)
                        .foregroundStyle(EditorialTheme.ink.opacity(0.76))
                        .fixedSize()
                        .layoutPriority(1)
                }

                Spacer(minLength: 6)

                if isRead {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .bold))
                        Text("READ")
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(0.75)
                    }
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(EditorialTheme.elevatedSurface)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(EditorialTheme.secondaryInk.opacity(0.28), lineWidth: 0.6)
                    )
                    .fixedSize()
                    .layoutPriority(3)
                }
            }

            Text(story.title)
                .font(isHero ? EditorialTheme.heroHeadline() : EditorialTheme.cardHeadline())
                .tracking(isHero ? -0.2 : -0.1)
                .foregroundStyle(EditorialTheme.ink.opacity(isRead ? 0.62 : 1.0))
                .lineSpacing(isHero ? 2.5 : 2)
                .lineLimit(isHero ? 4 : 3)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !story.summary.isEmpty {
                Text(story.summary)
                    .font(EditorialTheme.summaryCopy())
                    .foregroundStyle(EditorialTheme.secondaryInk.opacity(isRead ? 0.68 : 1.0))
                    .lineSpacing(2.8)
                    .lineLimit(isHero ? 3 : 2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            footerLine
                .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, isHero ? 18 : 15)
        .contentShape(Rectangle())
    }

    private var footerLine: some View {
        HStack(alignment: .center, spacing: 7) {
            Text(story.leadSource.name)
                .font(EditorialTheme.caption())
                .foregroundStyle(EditorialTheme.secondaryInk)
                .lineLimit(1)
                .truncationMode(.tail)

            if showBias {
                if story.biasBreakdown.totalSources >= 2 {
                    Text("·")
                        .font(EditorialTheme.caption())
                        .foregroundStyle(EditorialTheme.tertiaryInk)

                    Text("\(story.biasBreakdown.totalSources) sources")
                        .font(EditorialTheme.caption())
                        .monospacedDigit()
                        .foregroundStyle(EditorialTheme.tertiaryInk)
                        .fixedSize()

                    MicroSpectrumBar(breakdown: story.biasBreakdown, width: 38, height: 3.5)
                } else {
                    Circle()
                        .fill(story.leadSource.bias.color)
                        .frame(width: 5.5, height: 5.5)
                        .accessibilityLabel("\(story.leadSource.bias.label) leaning outlet")
                }
            }

            Spacer(minLength: 6)

            if story.briefIsFullText == true {
                Text("FREE TEXT")
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.65)
                    .foregroundStyle(EditorialTheme.secondaryInk.opacity(0.85))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .overlay(
                        Capsule()
                            .stroke(EditorialTheme.hairline, lineWidth: 0.6)
                    )
                    .fixedSize()
            }
        }
    }
}

struct StoryHeroImage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let url: URL
    var height: CGFloat = 204
    var cornerRadius: CGFloat = 10

    @State private var loadedImage: UIImage?
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading || loadedImage != nil {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(EditorialTheme.elevatedSurface)
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .stroke(EditorialTheme.hairline, lineWidth: 0.5)
                        )

                    if let image = loadedImage {
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: height)
                            .overlay {
                                Image(uiImage: image)
                                    .resizable()
                                    .interpolation(.high)
                                    .antialiased(true)
                                    .scaledToFill()
                            }
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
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
