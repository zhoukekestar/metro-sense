import Foundation
import SwiftData

enum AppModelContainer {
    static func make(inMemory: Bool = false) -> ModelContainer {
        let schema = Schema([
            CommutePattern.self,
            StationModel.self,
            MotionSample.self,
            TripRecord.self,
            LocationSample.self,
            VisitRecord.self,
            AltitudeSample.self,
            ActivitySample.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // SwiftData container creation only fails for irrecoverable schema
            // mismatches — there's nothing the user can do at runtime.
            fatalError("Failed to create SwiftData ModelContainer: \(error)")
        }
    }
}
