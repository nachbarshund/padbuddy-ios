import SwiftUI

/// Pops up once after an update: what the versions since the last time have brought.
struct NewsView: View {
    let releases: [Release]
    @Environment(\.dismiss) private var dismiss
    @State private var count = Release.page

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Logo(width: 64)
                Text("Das ist neu").font(.system(size: 30, weight: .heavy)).accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 6)
                ForEach(releases.prefix(count)) { release in
                    ReleaseText(release: release)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 24))
                }
                if count < releases.count {
                    Button("Mehr laden") { count += Release.page }
                        .font(.system(size: 17, weight: .semibold))
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .padding(.bottom, 12)
            .readableWidth()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Los geht’s") { dismiss() }
                .buttonStyle(BigButtonStyle(foreground: .black, background: Theme.accent))
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .readableWidth()
                .background(.black)
        }
        .background(.black)
        .presentationDetents(releases.count > 1 ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }
}

/// One version, here and in the settings.
struct ReleaseText: View {
    let release: Release

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            (Text(release.date).font(.footnote) + Text(" (\(release.version))").font(.caption2)).foregroundStyle(Theme.label)
            Text(release.title).font(.headline)
            Text(release.text).font(.subheadline).foregroundStyle(Theme.label)
        }
        .accessibilityElement(children: .combine)
    }
}
