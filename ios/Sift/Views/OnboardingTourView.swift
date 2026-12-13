import SwiftUI

extension Notification.Name {
    static let siftReplayOnboardingTour = Notification.Name("sift.replayOnboardingTour")
}

struct OnboardingTourView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onFinish: () -> Void

    @State private var currentPage: Int = 0
    private let totalPages = 7

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                topBar

                TabView(selection: $currentPage) {
                    ForEach(0..<totalPages, id: \.self) { index in
                        OnboardingSlideView(
                            index: index,
                            isActive: currentPage == index,
                            availableWidth: proxy.size.width
                        )
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                bottomControls
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .background(EditorialTheme.canvas.ignoresSafeArea())
        }
    }

    private var topBar: some View {
        HStack {
            Text("SIFT")
                .font(.system(size: 13, weight: .bold, design: .serif))
                .tracking(2.0)
                .foregroundStyle(EditorialTheme.ink)

            Spacer()

            Button("Skip") {
                onFinish()
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(EditorialTheme.secondaryInk)
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private var bottomControls: some View {
        VStack(spacing: 18) {
            HStack(spacing: 7) {
                ForEach(0..<totalPages, id: \.self) { index in
                    Capsule()
                        .fill(index == currentPage ? EditorialTheme.ink : EditorialTheme.hairline)
                        .frame(width: index == currentPage ? 22 : 6, height: 6)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                        .animation(reduceMotion ? .none : EditorialMotion.spring, value: currentPage)
                        .onTapGesture {
                            if reduceMotion {
                                currentPage = index
                            } else {
                                withAnimation(EditorialMotion.spring) {
                                    currentPage = index
                                }
                            }
                        }
                }
            }

            Button {
                if currentPage < totalPages - 1 {
                    if reduceMotion {
                        currentPage += 1
                    } else {
                        withAnimation(EditorialMotion.spring) {
                            currentPage += 1
                        }
                    }
                } else {
                    onFinish()
                }
            } label: {
                HStack(spacing: 8) {
                    Text(currentPage == totalPages - 1 ? "Start Reading" : "Next")
                        .font(.system(size: 15.5, weight: .semibold))
                        .contentTransition(.opacity)
                    Image(systemName: currentPage == totalPages - 1 ? "arrow.right" : "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(EditorialTheme.canvas)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(EditorialTheme.ink)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(EditorialPressButtonStyle())
            .padding(.horizontal, 24)
        }
        .padding(.top, 10)
        .padding(.bottom, 22)
        .background(EditorialTheme.canvas)
    }
}

private struct OnboardingSlideView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let index: Int
    let isActive: Bool
    let availableWidth: CGFloat

    @State private var beatBadge = false
    @State private var beatCopy = false
    @State private var beatPreview = false

    private var meta: (kicker: String, title: String, subtitle: String, icon: String) {
        switch index {
        case 0:
            return (
                "00 · WELCOME TO SIFT",
                "News & Politics, Clarified",
                "Sift is an independent news and French politics aggregator. Read verbatim journalism without ads, compare media framing, and explore 2027 party platforms backed by academic research.",
                "newspaper.fill"
            )
        case 1:
            return (
                "01 · REAL JOURNALISM",
                "Real Full-Text Briefs",
                "Read verbatim reporting from open-access outlets like The Conversation, Rest of World, Carbon Brief & Reporterre—zero ads, zero AI filler.",
                "doc.plaintext"
            )
        case 2:
            return (
                "02 · BALANCED COVERAGE",
                "Every Perspective",
                "See how Left, Center, and Right outlets cover the same story, compare How Words Shift, and explore the International Lens.",
                "chart.bar.xaxis"
            )
        case 3:
            return (
                "03 · OPEN ACCESS ROUTING",
                "Never Hit a Dead End",
                "Spot Free vs. Paywall sources at a glance and jump straight to a free full-text sibling article in one tap.",
                "arrow.triangle.branch"
            )
        case 4:
            return (
                "04 · EVIDENCE CHECK",
                "Confront with Research",
                "Test media framing against peer-reviewed studies, meta-analyses, and academic books with direct DOI and PDF links.",
                "books.vertical.fill"
            )
        case 5:
            return (
                "05 · FRENCH POLITICS",
                "2027 Parties & Platforms",
                "Compare 15 French parties across 8 policy themes, explore the interactive hemicycle, and read academic & normative analyses on 509 measures.",
                "building.columns.fill"
            )
        default:
            return (
                "06 · DAILY BRIEF & SEARCH",
                "5-Min Brief & Live Search",
                "Catch up fast with your 5-story Morning Brief or build an instant multi-source dossier on any topic.",
                "newspaper"
            )
        }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                // Beat 1 (0ms): icon badge + kicker
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(EditorialTheme.elevatedSurface)
                            .frame(width: 48, height: 48)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(EditorialTheme.hairline, lineWidth: 0.75)
                            )

                        Image(systemName: meta.icon)
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(EditorialTheme.ink)
                            .scaleEffect((beatBadge || reduceMotion) ? 1.0 : 0.74)
                            .rotationEffect(.degrees((beatBadge || reduceMotion) ? 0 : -7))
                    }

                    Text(meta.kicker)
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.3)
                        .foregroundStyle(EditorialTheme.secondaryInk)
                }
                .scaleEffect((beatBadge || reduceMotion) ? 1.0 : 0.88, anchor: .leading)
                .offset(y: (beatBadge || reduceMotion) ? 0 : 8)
                .opacity((beatBadge || reduceMotion) ? 1.0 : 0.0)

                // Beat 2 (70ms): serif title + subtitle rise
                VStack(alignment: .leading, spacing: 10) {
                    Text(meta.title)
                        .font(.system(size: 30, weight: .bold, design: .serif))
                        .foregroundStyle(EditorialTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(meta.subtitle)
                        .font(.system(size: 15.5, weight: .regular))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .scaleEffect((beatCopy || reduceMotion) ? 1.0 : 0.97, anchor: .leading)
                .offset(y: (beatCopy || reduceMotion) ? 0 : 16)
                .opacity((beatCopy || reduceMotion) ? 1.0 : 0.0)

                // Beat 3 (140ms): interactive editorial mini-preview reveal
                miniPreviewCard
                    .scaleEffect((beatPreview || reduceMotion) ? 1.0 : 0.94, anchor: .top)
                    .offset(y: (beatPreview || reduceMotion) ? 0 : 20)
                    .opacity((beatPreview || reduceMotion) ? 1.0 : 0.0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 20)
            .frame(width: availableWidth, alignment: .leading)
        }
        .task(id: isActive) {
            guard isActive else {
                beatBadge = false
                beatCopy = false
                beatPreview = false
                return
            }

            if reduceMotion {
                beatBadge = true
                beatCopy = true
                beatPreview = true
                return
            }

            beatBadge = false
            beatCopy = false
            beatPreview = false

            withAnimation(EditorialMotion.tourBouncy) {
                beatBadge = true
            }

            try? await Task.sleep(nanoseconds: 70_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(EditorialMotion.tourBouncy) {
                beatCopy = true
            }

            try? await Task.sleep(nanoseconds: 75_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(EditorialMotion.tourBouncy) {
                beatPreview = true
            }
        }
    }

    @ViewBuilder
    private var miniPreviewCard: some View {
        let previewActive = beatPreview || reduceMotion
        VStack(alignment: .leading, spacing: 12) {
            switch index {
            case 0:
                AppOverviewPreview(isRevealed: previewActive)
            case 1:
                RealTextPreview(isRevealed: previewActive)
            case 2:
                PerspectiveSpectrumPreview(isRevealed: previewActive)
            case 3:
                FreeRoutingPreview(isRevealed: previewActive)
            case 4:
                ResearchConfrontPreview(isRevealed: previewActive)
            case 5:
                PoliticsOverviewPreview(isRevealed: previewActive)
            default:
                BriefAndSearchPreview(isRevealed: previewActive)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EditorialTheme.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(EditorialTheme.hairline, lineWidth: 0.75)
        )
    }
}

private struct RealTextPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isRevealed: Bool
    private let freeGreen = Color(red: 0.24, green: 0.52, blue: 0.38)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(freeGreen)
                Text("Real full text · The Conversation")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("FREE")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(freeGreen)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(freeGreen.opacity(0.12))
                    .clipShape(Capsule())
                    .fixedSize()
            }
            .opacity(isRevealed ? 1.0 : 0.0)
            .offset(y: isRevealed ? 0 : 4)
            .animation(reduceMotion ? .none : EditorialMotion.spring, value: isRevealed)

            VStack(alignment: .leading, spacing: 8) {
                Text("“Central banks face a delicate balancing act as services inflation cools more slowly than headline energy prices…”")
                    .font(.system(size: 13.5, weight: .regular, design: .serif))
                    .foregroundStyle(EditorialTheme.ink.opacity(0.9))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(isRevealed ? 1.0 : 0.0)
                    .offset(y: isRevealed ? 0 : 6)
                    .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.08), value: isRevealed)

                GeometryReader { geo in
                    VStack(alignment: .leading, spacing: 6) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(EditorialTheme.hairline)
                            .frame(width: isRevealed ? geo.size.width : 0, height: 5)
                            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.14), value: isRevealed)

                        RoundedRectangle(cornerRadius: 2)
                            .fill(EditorialTheme.hairline)
                            .frame(width: isRevealed ? geo.size.width * 0.72 : 0, height: 5)
                            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.20), value: isRevealed)
                    }
                }
                .frame(height: 16)
            }
        }
    }
}

private struct PerspectiveSpectrumPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isRevealed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("COVERAGE SPECTRUM")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Spacer()
                Text("8 outlets")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }

            GeometryReader { barGeo in
                let usable = max(0, barGeo.size.width - 6)
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(EditorialTheme.hairline.opacity(0.6))
                        .frame(height: 9)

                    HStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(EditorialTheme.biasLeft)
                            .frame(width: isRevealed ? usable * 0.30 : 0)
                        RoundedRectangle(cornerRadius: 3)
                            .fill(EditorialTheme.biasCenter)
                            .frame(width: isRevealed ? usable * 0.42 : 0)
                        RoundedRectangle(cornerRadius: 3)
                            .fill(EditorialTheme.biasRight)
                            .frame(width: isRevealed ? usable * 0.28 : 0)
                    }
                    .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.06), value: isRevealed)
                }
            }
            .frame(height: 9)

            HStack {
                Text("Left 30%")
                    .foregroundStyle(EditorialTheme.biasLeft)
                Spacer()
                Text("Center 42%")
                    .foregroundStyle(EditorialTheme.biasCenter)
                Spacer()
                Text("Right 28%")
                    .foregroundStyle(EditorialTheme.biasRight)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .opacity(isRevealed ? 1.0 : 0.0)
            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.14), value: isRevealed)

            HStack(spacing: 6) {
                microTag("How Words Shift")
                microTag("International Lens")
            }
            .opacity(isRevealed ? 1.0 : 0.0)
            .offset(y: isRevealed ? 0 : 4)
            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.20), value: isRevealed)
        }
    }

    private func microTag(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(EditorialTheme.secondaryInk)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(EditorialTheme.canvas)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.5))
    }
}

private struct FreeRoutingPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isRevealed: Bool
    private let freeGreen = Color(red: 0.24, green: 0.52, blue: 0.38)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Financial Times")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                    .lineLimit(1)
                Text("PAYWALL")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.5)
                    .foregroundStyle(EditorialTheme.biasRight)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(EditorialTheme.biasRight.opacity(0.12))
                    .clipShape(Capsule())
                    .fixedSize()
                Spacer(minLength: 4)
                Image(systemName: "arrow.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }
            .opacity(isRevealed ? 0.55 : 1.0)
            .offset(y: isRevealed ? -2 : 0)
            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.10), value: isRevealed)

            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(freeGreen)
                Text("Read Free Full Article at France 24")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.canvas)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EditorialTheme.canvas.opacity(0.85))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(EditorialTheme.ink)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .offset(y: isRevealed ? 0 : 8)
            .opacity(isRevealed ? 1.0 : 0.25)
            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.12), value: isRevealed)
        }
    }
}

private struct ResearchConfrontPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isRevealed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Circle()
                    .fill(EditorialTheme.biasLeft)
                    .frame(width: 6.5, height: 6.5)
                Text("More Nuanced Than Media Framing")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EditorialTheme.biasLeft)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(EditorialTheme.biasLeft.opacity(0.12))
            .clipShape(Capsule())
            .opacity(isRevealed ? 1.0 : 0.0)
            .offset(y: isRevealed ? 0 : 4)
            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.04), value: isRevealed)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("META-ANALYSIS")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.5)
                        .foregroundStyle(EditorialTheme.ink)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(EditorialTheme.canvas)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.5))
                        .fixedSize()

                    Text("BOOK")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.5)
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(EditorialTheme.canvas)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.5))
                        .fixedSize()

                    Spacer(minLength: 4)

                    Text("DOI ↗")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(EditorialTheme.secondaryInk)
                    Text("PDF ↗")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(EditorialTheme.biasLeft)
                }

                Text("Cross-country empirical evidence across 14 studies shows structural effects vary by region.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .opacity(isRevealed ? 1.0 : 0.0)
            .offset(y: isRevealed ? 0 : 6)
            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.14), value: isRevealed)
        }
    }
}

private struct BriefAndSearchPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isRevealed: Bool
    @State private var filledCount = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("MORNING BRIEF · 5 STORIES")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.9)
                        .foregroundStyle(EditorialTheme.secondaryInk)
                    Spacer()
                    Text("\(min(5, max(filledCount, reduceMotion ? 3 : 0)))/5")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(EditorialTheme.ink)
                        .monospacedDigit()
                }

                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { idx in
                        let activeCount = reduceMotion ? 3 : filledCount
                        let isFilled = idx < activeCount
                        GeometryReader { segGeo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(EditorialTheme.hairline)
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(EditorialTheme.ink)
                                    .frame(width: isFilled ? segGeo.size.width : 0)
                                    .animation(reduceMotion ? .none : EditorialMotion.spring, value: isFilled)
                            }
                        }
                        .frame(height: 5)
                    }
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Text("Any topic — build a live dossier…")
                    .font(.system(size: 12.5))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Text("LIVE")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(EditorialTheme.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
            .opacity(isRevealed ? 1.0 : 0.0)
            .offset(y: isRevealed ? 0 : 6)
            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.20), value: isRevealed)
        }
        .task(id: isRevealed) {
            guard isRevealed else {
                filledCount = 0
                return
            }
            if reduceMotion {
                filledCount = 3
                return
            }
            filledCount = 0
            for step in 1...3 {
                try? await Task.sleep(nanoseconds: 75_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(EditorialMotion.spring) {
                    filledCount = step
                }
            }
        }
    }
}

private struct AppOverviewPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isRevealed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "newspaper")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                Text("NEWS AGGREGATOR")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(EditorialTheme.ink)
                Spacer()
                Text("Multi-source · Zero ads")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }
            .padding(10)
            .background(EditorialTheme.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
            .opacity(isRevealed ? 1.0 : 0.0)
            .offset(y: isRevealed ? 0 : 6)
            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.08), value: isRevealed)

            HStack(spacing: 8) {
                Image(systemName: "building.columns")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                Text("POLITICS & 2027")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(EditorialTheme.ink)
                Spacer()
                Text("15 parties · 509 measures")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }
            .padding(10)
            .background(EditorialTheme.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
            .opacity(isRevealed ? 1.0 : 0.0)
            .offset(y: isRevealed ? 0 : 6)
            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.16), value: isRevealed)
        }
    }
}

private struct PoliticsOverviewPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isRevealed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(["NFP", "Ensemble", "RN"], id: \.self) { label in
                    Text(label)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(EditorialTheme.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(EditorialTheme.canvas)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.5))
                }
                Spacer()
                Text("8 themes")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }
            .opacity(isRevealed ? 1.0 : 0.0)
            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.08), value: isRevealed)

            HStack(spacing: 8) {
                Image(systemName: "graduationcap.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(EditorialTheme.ink)
                Text("Academic & Normative Analysis · 509/509")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(EditorialTheme.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
            .opacity(isRevealed ? 1.0 : 0.0)
            .offset(y: isRevealed ? 0 : 6)
            .animation(reduceMotion ? .none : EditorialMotion.spring.delay(0.16), value: isRevealed)
        }
    }
}
