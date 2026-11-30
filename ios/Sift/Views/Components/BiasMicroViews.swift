import SwiftUI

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
    let leftShare: Double
    let centerShare: Double
    let rightShare: Double
    var height: CGFloat = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    if leftShare > 0 {
                        RoundedRectangle(cornerRadius: height / 2)
                            .fill(EditorialTheme.biasLeft)
                            .frame(width: max(6, (geo.size.width - 4) * leftShare))
                    }
                    if centerShare > 0 {
                        RoundedRectangle(cornerRadius: height / 2)
                            .fill(EditorialTheme.biasCenter)
                            .frame(width: max(6, (geo.size.width - 4) * centerShare))
                    }
                    if rightShare > 0 {
                        RoundedRectangle(cornerRadius: height / 2)
                            .fill(EditorialTheme.biasRight)
                            .frame(width: max(6, (geo.size.width - 4) * rightShare))
                    }
                }
            }
            .frame(height: height)

            HStack {
                SpectrumLegendItem(label: "Left", percent: leftShare, color: EditorialTheme.biasLeft)
                Spacer()
                SpectrumLegendItem(label: "Center", percent: centerShare, color: EditorialTheme.biasCenter)
                Spacer()
                SpectrumLegendItem(label: "Right", percent: rightShare, color: EditorialTheme.biasRight)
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
