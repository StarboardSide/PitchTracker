import Foundation
import HealthKit

// Keeps the app running with the wrist down so polling and pitch haptics continue.
// watchOS only grants that to apps with an active workout session. There's no
// HKLiveWorkoutBuilder, so nothing is recorded to the Health app.
final class BackgroundSession: NSObject, HKWorkoutSessionDelegate {
    static let shared = BackgroundSession()

    private let healthStore = HKHealthStore()
    private var session: HKWorkoutSession?

    func start() async {
        guard session == nil, HKHealthStore.isHealthDataAvailable() else { return }
        do {
            // Starting a workout session requires permission to share workouts
            try await healthStore.requestAuthorization(toShare: [HKObjectType.workoutType()], read: [])

            let config = HKWorkoutConfiguration()
            config.activityType = .other
            config.locationType = .indoor

            let newSession = try HKWorkoutSession(healthStore: healthStore, configuration: config)
            newSession.delegate = self
            session = newSession
            newSession.startActivity(with: Date())
        } catch {
            // Permission declined or session refused: the tracker still works while the wrist is up
            session = nil
        }
    }

    func stop() {
        session?.end()
        session = nil
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession,
                                    didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState,
                                    date: Date) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in BackgroundSession.shared.session = nil }
    }
}
