import SwiftUI

struct IndexingView: View {
    @EnvironmentObject private var appModel: AppModel

    private var fraction: Double {
        let total = appModel.indexer.progress.total
        guard total > 0 else { return 0 }
        return Double(appModel.indexer.progress.completed) / Double(total)
    }

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            ProgressView(value: fraction)
                .progressViewStyle(.linear)
                .frame(width: 220)

            Text("Indexing your photos…")
                .font(.headline)

            Text("\(appModel.indexer.progress.completed) of \(appModel.indexer.progress.total)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Text("This only happens once. FrameSeek is analyzing your library on-device so search stays instant afterward.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Spacer()
        }
        .padding()
    }
}
