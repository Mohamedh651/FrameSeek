import Foundation
import Combine
import UIKit
import Photos
import CoreGraphics

/// Fetches the photo library, encodes any not-yet-indexed photos with CLIP off the
/// main thread, and stores their embeddings. Also observes the library so new photos
/// get embedded incrementally without a full re-scan.
///
/// The class as a whole lives on the main actor, like any normal ObservableObject —
/// only the specific storage/methods that do heavy off-main-thread work are carved
/// out as `nonisolated`.
@MainActor
final class PhotoIndexer: NSObject, ObservableObject, PHPhotoLibraryChangeObserver {
    @Published var isIndexing = false
    @Published var progress: (completed: Int, total: Int) = (0, 0)

    nonisolated private let embeddingStore: EmbeddingStore
    nonisolated private let imageEncoder: CLIPImageEncoder
    nonisolated private let imageManager = PHCachingImageManager()
    private var currentFetchResult: PHFetchResult<PHAsset>?

    init(embeddingStore: EmbeddingStore, imageEncoder: CLIPImageEncoder) {
        self.embeddingStore = embeddingStore
        self.imageEncoder = imageEncoder
        super.init()
        PHPhotoLibrary.shared().register(self)
    }

    deinit {
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    /// Safe to call repeatedly (e.g. every app launch): only new, not-yet-embedded
    /// photos are processed, so it's a cheap no-op once the library is fully indexed.
    func indexLibraryIfNeeded() async {
        let fetchOptions = PHFetchOptions()
        fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let fetchResult = PHAsset.fetchAssets(with: .image, options: fetchOptions)
        currentFetchResult = fetchResult

        let alreadyIndexed = (try? embeddingStore.indexedIdentifiers()) ?? []
        var assetsToIndex: [PHAsset] = []
        fetchResult.enumerateObjects { asset, _, _ in
            if !alreadyIndexed.contains(asset.localIdentifier) {
                assetsToIndex.append(asset)
            }
        }

        guard !assetsToIndex.isEmpty else { return }

        isIndexing = true
        progress = (0, assetsToIndex.count)

        for asset in assetsToIndex {
            await indexSingle(asset)
            progress.completed += 1
        }

        isIndexing = false
    }

    nonisolated private func indexSingle(_ asset: PHAsset) async {
        guard let cgImage = await requestThumbnail(for: asset) else { return }
        let encoder = imageEncoder
        // Run the actual CLIP forward pass off the main thread so indexing thousands
        // of photos doesn't stall the UI.
        let vector = try? await Task.detached(priority: .userInitiated) {
            try encoder.embed(cgImage: cgImage)
        }.value
        guard let vector else { return }
        try? embeddingStore.save(localIdentifier: asset.localIdentifier, vector: vector)
    }

    nonisolated private func requestThumbnail(for asset: PHAsset) async -> CGImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            // .highQualityFormat guarantees the completion handler fires exactly once —
            // .opportunistic fires twice and would double-resume this continuation.
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.resizeMode = .exact
            let targetSize = CGSize(width: 256, height: 256)
            imageManager.requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFill,
                options: options
            ) { image, _ in
                continuation.resume(returning: image?.cgImage)
            }
        }
    }

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in
            guard let fetchResult = currentFetchResult,
                  let details = changeInstance.changeDetails(for: fetchResult) else { return }
            currentFetchResult = details.fetchResultAfterChanges

            if !details.removedObjects.isEmpty {
                let removedIDs = details.removedObjects.map { $0.localIdentifier }
                try? embeddingStore.delete(localIdentifiers: removedIDs)
            }

            await indexLibraryIfNeeded()
        }
    }
}
