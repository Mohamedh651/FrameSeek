import Foundation
import CoreLocation
import MapKit

/// A spot on the map where photos were taken.
struct PhotoPlace: Identifiable, Hashable {
    let id = UUID()
    let coordinate: CLLocationCoordinate2D
    var name: String?
    let photoCount: Int

    static func == (a: PhotoPlace, b: PhotoPlace) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Groups photo locations into places and names them ("Newark, DE").
/// Naming uses Apple's geocoder, which sends the coordinates (never the photos) to Apple.
@MainActor
final class PlaceNamer {
    private var cache: [String: String] = [:]

    /// Groups locations about 1 km apart, biggest groups first.
    func places(for locations: [CLLocation], limit: Int = 5) async -> [PhotoPlace] {
        var groups: [String: [CLLocation]] = [:]
        for loc in locations {
            let key = String(format: "%.2f,%.2f", loc.coordinate.latitude, loc.coordinate.longitude)
            groups[key, default: []].append(loc)
        }
        var places: [PhotoPlace] = []
        for (key, locs) in groups.sorted(by: { $0.value.count > $1.value.count }).prefix(limit) {
            let lat = locs.map(\.coordinate.latitude).reduce(0, +) / Double(locs.count)
            let lon = locs.map(\.coordinate.longitude).reduce(0, +) / Double(locs.count)
            let center = CLLocation(latitude: lat, longitude: lon)
            let name = await name(for: center, key: key)
            places.append(PhotoPlace(coordinate: center.coordinate, name: name, photoCount: locs.count))
        }
        return places
    }

    private func name(for location: CLLocation, key: String) async -> String? {
        if let cached = cache[key] { return cached }
        guard let request = MKReverseGeocodingRequest(location: location),
              let item = try? await request.mapItems.first else { return nil }
        let name = item.addressRepresentations?.cityWithContext ?? item.name
        cache[key] = name
        return name
    }
}
