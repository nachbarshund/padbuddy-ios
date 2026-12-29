import SwiftUI
import WatchKit

/// Fills the whole display, beside and below the system clock, and scales the design (208 x 248 points) to the watch.
struct WatchScreen<Leading: View, Content: View>: View {
    @ViewBuilder var leading: (CGFloat) -> Leading
    @ViewBuilder var content: (CGFloat) -> Content

    static var scale: CGFloat {
        let size = WKInterfaceDevice.current().screenBounds.size
        return min(size.width / 208, size.height / 248)
    }

    var body: some View {
        let scale = Self.scale
        VStack(spacing: 0) {
            // The right half of this line belongs to the system clock.
            leading(scale)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 26 * scale)
                .padding(.leading, 18 * scale)
                .padding(.trailing, 70 * scale)
            content(scale).frame(maxHeight: .infinity)
        }
        .padding(.top, 16 * scale)
        .padding(.horizontal, 12 * scale)
        .padding(.bottom, 13 * scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .ignoresSafeArea()
    }
}

struct WatchButtonStyle: ButtonStyle {
    var foreground: Color
    var background: Color
    var height: CGFloat
    var fontSize: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        WatchButtonFace(style: self, configuration: configuration)
    }
}

/// On the dimmed display only an outline: a bright area makes watchOS dim everything else even more.
private struct WatchButtonFace: View {
    var style: WatchButtonStyle
    var configuration: ButtonStyleConfiguration
    @Environment(\.isLuminanceReduced) private var isDimmed

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(style.height / 2, 26))
        // Dark text sits on a bright color, which then becomes the color of text and outline.
        let isBright = style.foreground == .black
        configuration.label
            .font(.system(size: style.fontSize, weight: .bold))
            .foregroundStyle(isDimmed && isBright ? style.background : style.foreground)
            .frame(maxWidth: .infinity)
            .frame(height: style.height)
            .background(isDimmed && isBright ? Color.black : style.background, in: shape)
            .overlay { shape.strokeBorder(style.background, lineWidth: isDimmed && isBright ? 2 : 0) }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
