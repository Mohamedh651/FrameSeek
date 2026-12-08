import Foundation
import Photos
import CoreLocation

/// What the chat shows back: a sentence, the photos it's about, and where they were taken.
struct PhotoAnswer {
    var text: String
    var photoIDs: [String] = []
    var places: [PhotoPlace] = []
}

/// Answers questions about the photo library: what, when, where, and how many.
/// Combines photo dates and GPS from PhotoKit with CLIP search over the stored embeddings.
@MainActor
final class PhotoAssistant {
    private let textEncoder: CLIPTextEncoder
    private let embeddingStore: EmbeddingStore
    private let placeNamer = PlaceNamer()

    /// CLIP scores below this almost never match what was asked for.
    nonisolated static let minimumScore: Float = 0.17
    /// Keep results this close to the best match.
    nonisolated static let scoreWindow: Float = 0.07

    init(textEncoder: CLIPTextEncoder, embeddingStore: EmbeddingStore) {
        self.textEncoder = textEncoder
        self.embeddingStore = embeddingStore
    }

    var usesAppleIntelligence: Bool { ModelParser.isAvailable }

    func answer(_ question: String) async -> PhotoAnswer {
        let query = await ModelParser.parse(question)
        let hasSubject = !query.subject.isEmpty

        guard hasSubject || query.range != nil else {
            return PhotoAnswer(text: "Ask me about what's in your photos, when you took them, or where you were. For example: “Where was I on Dec 1st?” or “When was I last at the beach?”")
        }

        // 1. Photos from the time asked about (or all of them)
        let assets = fetchAssets(in: query.range)
        let byID = Dictionary(assets.map { ($0.localIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        let when = query.rangeLabel.map { " " + phrase(for: $0) } ?? ""

        // 2. Narrow to what's in them
        var matches: [PHAsset]
        if hasSubject {
            let ranked = await rank(query.subject, among: query.range == nil ? nil : Set(byID.keys))
            matches = ranked.compactMap { byID[$0] }
        } else {
            matches = assets
        }

        guard !matches.isEmpty else {
            if assets.isEmpty, query.range != nil {
                return PhotoAnswer(text: "I couldn't find any photos from\(when).")
            }
            return PhotoAnswer(text: "I couldn't find photos of \(query.subject)\(when).")
        }

        let what = hasSubject ? " of \(query.subject)" : ""
        let count = matches.count

        switch query.intent {
        case .count:
            return PhotoAnswer(text: "You have \(count) \(plural("photo", count))\(what)\(when).",
                               photoIDs: matches.map(\.localIdentifier))

        case .when:
            let newest = matches.sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
            guard let date = newest.first?.creationDate else {
                return PhotoAnswer(text: "I found photos\(what), but they don't have dates.",
                                   photoIDs: newest.map(\.localIdentifier))
            }
            let days = Set(newest.compactMap { $0.creationDate.map { Calendar.current.startOfDay(for: $0) } })
            var text = "The last time was \(longDate(date))."
            if days.count > 1 { text += " You have photos\(what) from \(days.count) different days." }
            return PhotoAnswer(text: text, photoIDs: newest.map(\.localIdentifier),
                               places: await placeNamer.places(for: newest.prefix(20).compactMap(\.location)))

        case .whereWasI:
            let dated = matches.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
            let places = await placeNamer.places(for: dated.compactMap(\.location))
            let ids = dated.map(\.localIdentifier)
            let lead = when.isEmpty ? "In your photos\(what)" : when.trimmingCharacters(in: .whitespaces).capitalizedFirst
            guard !places.isEmpty else {
                return PhotoAnswer(text: "\(lead), you took \(count) \(plural("photo", count)), but none of them have a location.", photoIDs: ids)
            }
            // Several spots in one city read as one place: "San Francisco (4)"
            var order: [String] = []
            var counts: [String: Int] = [:]
            for p in places {
                let name = p.name ?? "an unnamed spot"
                if counts[name] == nil { order.append(name) }
                counts[name, default: 0] += p.photoCount
            }
            let names = order.map { order.count > 1 ? "\($0) (\(counts[$0]!))" : $0 }
            return PhotoAnswer(text: "\(lead), you were in \(list(names)).", photoIDs: ids, places: places)

        case .show:
            let ids = hasSubject ? matches.map(\.localIdentifier)
                : matches.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }.map(\.localIdentifier)
            let places = query.range != nil ? await placeNamer.places(for: matches.compactMap(\.location)) : []
            return PhotoAnswer(text: "Here \(count == 1 ? "is" : "are") \(count) \(plural("photo", count))\(what)\(when).",
                               photoIDs: ids, places: places)
        }
    }

    // MARK: lookup

    private func fetchAssets(in range: DateInterval?) -> [PHAsset] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        if let range {
            options.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate < %@",
                                            range.start as NSDate, range.end as NSDate)
        }
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var out: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in out.append(asset) }
        return out
    }

    /// Photo IDs that match the subject, best first.
    private func rank(_ subject: String, among ids: Set<String>?) async -> [String] {
        let encoder = textEncoder
        let store = embeddingStore
        return await Task.detached(priority: .userInitiated) {
            guard let vector = try? encoder.embed(query: "a photo of \(subject)"),
                  var candidates = try? store.allEmbeddings() else { return [] }
            if let ids { candidates = candidates.filter { ids.contains($0.id) } }
            let ranked = SimilaritySearch.topMatches(query: vector, candidates: candidates, limit: candidates.count)
            guard let best = ranked.first?.score else { return [] }
            let cutoff = max(PhotoAssistant.minimumScore, best - PhotoAssistant.scoreWindow)
            return ranked.filter { $0.score >= cutoff }.prefix(60).map(\.localIdentifier)
        }.value
    }

    // MARK: wording

    private func phrase(for label: String) -> String {
        if ["today", "yesterday"].contains(label) || label.hasPrefix("this ") || label.hasPrefix("last ") { return label }
        if label.contains(",") { return "on \(label)" }     // a day: "Monday, Dec 1"
        return "in \(label)"                                // a month or year
    }

    private func longDate(_ d: Date) -> String {
        let sameYear = Calendar.current.isDate(d, equalTo: .now, toGranularity: .year)
        return d.formatted(.dateTime.weekday(.wide).month(.wide).day().year(sameYear ? .omitted : .defaultDigits))
    }

    private func plural(_ word: String, _ n: Int) -> String { n == 1 ? word : word + "s" }

    private func list(_ items: [String]) -> String {
        switch items.count {
        case 0: ""
        case 1: items[0]
        case 2: "\(items[0]) and \(items[1])"
        default: items.dropLast().joined(separator: ", ") + ", and " + items.last!
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
