import SwiftUI
import AppKit

enum MiaoColors {
    static let accent = Color(red: 0.64, green: 0.24, blue: 0.16)
    static let paper = dynamic(light: 0xFAF7F0, dark: 0x24231F)
    static let window = dynamic(light: 0xF2EEE6, dark: 0x1B1B19)
    static let secondaryPaper = dynamic(light: 0xF5F1E8, dark: 0x2D2C27)
    static let ink = dynamic(light: 0x292824, dark: 0xEAE4D8)
    static let secondaryInk = dynamic(light: 0x777168, dark: 0xA9A296)
    static let border = dynamic(light: 0xDDD6CA, dark: 0x45423B)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return nsColor(isDark ? dark : light)
        })
    }

    private static func nsColor(_ rgb: UInt32) -> NSColor {
        NSColor(
            calibratedRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum MiaoFonts {
    static let reading = Font.custom("Songti SC", size: 18)
    static let editing = Font.custom("Songti SC", size: 17)
    static let title = Font.system(size: 20, weight: .semibold, design: .serif)
}

extension Date {
    var miaoListDescription: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) {
            return formatted(date: .omitted, time: .shortened)
        }
        if calendar.isDateInYesterday(self) {
            return "昨天"
        }
        return formatted(date: .abbreviated, time: .omitted)
    }

    var miaoFullDescription: String {
        formatted(date: .abbreviated, time: .shortened)
    }
}
