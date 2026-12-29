import HealthKit
import SwiftUI
import WidgetKit

/// Today's steps, made for StandBy, where iOS shows only small widgets. During a walk the Live Activity shows the walk itself.
struct DayStepsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: StepsBoard.widgetKind, provider: DayStepsProvider()) { entry in
            DayStepsView(entry: entry)
                // iOS leaves the background out in StandBy.
                .containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("Schritte heute")
        .description("Deine Schritte von heute, auch im Standby.")
        .supportedFamilies([.systemSmall])
    }
}

struct DayStepsEntry: TimelineEntry {
    enum Content: Equatable {
        case steps(Double, at: Date)
        /// A new day began and Health was closed since then.
        case locked
        /// Never read, or not allowed.
        case unknown
    }

    var date: Date
    var content: Content

    static let example = DayStepsEntry(date: .now, content: .steps(6480, at: .now))
}

struct DayStepsProvider: TimelineProvider {
    /// iOS decides in the end, usually every 15 to 60 minutes.
    private static let interval = 900.0

    func placeholder(in context: Context) -> DayStepsEntry { .example }

    func getSnapshot(in context: Context, completion: @escaping (DayStepsEntry) -> Void) {
        guard !context.isPreview else { return completion(.example) }
        Task { completion(await Self.current(.now)) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DayStepsEntry>) -> Void) {
        Task {
            let now = Date.now
            let entry = await Self.current(now)
            var entries = [entry]
            // Yesterday's steps must not stay, even if iOS does not ask again in time.
            if case .steps = entry.content, let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) {
                entries.append(DayStepsEntry(date: midnight, content: .locked))
            }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(Self.interval))))
        }
    }

    /// Reads Health itself if it is open, so the number also follows while the app is closed. Otherwise the last note counts.
    private static func current(_ now: Date) async -> DayStepsEntry {
        // Only the app can ask for permission and tell if it has it. Without a note there is none.
        guard let note = StepsBoard.note else { return DayStepsEntry(date: now, content: .unknown) }
        let midnight = Calendar.current.startOfDay(for: now)
        let parts = note.parts.filter { $0.start >= midnight }
        if let day = try? await DaySteps.read(from: HKHealthStore(), parts: parts, midnight: midnight, now: now) {
            let fresh = StepsNote(day: day, parts: parts, date: now)
            // The app may have written in the meantime and knows more about a running walk.
            if let latest = StepsBoard.note, latest.date <= now { StepsBoard.note = fresh }
            return DayStepsEntry(date: now, content: .steps(fresh.steps, at: now))
        }
        return DayStepsEntry(date: now, content: note.isCurrent(at: now) ? .steps(note.steps, at: note.date) : .locked)
    }
}

private struct DayStepsView: View {
    var entry: DayStepsEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WalkIcon.steps.view(size: 26)
            Spacer(minLength: 4)
            Text(number)
                .numberStyle(46)
                .foregroundStyle(.white)
                .widgetAccentable()
            Text("Schritte heute")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
            Text(hint)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.label)
                .padding(.top, 2)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var number: String {
        if case .steps(let steps, _) = entry.content { return Format.whole(steps) }
        return "–"
    }

    /// The number can be old, so it always says from when it is.
    private var hint: String {
        switch entry.content {
        case .steps(_, let date): "Stand \(Format.time(date)) Uhr"
        case .locked: "iPhone entsperren"
        case .unknown: "PadBuddy öffnen"
        }
    }

    private var spoken: String {
        if case .steps(let steps, _) = entry.content { return "Heute \(Format.whole(steps)) Schritte, \(hint)" }
        return "Schritte heute unbekannt, \(hint)"
    }
}
