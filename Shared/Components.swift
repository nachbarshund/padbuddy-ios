import SwiftUI

/// The two footprints of the logo.
struct Footprints: View {
    var color = Theme.accent

    var body: some View {
        GeometryReader { space in
            let unit = min(space.size.width / 40, space.size.height / 36)
            ZStack {
                foot(unit).offset(x: -11 * unit, y: -5 * unit)
                foot(unit).offset(x: 11 * unit, y: 5 * unit)
            }
            .frame(width: space.size.width, height: space.size.height)
        }
        .aspectRatio(40 / 36, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func foot(_ unit: CGFloat) -> some View {
        Capsule().fill(color).frame(width: 14 * unit, height: 22 * unit).rotationEffect(.degrees(-8))
    }
}

/// Footprints inside a belt.
struct Logo: View {
    var width: CGFloat

    var body: some View {
        Capsule()
            .strokeBorder(Theme.accent, lineWidth: width * 0.1)
            .overlay { Footprints().frame(width: width * 0.44) }
            .frame(width: width, height: width * 0.74)
            .accessibilityHidden(true)
    }
}

enum WalkIcon {
    case speed, calories, steps, duration, distance, stepLength

    private var symbol: String? {
        switch self {
        case .speed: "speedometer"
        case .calories: "flame"
        case .steps: nil
        case .duration: "stopwatch"
        case .distance: "arrow.left.and.right"
        case .stepLength: "ruler"
        }
    }

    @ViewBuilder
    func view(size: CGFloat) -> some View {
        if let symbol {
            Image(systemName: symbol)
                .font(.system(size: size * 0.88, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
        } else {
            Footprints().frame(width: size, height: size)
        }
    }
}

/// A belt seen from above, drawn clockwise from the middle of the top.
struct BeltShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - radius, y: rect.midY), radius: radius, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addArc(center: CGPoint(x: rect.minX + radius, y: rect.midY), radius: radius, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// The ring around the step count. The marks move while the belt runs.
struct BeltRing: View {
    var progress: Double
    var steps: Double
    var isMoving: Bool
    var lineWidth: CGFloat
    var numberSize: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Only on a watch with the wrist down. The fewer bright areas, the less watchOS dims the numbers.
    @Environment(\.isLuminanceReduced) private var isDimmed

    var body: some View {
        ZStack {
            BeltShape().stroke(Theme.track, lineWidth: lineWidth)
            BeltShape().trim(from: 0, to: progress).stroke(isDimmed ? Theme.accentDim : Theme.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !isMoving || reduceMotion || isDimmed)) { timeline in
                let turn = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.7) / 0.7
                BeltShape().stroke(.black.opacity(0.45), style: StrokeStyle(lineWidth: lineWidth, dash: [2, 13], dashPhase: -15 * turn))
            }
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
        .overlay {
            VStack(spacing: numberSize * 0.1) {
                Text(Format.whole(steps)).numberStyle(numberSize)
                HStack(spacing: numberSize * 0.1) {
                    WalkIcon.steps.view(size: numberSize * 0.28)
                    Text("Schritte").font(.system(size: max(11, numberSize * 0.24))).foregroundStyle(Theme.label)
                }
            }
            .padding(.horizontal, lineWidth * 2)
            .accessibilityElement(children: .combine)
        }
    }
}

/// Icon and value side by side, the unit small below.
struct Metric: View {
    var icon: WalkIcon
    var value: String
    var unit: String
    var size: CGFloat

    var body: some View {
        VStack(spacing: size * 0.12) {
            HStack(spacing: size * 0.18) {
                icon.view(size: size * 0.64)
                Text(value).numberStyle(size)
            }
            Text(unit).font(.system(size: max(10, size * 0.46))).foregroundStyle(Theme.label).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Minus, the speed, plus.
struct SpeedControl: View {
    var speed: Double
    var numberSize: CGFloat
    var buttonSize: CGFloat
    var buttonColor = Theme.surfaceHigh
    var change: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            button("minus", label: "Langsamer", by: -1)
            Spacer(minLength: 0)
            VStack(spacing: numberSize * 0.08) {
                Text(Format.speed(speed)).numberStyle(numberSize)
                HStack(spacing: 4) {
                    WalkIcon.speed.view(size: max(12, numberSize * 0.24))
                    Text("km/h").font(.system(size: max(11, numberSize * 0.22))).foregroundStyle(Theme.label)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            button("plus", label: "Schneller", by: 1)
        }
    }

    private func button(_ symbol: String, label: String, by steps: Int) -> some View {
        Button { change(steps) } label: {
            Image(systemName: symbol)
                .font(.system(size: buttonSize * 0.36, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: buttonSize, height: buttonSize)
                .background(buttonColor, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}

/// Says on every screen that the numbers are made up.
struct DemoBadge: View {
    var size: CGFloat = 12

    var body: some View {
        Text("DEMO")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, size * 0.6)
            .padding(.vertical, size * 0.25)
            .overlay { Capsule().strokeBorder(Theme.accent, lineWidth: 1) }
            .fixedSize()
            .accessibilityLabel("Demo-Modus")
    }
}

/// Opens one screen directly, for pictures: `-screen live`.
enum StartScreen {
    static var name: String? { UserDefaults.standard.string(forKey: "screen") }
}
