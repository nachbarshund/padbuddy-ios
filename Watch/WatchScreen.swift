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

/// Lets the Digital Crown change the speed.
struct CrownSpeed: ViewModifier {
    var speed: Double
    var set: (Double) -> Void

    func body(content: Content) -> some View {
        content
            .focusable()
            .digitalCrownRotation(
                Binding(get: { speed }, set: { set(($0 * 10).rounded() / 10) }),
                from: WalkMath.speeds.lowerBound, through: WalkMath.speeds.upperBound, by: WalkMath.speedStep,
                sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
    }
}

struct WatchButtonStyle: ButtonStyle {
    var foreground: Color
    var background: Color
    var height: CGFloat
    var fontSize: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .bold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(background, in: RoundedRectangle(cornerRadius: min(height / 2, 26)))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
