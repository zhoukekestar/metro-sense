import Foundation
import SwiftData

/// A single subway station. Loaded from the per-city GeoJSON bundled with
/// the app (plan.md §5.2). The `id` is a stable composite (line + name) so
/// that GeoJSON refreshes don't break references in `CommutePattern`.
@Model
final class StationModel {
    var id: String
    var name: String
    var line: String
    var latitude: Double
    var longitude: Double
    var city: String

    init(id: String, name: String, line: String, latitude: Double, longitude: Double, city: String) {
        self.id = id
        self.name = name
        self.line = line
        self.latitude = latitude
        self.longitude = longitude
        self.city = city
    }
}
