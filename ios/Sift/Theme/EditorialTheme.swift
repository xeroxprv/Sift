import SwiftUI
import UIKit

enum EditorialTheme {
    // Sift x Blast Neo-Brutalist Editorial Surfaces
    static let canvas = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.071, green: 0.075, blue: 0.078, alpha: 1.0) // #121314
            : UIColor(red: 0.973, green: 0.976, blue: 0.980, alpha: 1.0) // #F8F9FA
    })

    static let cardSurface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.106, green: 0.110, blue: 0.118, alpha: 1.0) // #1B1C1E
            : UIColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 1.0) // #FFFFFF
    })

    static let elevatedSurface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.133, green: 0.141, blue: 0.153, alpha: 1.0) // #222427
            : UIColor(red: 0.953, green: 0.953, blue: 0.961, alpha: 1.0) // #F3F3F5
    })

    static let tintSurface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.086, green: 0.129, blue: 0.110, alpha: 1.0) // #16211C
            : UIColor(red: 0.945, green: 0.976, blue: 0.961, alpha: 1.0) // #F1F9F5
    })

    static let calloutSurface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.094, green: 0.153, blue: 0.125, alpha: 1.0) // #182720
            : UIColor(red: 0.902, green: 0.957, blue: 0.925, alpha: 1.0) // #E6F4EC
    })

    static let ink = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.949, green: 0.945, blue: 0.925, alpha: 1.0) // #F2F1EC
            : UIColor(red: 0.157, green: 0.157, blue: 0.157, alpha: 1.0) // #282828
    })

    static let secondaryInk = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.651, green: 0.667, blue: 0.690, alpha: 1.0) // #A6AAB0
            : UIColor(red: 0.349, green: 0.365, blue: 0.384, alpha: 1.0) // #595D62
    })

    static let tertiaryInk = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.467, green: 0.486, blue: 0.518, alpha: 1.0) // #777C84
            : UIColor(red: 0.486, green: 0.510, blue: 0.545, alpha: 1.0) // #7C828B
    })

    static let hairline = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.180, green: 0.192, blue: 0.212, alpha: 1.0) // #2E3136
            : UIColor(red: 0.835, green: 0.847, blue: 0.863, alpha: 1.0) // #D5D8DC
    })

    static let inkBorder = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.282, green: 0.298, blue: 0.322, alpha: 1.0) // #484C52
            : UIColor(red: 0.157, green: 0.157, blue: 0.157, alpha: 1.0) // #282828
    })

    // Signature Sift Mint & Deep Emerald
    static let siftAccent = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.639, green: 0.922, blue: 0.761, alpha: 1.0) // #A3EBC2
            : UIColor(red: 0.710, green: 0.949, blue: 0.812, alpha: 1.0) // #B5F2CF
    })

    static let siftAccentInk = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.071, green: 0.075, blue: 0.078, alpha: 1.0) // #121314
            : UIColor(red: 0.157, green: 0.157, blue: 0.157, alpha: 1.0) // #282828
    })

    static let siftAccentStrong = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.145, green: 0.608, blue: 0.439, alpha: 1.0) // #259B70
            : UIColor(red: 0.102, green: 0.498, blue: 0.353, alpha: 1.0) // #1A7F5A
    })

    static let hardShadow = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0, green: 0, blue: 0, alpha: 0.55)
            : UIColor(red: 0.157, green: 0.157, blue: 0.157, alpha: 0.20)
    })

    // Muted editorial spectrum colors
    static let biasLeft = Color(red: 0.337, green: 0.451, blue: 0.612)   // #56739C
    static let biasCenter = Color(red: 0.549, green: 0.545, blue: 0.522) // #8C8B85
    static let biasRight = Color(red: 0.710, green: 0.412, blue: 0.357)  // #B5695B

    // Typography (Geometric Sans Display + IBM Plex Serif Body + Mono Metadata)
    static func mastheadTitle() -> Font {
        .system(size: 28, weight: .heavy, design: .default).italic()
    }

    static func heroHeadline() -> Font {
        .system(size: 26, weight: .heavy, design: .default)
    }

    static func cardHeadline() -> Font {
        .system(size: 18, weight: .bold, design: .default)
    }

    static func detailHeadline() -> Font {
        .system(size: 28, weight: .heavy, design: .default)
    }

    static func bodyCopy() -> Font {
        .system(size: 16.5, weight: .regular, design: .serif)
    }

    static func summaryCopy() -> Font {
        .system(size: 14.5, weight: .regular, design: .serif)
    }

    static func metaLabel() -> Font {
        .system(size: 11, weight: .semibold, design: .monospaced)
    }

    static func caption() -> Font {
        .system(size: 12, weight: .medium, design: .monospaced)
    }
}
