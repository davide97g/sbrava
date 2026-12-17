import SwiftUI

/// sbrava design tokens. Derived from the reference: near-black ink, acid lime as the
/// single accent, soft 24pt cards, expanded heavy numerals for anything you read mid-run.
enum Palette {
    static let ink = Color(hex: 0x0C0D0B)        // app background
    static let surface = Color(hex: 0x17181A)    // cards
    static let surfaceHi = Color(hex: 0x222326)  // pressed / nested
    static let lime = Color(hex: 0xC6F432)       // the one accent
    static let limeDeep = Color(hex: 0x6E8F12)   // lime shadows, gradients
    static let text = Color(hex: 0xF2F3EE)
    static let muted = Color(hex: 0x8B8D86)
    static let faint = Color(hex: 0x4A4C47)
    static let danger = Color(hex: 0xFF5A4E)
    static let stroke = Color.white.opacity(0.07)
    static let onLime = Color(hex: 0x10130A)
}

enum Radius {
    static let card: CGFloat = 24
    static let tile: CGFloat = 16
    static let control: CGFloat = 14
}

enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
}

extension Font {
    /// Big glanceable metric (timer, distance). SF Pro Expanded Heavy, tabular digits.
    static func metric(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.expanded).monospacedDigit()
    }
    static let sbTitle = Font.system(.title2, design: .default, weight: .bold).width(.expanded)
    static let sbHeadline = Font.system(.headline, design: .rounded, weight: .semibold)
    static let sbBody = Font.system(.body, design: .rounded)
    static let sbCaption = Font.system(.footnote, design: .rounded, weight: .medium)
    static let sbLabel = Font.system(.caption, design: .rounded, weight: .semibold)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum Motion {
    static let snappy = Animation.spring(response: 0.32, dampingFraction: 0.82)
    static let soft = Animation.spring(response: 0.5, dampingFraction: 0.9)
}
