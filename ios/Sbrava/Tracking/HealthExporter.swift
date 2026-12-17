import Foundation
import HealthKit
import CoreLocation

/// Writes finished activities to Apple Health: workout + GPS route + distance + energy + heart rate.
@MainActor
final class HealthExporter {
    static let shared = HealthExporter()
    private let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private var shareTypes: Set<HKSampleType> {
        [HKObjectType.workoutType(), HKSeriesType.workoutRoute(),
         HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling),
         HKQuantityType(.activeEnergyBurned), HKQuantityType(.heartRate)]
    }

    func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: shareTypes, read: [HKQuantityType(.bodyMass)])
            return true
        } catch { return false }
    }

    func export(_ a: Activity) async {
        guard isAvailable, TrackingSettings.shared.healthExport, a.notes != DemoData.tag else { return }
        guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return }

        let config = HKWorkoutConfiguration()
        config.activityType = switch a.sport {
        case .run: .running
        case .walk: .walking
        case .hike: .hiking
        case .ride: .cycling
        }
        config.locationType = .outdoor

        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        let track = a.track
        do {
            try await builder.beginCollection(at: a.startDate)

            let distType = HKQuantityType(a.sport == .ride ? .distanceCycling : .distanceWalkingRunning)
            var samples: [HKSample] = [
                HKQuantitySample(type: distType, quantity: .init(unit: .meter(), doubleValue: a.distance), start: a.startDate, end: a.endDate),
                HKQuantitySample(type: HKQuantityType(.activeEnergyBurned),
                                 quantity: .init(unit: .kilocalorie(), doubleValue: a.estimatedCalories),
                                 start: a.startDate, end: a.endDate),
            ]
            // Heart rate: one sample per ~5 s keeps Health responsive.
            var lastHR: TimeInterval = 0
            for p in track {
                guard let hr = p.hr, p.t - lastHR >= 5 else { continue }
                lastHR = p.t
                samples.append(HKQuantitySample(type: HKQuantityType(.heartRate),
                                                quantity: .init(unit: .count().unitDivided(by: .minute()), doubleValue: Double(hr)),
                                                start: p.date, end: p.date))
            }
            try await builder.addSamples(samples)
            try await builder.endCollection(at: a.endDate)
            guard let workout = try await builder.finishWorkout() else { return }

            if track.count > 1 {
                let route = HKWorkoutRouteBuilder(healthStore: store, device: .local())
                let locs = track.map {
                    CLLocation(coordinate: $0.coordinate, altitude: $0.alt, horizontalAccuracy: $0.hAcc,
                               verticalAccuracy: 5, course: -1, speed: $0.speed, timestamp: $0.date)
                }
                for chunk in stride(from: 0, to: locs.count, by: 500) {
                    try await route.insertRouteData(Array(locs[chunk..<min(chunk + 500, locs.count)]))
                }
                try await route.finishRoute(with: workout, metadata: nil)
            }
        } catch {
            // Health refusing a write is not fatal for the activity itself.
        }
    }
}
