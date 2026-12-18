import SwiftUI
import UIKit

enum EditorialTheme {
    // Adaptive paper & warm charcoal newsprint surfaces
    static let canvas = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.067, green: 0.067, blue: 0.063, alpha: 1.0) // #111110
            : UIColor(red: 0.980, green: 0.976, blue: 0.965, alpha: 1.0) // #FAF9F6
    })

    static let elevatedSurface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.102, green: 0.098, blue: 0.094, alpha: 1.0) // #1A1918
            : UIColor(red: 0.949, green: 0.941, blue: 0.922, alpha: 1.0) // #F2F0EB
    })

    static let ink = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.929, green: 0.918, blue: 0.886, alpha: 1.0) // #EDEAE2
            : UIColor(red: 0.071, green: 0.071, blue: 0.078, alpha: 1.0) // #121214
    })

    static let secondaryInk = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.631, green: 0.620, blue: 0.584, alpha: 1.0) // #A19E95
            : UIColor(red: 0.361, green: 0.357, blue: 0.341, alpha: 1.0) // #5C5B57
    })

    static let tertiaryInk = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.451, green: 0.439, blue: 0.408, alpha: 1.0) // #737068
            : UIColor(red: 0.557, green: 0.553, blue: 0.533, alpha: 1.0) // #8E8D88
    })

    static let hairline = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.169, green: 0.161, blue: 0.149, alpha: 1.0) // #2B2926
            : UIColor(red: 0.894, green: 0.882, blue: 0.855, alpha: 1.0) // #E4E1DA
    })

    // Muted editorial spectrum colors
    static let biasLeft = Color(red: 0.337, green: 0.451, blue: 0.612)   // #56739C
    static let biasCenter = Color(red: 0.549, green: 0.545, blue: 0.522) // #8C8B85
    static let biasRight = Color(red: 0.710, green: 0.412, blue: 0.357)  // #B5695B

    // Typography (Le Monde-inspired editorial serif)
    static func mastheadTitle() -> Font {
        .system(size: 38, weight: .bold, design: .serif)
    }

    static func heroHeadline() -> Font {
        .system(size: 28, weight: .bold, design: .serif)
    }

    static func cardHeadline() -> Font {
        .system(size: 20, weight: .semibold, design: .serif)
    }

    static func detailHeadline() -> Font {
        .system(size: 29, weight: .bold, design: .serif)
    }

    static func bodyCopy() -> Font {
        .system(size: 17.5, weight: .regular, design: .serif)
    }

    static func summaryCopy() -> Font {
        .system(size: 15, weight: .regular, design: .serif)
    }

    static func metaLabel() -> Font {
        .system(size: 11, weight: .semibold, design: .default)
    }

    static func caption() -> Font {
        .system(size: 12, weight: .medium, design: .default)
    }
}
