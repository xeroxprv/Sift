import SwiftUI

extension Notification.Name {
    static let siftReplayOnboardingTour = Notification.Name("sift.replayOnboardingTour")
}

struct OnboardingTourView: View {
    let onFinish: () -> Void

    @State private var currentPage: Int = 0
    private let totalPages = 5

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
                .animation(.spring(response: 0.42, dampingFraction: 0.86), value: currentPage)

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
                        .frame(width: index == currentPage ? 22 : 7, height: 6)
                        .animation(.spring(response: 0.35, dampingFraction: 0.78), value: currentPage)
                        .onTapGesture {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                currentPage = index
                            }
                        }
                }
            }

            Button {
                if currentPage < totalPages - 1 {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        currentPage += 1
                    }
                } else {
                    onFinish()
                }
            } label: {
                HStack(spacing: 8) {
                    Text(currentPage == totalPages - 1 ? "Start Reading" : "Next")
                        .font(.system(size: 15.5, weight: .semibold))
                    Image(systemName: currentPage == totalPages - 1 ? "arrow.right" : "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(EditorialTheme.canvas)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(EditorialTheme.ink)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
        }
        .padding(.top, 10)
        .padding(.bottom, 22)
        .background(EditorialTheme.canvas)
    }
}

private struct OnboardingSlideView: View {
    let index: Int
    let isActive: Bool
    let availableWidth: CGFloat

    private var meta: (kicker: String, title: String, subtitle: String, icon: String) {
        switch index {
        case 0:
            return (
                "01 · REAL JOURNALISM",
                "Real Full-Text Briefs",
                "Read verbatim reporting from open-access outlets like The Conversation, Rest of World, Carbon Brief & Reporterre—zero ads, zero AI filler.",
                "doc.plaintext"
            )
        case 1:
            return (
                "02 · BALANCED COVERAGE",
                "Every Perspective",
                "See how Left, Center, and Right outlets cover the same story, compare How Words Shift, and explore the International Lens.",
                "chart.bar.xaxis"
            )
        case 2:
            return (
                "03 · OPEN ACCESS ROUTING",
                "Never Hit a Dead End",
                "Spot Free vs. Paywall sources at a glance and jump straight to a free full-text sibling article in one tap.",
                "arrow.triangle.branch"
            )
        case 3:
            return (
                "04 · EVIDENCE CHECK",
                "Confront with Research",
                "Test media framing against peer-reviewed studies, meta-analyses, and academic books with direct DOI and PDF links.",
                "books.vertical.fill"
            )
        default:
            return (
                "05 · DAILY BRIEF & SEARCH",
                "5-Min Brief & Live Search",
                "Catch up fast with your 5-story Morning Brief or build an instant multi-source dossier on any topic.",
                "sparkles"
            )
        }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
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
                            .symbolEffect(.bounce, value: isActive)
                    }
                    .scaleEffect(isActive ? 1.0 : 0.86)
                    .opacity(isActive ? 1.0 : 0.65)
                    .animation(.spring(response: 0.48, dampingFraction: 0.72), value: isActive)

                    Text(meta.kicker)
                        .font(EditorialTheme.metaLabel())
                        .tracking(1.3)
                        .foregroundStyle(EditorialTheme.secondaryInk)
                }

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
                .offset(y: isActive ? 0 : 8)
                .opacity(isActive ? 1.0 : 0.7)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: isActive)

                miniPreviewCard
                    .scaleEffect(isActive ? 1.0 : 0.96)
                    .opacity(isActive ? 1.0 : 0.75)
                    .animation(.spring(response: 0.5, dampingFraction: 0.82), value: isActive)
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 20)
            .frame(width: availableWidth, alignment: .leading)
        }
    }

    @ViewBuilder
    private var miniPreviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch index {
            case 0:
                RealTextPreview(isActive: isActive)
            case 1:
                PerspectiveSpectrumPreview(isActive: isActive)
            case 2:
                FreeRoutingPreview(isActive: isActive)
            case 3:
                ResearchConfrontPreview(isActive: isActive)
            default:
                BriefAndSearchPreview(isActive: isActive)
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
    let isActive: Bool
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
                Spacer()
                Text("FREE")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(freeGreen)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(freeGreen.opacity(0.12))
                    .clipShape(Capsule())
            }

            VStack(alignment: .leading, spacing: 7) {
                Text("“Central banks face a delicate balancing act as services inflation cools more slowly than headline energy prices…”")
                    .font(.system(size: 13.5, weight: .regular, design: .serif))
                    .foregroundStyle(EditorialTheme.ink.opacity(0.9))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                RoundedRectangle(cornerRadius: 2)
                    .fill(EditorialTheme.hairline)
                    .frame(height: 5)
                    .frame(maxWidth: isActive ? .infinity : 80)
                    .animation(.easeOut(duration: 0.55).delay(0.1), value: isActive)

                RoundedRectangle(cornerRadius: 2)
                    .fill(EditorialTheme.hairline)
                    .frame(height: 5)
                    .frame(maxWidth: isActive ? 220 : 60)
                    .animation(.easeOut(duration: 0.55).delay(0.18), value: isActive)
            }
        }
    }
}

private struct PerspectiveSpectrumPreview: View {
    let isActive: Bool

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
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(EditorialTheme.biasLeft)
                        .frame(width: isActive ? barGeo.size.width * 0.30 : 12)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(EditorialTheme.biasCenter)
                        .frame(width: isActive ? barGeo.size.width * 0.42 : 12)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(EditorialTheme.biasRight)
                        .frame(width: isActive ? max(12, barGeo.size.width * 0.28 - 6) : 12)
                }
                .animation(.spring(response: 0.65, dampingFraction: 0.8), value: isActive)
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

            HStack(spacing: 6) {
                microTag("How Words Shift")
                microTag("International Lens")
            }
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
    let isActive: Bool
    private let freeGreen = Color(red: 0.24, green: 0.52, blue: 0.38)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Financial Times")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.ink)
                Text("PAYWALL")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.5)
                    .foregroundStyle(EditorialTheme.biasRight)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(EditorialTheme.biasRight.opacity(0.12))
                    .clipShape(Capsule())
                Spacer()
                Image(systemName: "arrow.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EditorialTheme.tertiaryInk)
            }

            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(freeGreen)
                Text("Read Free Full Article at France 24")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(EditorialTheme.canvas)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EditorialTheme.canvas.opacity(0.85))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(EditorialTheme.ink)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .scaleEffect(isActive ? 1.0 : 0.95)
            .animation(.spring(response: 0.5, dampingFraction: 0.78).delay(0.08), value: isActive)
        }
    }
}

private struct ResearchConfrontPreview: View {
    let isActive: Bool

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
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(EditorialTheme.biasLeft.opacity(0.12))
            .clipShape(Capsule())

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

                    Text("BOOK")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.5)
                        .foregroundStyle(EditorialTheme.secondaryInk)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(EditorialTheme.canvas)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.5))

                    Spacer()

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
            .opacity(isActive ? 1.0 : 0.6)
            .animation(.easeOut(duration: 0.45).delay(0.1), value: isActive)
        }
    }
}

private struct BriefAndSearchPreview: View {
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("MORNING BRIEF · 5 STORIES")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.9)
                        .foregroundStyle(EditorialTheme.secondaryInk)
                    Spacer()
                    Text("3/5")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(EditorialTheme.ink)
                }

                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(idx < (isActive ? 3 : 1) ? EditorialTheme.ink : EditorialTheme.hairline)
                            .frame(height: 5)
                            .animation(.easeOut(duration: 0.4).delay(Double(idx) * 0.06), value: isActive)
                    }
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                Text("Search any topic for a live dossier…")
                    .font(.system(size: 12.5))
                    .foregroundStyle(EditorialTheme.secondaryInk)
                    .lineLimit(1)
                Spacer()
                Text("LIVE")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(EditorialTheme.canvas)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(EditorialTheme.ink)
                    .clipShape(Capsule())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(EditorialTheme.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
        }
    }
}
