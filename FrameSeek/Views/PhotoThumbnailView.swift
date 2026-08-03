import SwiftUI
import UIKit
import Photos

struct PhotoThumbnailView: View {
    let localIdentifier: String
    @State private var image: UIImage?

    private static let imageManager = PHCachingImageManager()

    var body: some View {
        ZStack {
            Rectangle().fill(.gray.opacity(0.15))
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
        }
        .task(id: localIdentifier) {
            image = await Self.loadThumbnail(localIdentifier: localIdentifier)
        }
    }

    private static func loadThumbnail(localIdentifier: String) async -> UIImage? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil).firstObject else {
            return nil
        }
        let options = PHImageRequestOptions()
        // .highQualityFormat fires its completion handler exactly once, which keeps
        // this a simple single-resume async call.
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        options.resizeMode = .exact
        let targetSize = CGSize(width: 220, height: 220)

        return await withCheckedContinuation { continuation in
            imageManager.requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFill,
                options: options
            ) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }
}
