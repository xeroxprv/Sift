import AppKit
import CoreGraphics
import CoreText
import Foundation

struct IconPalette {
    let name: String
    let filename: String
    let bgTop: CGColor
    let bgBottom: CGColor
    let ink: CGColor
    let barLeft: CGColor
    let barCenter: CGColor
    let barRight: CGColor
}

func srgb(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    return CGColor(colorSpace: space, components: [r, g, b, alpha])!
}

func serifBoldCTFont(size: CGFloat) -> CTFont {
    let base = NSFont.systemFont(ofSize: size, weight: .bold)
    if let desc = base.fontDescriptor.withDesign(.serif),
       let nyFont = NSFont(descriptor: desc, size: size) {
        return nyFont as CTFont
    }
    if let georgia = NSFont(name: "Georgia-Bold", size: size) {
        return georgia as CTFont
    }
    return base as CTFont
}

func glyphPath(for character: Character, font: CTFont) -> CGPath {
    var utf16 = Array(String(character).utf16)
    var glyph: CGGlyph = 0
    CTFontGetGlyphsForCharacters(font, &utf16, &glyph, 1)
    guard let path = CTFontCreatePathForGlyph(font, glyph, nil) else {
        fatalError("Could not extract glyph path for \(character)")
    }
    return path
}

func renderIcon(palette: IconPalette, size: CGFloat = 1024.0) -> CGImage {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil,
        width: Int(size),
        height: Int(size),
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        fatalError("Failed to create CGContext")
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // 1. Full-bleed vertical gradient background
    let gradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [palette.bgTop, palette.bgBottom] as CFArray,
        locations: [0.0, 1.0]
    )!
    // CoreGraphics bottom-up Y: top is size, bottom is 0
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: size / 2, y: size),
        end: CGPoint(x: size / 2, y: 0),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    // 2. 3-segment grounded perspective rule
    let totalBarWidth: CGFloat = 408.0
    let barHeight: CGFloat = 26.0
    let barY: CGFloat = 224.0
    let gap: CGFloat = 12.0
    let segmentWidth: CGFloat = (totalBarWidth - 2.0 * gap) / 3.0 // 128.0
    let barStartX: CGFloat = (size - totalBarWidth) / 2.0 // 308.0
    let segmentCornerRadius: CGFloat = 5.0

    let barColors = [palette.barLeft, palette.barCenter, palette.barRight]
    for i in 0..<3 {
        let segX = barStartX + CGFloat(i) * (segmentWidth + gap)
        let rect = CGRect(x: segX, y: barY, width: segmentWidth, height: barHeight)
        let rounded = CGPath(roundedRect: rect, cornerWidth: segmentCornerRadius, cornerHeight: segmentCornerRadius, transform: nil)
        ctx.saveGState()
        ctx.addPath(rounded)
        ctx.setFillColor(barColors[i])
        ctx.fillPath()
        ctx.restoreGState()
    }

    // 3. Cropped bold editorial serif "S"
    let cropBaselineY: CGFloat = barY + barHeight + 38.0 // 288.0
    let targetUncroppedHeight: CGFloat = 560.0
    let uncroppedBottomY: CGFloat = 246.0 // ~42px shaved off at y = 288 for a crisp architectural foot

    let ctFont = serifBoldCTFont(size: 700.0)
    let rawPath = glyphPath(for: "S", font: ctFont)
    let rawBounds = rawPath.boundingBoxOfPath
    let scale = targetUncroppedHeight / rawBounds.height

    let scaledWidth = rawBounds.width * scale
    let targetX = (size - scaledWidth) / 2.0
    let tx = targetX - rawBounds.minX * scale
    let ty = uncroppedBottomY - rawBounds.minY * scale

    var transform = CGAffineTransform(translationX: tx, y: ty).scaledBy(x: scale, y: scale)
    guard let positionedPath = rawPath.copy(using: &transform) else {
        fatalError("Failed to transform glyph path")
    }

    ctx.saveGState()
    ctx.clip(to: CGRect(x: 0, y: cropBaselineY, width: size, height: size - cropBaselineY))
    ctx.addPath(positionedPath)
    ctx.setFillColor(palette.ink)
    ctx.fillPath()
    ctx.restoreGState()

    guard let image = ctx.makeImage() else {
        fatalError("Failed to create CGImage")
    }
    return image
}

func savePNG(_ image: CGImage, to url: URL) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode PNG for \(url.path)")
    }
    try! data.write(to: url)
    print("Wrote \(url.path) (\(image.width)x\(image.height))")
}

func squirclePath(in rect: CGRect) -> CGPath {
    // Continuous iOS-style superellipse approximation via CGPath(roundedRect:)
    let radius = rect.width * 0.2237
    return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func drawLabel(_ text: String, centerX: CGFloat, topY: CGFloat, color: NSColor, size: CGFloat = 22, weight: NSFont.Weight = .medium) {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color,
    ]
    let attrStr = NSAttributedString(string: text, attributes: attrs)
    let strSize = attrStr.size()
    // NSGraphicsContext is flipped if we draw via NSString, so draw using CTLine for exact CG coordinates
    let line = CTLineCreateWithAttributedString(attrStr)
    if let ctx = NSGraphicsContext.current?.cgContext {
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: centerX - strSize.width / 2.0, y: topY - strSize.height)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
}

func renderPreviewSheet(icons: [(IconPalette, CGImage)], to outputURL: URL) {
    let width = 1680
    let height = 720
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        fatalError("Failed to create preview CGContext")
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Neutral split backdrop: left third light studio gray, right two-thirds dark slate
    ctx.setFillColor(srgb(0xECEAE4))
    ctx.fill(CGRect(x: 0, y: 0, width: 560, height: height))

    ctx.setFillColor(srgb(0x1C1C20))
    ctx.fill(CGRect(x: 560, y: 0, width: 1120, height: height))

    // Subtle vertical divider
    ctx.setFillColor(srgb(0x000000, alpha: 0.08))
    ctx.fill(CGRect(x: 559, y: 0, width: 1, height: height))

    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.current = nsCtx

    // Large squircle previews (300x300)
    let largeSize: CGFloat = 300.0
    let largeY: CGFloat = 320.0
    let centers: [CGFloat] = [280.0, 840.0, 1400.0]

    for (idx, (palette, cgImage)) in icons.enumerated() {
        let cx = centers[idx]
        let rect = CGRect(x: cx - largeSize / 2.0, y: largeY, width: largeSize, height: largeSize)
        let sq = squirclePath(in: rect)

        // Drop shadow
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 26, color: srgb(0x000000, alpha: idx == 0 ? 0.16 : 0.45))
        ctx.addPath(sq)
        ctx.setFillColor(srgb(0x000000))
        ctx.fillPath()
        ctx.restoreGState()

        // Icon inside squircle
        ctx.saveGState()
        ctx.addPath(sq)
        ctx.clip()
        ctx.draw(cgImage, in: rect)
        ctx.restoreGState()

        // Hairline border
        ctx.saveGState()
        ctx.addPath(sq)
        ctx.setStrokeColor(idx == 0 ? srgb(0x000000, alpha: 0.10) : srgb(0xFFFFFF, alpha: 0.12))
        ctx.setLineWidth(1.5)
        ctx.strokePath()
        ctx.restoreGState()

        let labelColor = idx == 0
            ? NSColor(srgbRed: 0.12, green: 0.12, blue: 0.13, alpha: 1.0)
            : NSColor(srgbRed: 0.92, green: 0.92, blue: 0.90, alpha: 1.0)
        drawLabel(palette.name, centerX: cx, topY: largeY - 22, color: labelColor, size: 22, weight: .semibold)
    }

    // Home-Screen scale (120x120) previews for Light & Dark
    let smallSize: CGFloat = 120.0
    let smallY: CGFloat = 95.0
    let smallConfigs: [(Int, CGFloat, String, NSColor)] = [
        (0, 280.0, "Home Screen (120px)", NSColor(srgbRed: 0.35, green: 0.35, blue: 0.33, alpha: 1.0)),
        (1, 840.0, "Home Screen Dark (120px)", NSColor(srgbRed: 0.65, green: 0.65, blue: 0.63, alpha: 1.0)),
        (2, 1400.0, "Home Screen Tinted (120px)", NSColor(srgbRed: 0.65, green: 0.65, blue: 0.63, alpha: 1.0)),
    ]

    for (idx, cx, subtitle, subColor) in smallConfigs {
        let (_, cgImage) = icons[idx]
        let rect = CGRect(x: cx - smallSize / 2.0, y: smallY, width: smallSize, height: smallSize)
        let sq = squirclePath(in: rect)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 12, color: srgb(0x000000, alpha: idx == 0 ? 0.15 : 0.40))
        ctx.addPath(sq)
        ctx.setFillColor(srgb(0x000000))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(sq)
        ctx.clip()
        ctx.draw(cgImage, in: rect)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(sq)
        ctx.setStrokeColor(idx == 0 ? srgb(0x000000, alpha: 0.10) : srgb(0xFFFFFF, alpha: 0.12))
        ctx.setLineWidth(1.0)
        ctx.strokePath()
        ctx.restoreGState()

        drawLabel(subtitle, centerX: cx, topY: smallY - 14, color: subColor, size: 15, weight: .medium)
    }

    guard let sheetImage = ctx.makeImage() else {
        fatalError("Failed to create preview sheet")
    }
    savePNG(sheetImage, to: outputURL)
}

let palettes: [IconPalette] = [
    IconPalette(
        name: "Light (Any Appearance)",
        filename: "AppIcon-Light.png",
        bgTop: srgb(0xFDFCF9),
        bgBottom: srgb(0xF2EFE7),
        ink: srgb(0x111114),
        barLeft: srgb(0x4D6D98),
        barCenter: srgb(0x8A8982),
        barRight: srgb(0xB86556)
    ),
    IconPalette(
        name: "Dark Appearance",
        filename: "AppIcon-Dark.png",
        bgTop: srgb(0x18181D),
        bgBottom: srgb(0x0A0A0D),
        ink: srgb(0xF5F4F0),
        barLeft: srgb(0x6789B5),
        barCenter: srgb(0x9B9A93),
        barRight: srgb(0xCA7868)
    ),
    IconPalette(
        name: "Tinted Appearance",
        filename: "AppIcon-Tinted.png",
        bgTop: srgb(0x121215),
        bgBottom: srgb(0x08080A),
        ink: srgb(0xFFFFFF),
        barLeft: srgb(0xCCCCCC),
        barCenter: srgb(0x949494),
        barRight: srgb(0xCCCCCC)
    ),
]

let assetDir = URL(fileURLWithPath: "/Users/orlanloison/.gemini/antigravity/scratch/sift-news/ios/Sift/Assets.xcassets/AppIcon.appiconset")
let previewURL = URL(fileURLWithPath: "/Users/orlanloison/.gemini/antigravity/brain/b973685d-4d66-4d47-a605-3b285c70cd9c/sift_icon_preview.png")

var rendered: [(IconPalette, CGImage)] = []
for palette in palettes {
    let image = renderIcon(palette: palette)
    savePNG(image, to: assetDir.appendingPathComponent(palette.filename))
    rendered.append((palette, image))
}
renderPreviewSheet(icons: rendered, to: previewURL)
