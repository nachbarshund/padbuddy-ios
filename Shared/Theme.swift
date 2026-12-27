import SwiftUI

/// Pure black, white and one accent. Red is only for ending a walk.
enum Theme {
    static let accent = Color(red: 0xD2 / 255, green: 0xFF / 255, blue: 0x3C / 255)
    static let accentDim = Color(red: 0x5E / 255, green: 0x73 / 255, blue: 0x20 / 255)
    static let surface = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
    static let surfaceHigh = Color(red: 0x2C / 255, green: 0x2C / 255, blue: 0x2E / 255)
    static let track = Color(red: 0x24 / 255, green: 0x24 / 255, blue: 0x26 / 255)
    static let label = Color(red: 0xA1 / 255, green: 0xA1 / 255, blue: 0xA6 / 255)
    static let end = Color(red: 0xFF / 255, green: 0x69 / 255, blue: 0x61 / 255)
}

extension View {
    /// Keeps cards from becoming endless bars on an iPhone that lies on its side.
    func readableWidth() -> some View {
        frame(maxWidth: 560).frame(maxWidth: .infinity)
    }

    /// Numbers: system font, heavy and italic, digits of equal width.
    func numberStyle(_ size: CGFloat) -> some View {
        font(.system(size: size, weight: .heavy).italic())
            .monospacedDigit()
            .tracking(-0.02 * size)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}
