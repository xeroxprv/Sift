import SwiftUI
import UIKit

enum EditorialTheme {
    // Adaptive paper & obsidian surfaces
    static let canvas = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.047, green: 0.047, blue: 0.055, alpha: 1.0) // #0C0C0E
            : UIColor(red: 0.980, green: 0.976, blue: 0.965, alpha: 1.0) // #FAF9F6
    })

    static let elevatedSurface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.086, green: 0.086, blue: 0.102, alpha: 1.0) // #16161A
            : UIColor(red: 0.949, green: 0.941, blue: 0.922, alpha: 1.0) // #F2F0EB
    })

    static let ink = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.953, green: 0.949, blue: 0.933, alpha: 1.0) // #F3F2EE
            : UIColor(red: 0.071, green: 0.071, blue: 0.078, alpha: 1.0) // #121214
    })

    static let secondaryInk = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.620, green: 0.616, blue: 0.600, alpha: 1.0) // #9E9D99
            : UIColor(red: 0.361, green: 0.357, blue: 0.341, alpha: 1.0) // #5C5B57
    })

    static let tertiaryInk = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.408, green: 0.404, blue: 0.388, alpha: 1.0) // #686763
            : UIColor(red: 0.557, green: 0.553, blue: 0.533, alpha: 1.0) // #8E8D88
    })

    static let hairline = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.141, green: 0.141, blue: 0.161, alpha: 1.0) // #242429
            : UIColor(red: 0.894, green: 0.882, blue: 0.855, alpha: 1.0) // #E4E1DA
    })

    // Muted editorial spectrum colors
    static let biasLeft = Color(red: 0.337, green: 0.451, blue: 0.612)   // #56739C
    static let biasCenter = Color(red: 0.549, green: 0.545, blue: 0.522) // #8C8B85
    static let biasRight = Color(red: 0.710, green: 0.412, blue: 0.357)  // #B5695B

    // Typography
    static func mastheadTitle() -> Font {
        .system(size: 32, weight: .bold, design: .serif)
    }

    static func heroHeadline() -> Font {
        .system(size: 24, weight: .semibold, design: .serif)
    }

    static func cardHeadline() -> Font {
        .system(size: 19, weight: .medium, design: .serif)
    }

    static func detailHeadline() -> Font {
        .system(size: 27, weight: .semibold, design: .serif)
    }

    static func bodyCopy() -> Font {
        .system(size: 15, weight: .regular, design: .default)
    }

    static func summaryCopy() -> Font {
        .system(size: 14, weight: .regular, design: .default)
    }

    static func metaLabel() -> Font {
        .system(size: 11, weight: .semibold, design: .default)
    }

    static func caption() -> Font {
        .system(size: 12, weight: .medium, design: .default)
    }
}
