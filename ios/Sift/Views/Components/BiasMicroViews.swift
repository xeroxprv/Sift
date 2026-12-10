import SwiftUI

enum EditorialMotion {
    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.86)
    static let tourBouncy = Animation.spring(response: 0.44, dampingFraction: 0.68)
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.86)
    static let press = Animation.spring(response: 0.22, dampingFraction: 0.86)
    static let imageFade = Animation.easeOut(duration: 0.28)
}

struct EditorialPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.985 : 1.0))
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(reduceMotion ? .none : EditorialMotion.press, value: configuration.isPressed)
    }
}

struct MicroSpectrumBar: View {
    let breakdown: BiasBreakdown
    var width: CGFloat = 36
    var height: CGFloat = 3

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 1) {
                if breakdown.leftShare > 0 {
                    Rectangle()
                        .fill(EditorialTheme.biasLeft)
                        .frame(width: max(3, geo.size.width * breakdown.leftShare))
                }
                if breakdown.centerShare > 0 {
                    Rectangle()
                        .fill(EditorialTheme.biasCenter)
                        .frame(width: max(3, geo.size.width * breakdown.centerShare))
                }
                if breakdown.rightShare > 0 {
                    Rectangle()
                        .fill(EditorialTheme.biasRight)
                        .frame(width: max(3, geo.size.width * breakdown.rightShare))
                }
            }
            .clipShape(Capsule())
        }
        .frame(width: width, height: height)
        .accessibilityLabel(
            "Coverage split: \(Int(breakdown.leftShare * 100))% left, \(Int(breakdown.centerShare * 100))% center, \(Int(breakdown.rightShare * 100))% right"
        )
    }
}

struct CoverageSpectrumBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("sift.appLanguage") private var appLang: String = "en"
    let leftShare: Double
    let centerShare: Double
    let rightShare: Double
    var height: CGFloat = 6

    @State private var hasAppeared = false

    private var activeSegmentCount: Int {
        (leftShare > 0 ? 1 : 0) + (centerShare > 0 ? 1 : 0) + (rightShare > 0 ? 1 : 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let gapTotal = CGFloat(max(0, activeSegmentCount - 1)) * 2
                let usableWidth = max(0, geo.size.width - gapTotal)
                let progress: Double = (hasAppeared || reduceMotion) ? 1.0 : 0.0

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: height / 2)
                        .fill(EditorialTheme.hairline.opacity(0.6))
                        .frame(height: height)

                    HStack(spacing: 2) {
                        if leftShare > 0 {
                            RoundedRectangle(cornerRadius: height / 2)
                                .fill(EditorialTheme.biasLeft)
                                .frame(width: progress > 0 ? max(6, usableWidth * leftShare) : 0)
                        }
                        if centerShare > 0 {
                            RoundedRectangle(cornerRadius: height / 2)
                                .fill(EditorialTheme.biasCenter)
                                .frame(width: progress > 0 ? max(6, usableWidth * centerShare) : 0)
                        }
                        if rightShare > 0 {
                            RoundedRectangle(cornerRadius: height / 2)
                                .fill(EditorialTheme.biasRight)
                                .frame(width: progress > 0 ? max(6, usableWidth * rightShare) : 0)
                        }
                    }
                }
            }
            .frame(height: height)
            .onAppear {
                guard !hasAppeared else { return }
                if reduceMotion {
                    hasAppeared = true
                } else {
                    withAnimation(EditorialMotion.spring.delay(0.06)) {
                        hasAppeared = true
                    }
                }
            }

            HStack {
                SpectrumLegendItem(label: appLang == "fr" ? "Gauche" : "Left", percent: leftShare, color: EditorialTheme.biasLeft)
                Spacer()
                SpectrumLegendItem(label: appLang == "fr" ? "Centre" : "Center", percent: centerShare, color: EditorialTheme.biasCenter)
                Spacer()
                SpectrumLegendItem(label: appLang == "fr" ? "Droite" : "Right", percent: rightShare, color: EditorialTheme.biasRight)
            }
        }
    }
}

private struct SpectrumLegendItem: View {
    let label: String
    let percent: Double
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text("\(label) \(Int((percent * 100).rounded()))%")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(EditorialTheme.secondaryInk)
        }
    }
}

struct SubtleBiasTag: View {
    @AppStorage("sift.appLanguage") private var appLang: String = "en"
    let bias: BiasRating

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(bias.color)
                .frame(width: 6, height: 6)
            Text(bias.label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(EditorialTheme.secondaryInk)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(EditorialTheme.canvas.opacity(0.6))
        .overlay(
            Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.5)
        )
        .clipShape(Capsule())
    }
}

struct FactualityBadge: View {
    @AppStorage("sift.appLanguage") private var appLang: String = "en"
    let factuality: FactualityRating

    var body: some View {
        Text(factuality.label)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(EditorialTheme.secondaryInk)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(EditorialTheme.canvas.opacity(0.6))
            .overlay(
                Capsule().stroke(EditorialTheme.hairline, lineWidth: 0.5)
            )
            .clipShape(Capsule())
    }
}

struct OwnershipMicroLabel: View {
    let ownership: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "building.columns")
                .font(.system(size: 9.5))
                .foregroundStyle(EditorialTheme.tertiaryInk)
            Text(ownership)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(EditorialTheme.tertiaryInk)
                .lineLimit(1)
        }
    }
}
