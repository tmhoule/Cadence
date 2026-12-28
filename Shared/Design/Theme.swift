import SwiftUI

public extension Color {
    init(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: text).scanHexInt64(&value)
        let red = Double((value >> 16) & 0xFF) / 255
        let green = Double((value >> 8) & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        self.init(red: red, green: green, blue: blue)
    }
}

public struct Palette {
    public let background: Color
    public let card: Color
    public let cardStroke: Color
    public let chip: Color
    public let textPrimary: Color
    public let textSecondary: Color
    public let track: Color
    public let accentBlue: Color

    public static func resolve(_ scheme: ColorScheme) -> Palette {
        if scheme == .dark {
            return Palette(
                background: Color(hex: "0E1621"),
                card: Color(hex: "162637"),
                cardStroke: Color.white.opacity(0.07),
                chip: Color(hex: "22344A"),
                textPrimary: Color(hex: "F2F5F7"),
                textSecondary: Color(hex: "8FA0B3"),
                track: Color(hex: "2A3B4F"),
                accentBlue: Color(hex: "4A9FE8")
            )
        }
        return Palette(
            background: Color(hex: "EEF2F7"),
            card: Color(hex: "FFFFFF"),
            cardStroke: Color.black.opacity(0.08),
            chip: Color(hex: "E7EDF5"),
            textPrimary: Color(hex: "101927"),
            textSecondary: Color(hex: "5A6B7B"),
            track: Color(hex: "D9E2EC"),
            accentBlue: Color(hex: "2E7FD1")
        )
    }
}

public enum StatusColor {
    public static let green = Color(hex: "3ECF8E")
    public static let yellow = Color(hex: "E7C559")
    public static let orange = Color(hex: "E78559")
    public static let red = Color(hex: "E56B6B")

    public static func tone(_ tone: StatusTone) -> Color {
        switch tone {
        case .green: return green
        case .yellow: return yellow
        case .orange: return orange
        case .red: return red
        }
    }
}

public enum AppFont {
    public static func title(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

public enum Theme {
    public static let accent = Color(hex: "4A9FE8")

    /// The dark surface the widgets sit on, matching the reference design.
    public static let widgetBackground = LinearGradient(
        colors: [Color(hex: "16263A"), Color(hex: "0E1621")],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    public static func palette(_ scheme: ColorScheme) -> Palette {
        Palette.resolve(scheme)
    }

    public static func background(_ scheme: ColorScheme) -> Color {
        Palette.resolve(scheme).background
    }

    public static func card(_ scheme: ColorScheme) -> Color {
        Palette.resolve(scheme).card
    }

    public static func textPrimary(_ scheme: ColorScheme) -> Color {
        Palette.resolve(scheme).textPrimary
    }

    public static func textSecondary(_ scheme: ColorScheme) -> Color {
        Palette.resolve(scheme).textSecondary
    }

    public static func chip(_ scheme: ColorScheme) -> Color {
        Palette.resolve(scheme).chip
    }

    public static func stroke(_ scheme: ColorScheme) -> Color {
        Palette.resolve(scheme).cardStroke
    }

    public static func track(_ scheme: ColorScheme) -> Color {
        Palette.resolve(scheme).track
    }
}