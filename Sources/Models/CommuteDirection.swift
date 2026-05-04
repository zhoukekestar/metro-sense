import Foundation

/// Direction of a commute. Hoisted to module scope so SwiftData @Model classes
/// can reference it as a stored String without nested-enum ambiguity.
enum CommuteDirection: String, Codable, CaseIterable {
    case morning  // home → work
    case evening  // work → home
}
