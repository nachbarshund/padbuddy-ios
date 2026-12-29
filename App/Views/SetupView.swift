import SwiftUI

/// Asks for height and weight before the first walk, because steps and calories are estimated from them.
struct SetupView: View {
    private let finish: (BodyData) -> Void
    @State private var values: BodyData

    init(suggestion: BodyData, finish: @escaping (BodyData) -> Void) {
        self.finish = finish
        _values = State(initialValue: suggestion)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Logo(width: 64)
                Text("Größe und Gewicht").font(.system(size: 30, weight: .heavy)).accessibilityAddTraits(.isHeader)
                Text("Daraus schätzt PadBuddy Deine Schritte und Kalorien.")
                    .font(.system(size: 17)).foregroundStyle(Theme.label)
                    .padding(.bottom, 6)
                HStack(spacing: 12) {
                    wheel("Größe", unit: "cm", range: BodyData.heights, value: $values.heightCm)
                    wheel("Gewicht", unit: "kg", range: BodyData.weights, value: $values.weightKg)
                }
                Text("Du kannst beides jederzeit in den Einstellungen ändern.")
                    .font(.footnote).foregroundStyle(Theme.label)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .padding(.bottom, 12)
            .readableWidth()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Speichern") { finish(values) }
                .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .readableWidth()
                .background(.black)
        }
        .background(.black)
        .interactiveDismissDisabled()
        .preferredColorScheme(.dark)
    }

    private func wheel(_ title: String, unit: String, range: ClosedRange<Double>, value: Binding<Double>) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.system(size: 17, weight: .bold)).accessibilityHidden(true)
            Picker(title, selection: value) {
                ForEach(Array(stride(from: range.lowerBound, through: range.upperBound, by: 1)), id: \.self) {
                    Text("\(Format.whole($0)) \(unit)").tag($0)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .frame(minWidth: 0, maxWidth: .infinity)
            .frame(height: 170)
            .clipped()
        }
        .padding(.top, 16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24))
    }
}
