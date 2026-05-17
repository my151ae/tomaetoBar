import Foundation
import Combine

@MainActor
final class SettingsStore: ObservableObject {
    @Published private(set) var settings: PomodoroSettings

    private let defaults: UserDefaults

    private enum Key {
        static let readySec = "settings.readySec"
        static let focusSec = "settings.focusSec"
        static let shortBreakSec = "settings.shortBreakSec"
        static let longBreakSec = "settings.longBreakSec"
        static let longBreakInterval = "settings.longBreakInterval"
        static let workoutImageSeries = "settings.workoutImageSeries"
        static let randomizeWorkoutImageSeries = "settings.randomizeWorkoutImageSeries"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let loaded = PomodoroSettings(
            readySec: defaults.object(forKey: Key.readySec) as? Int ?? PomodoroSettings.default.readySec,
            focusSec: defaults.object(forKey: Key.focusSec) as? Int ?? PomodoroSettings.default.focusSec,
            shortBreakSec: defaults.object(forKey: Key.shortBreakSec) as? Int ?? PomodoroSettings.default.shortBreakSec,
            longBreakSec: defaults.object(forKey: Key.longBreakSec) as? Int ?? PomodoroSettings.default.longBreakSec,
            longBreakInterval: defaults.object(forKey: Key.longBreakInterval) as? Int ?? PomodoroSettings.default.longBreakInterval,
            workoutImageSeries: Self.loadWorkoutImageSeries(from: defaults),
            randomizeWorkoutImageSeries: defaults.object(forKey: Key.randomizeWorkoutImageSeries) as? Bool ?? PomodoroSettings.default.randomizeWorkoutImageSeries
        ).normalized()

        self.settings = loaded
    }

    func update(_ transform: (inout PomodoroSettings) -> Void) {
        var newValue = settings
        transform(&newValue)
        newValue = newValue.normalized()
        settings = newValue
        persist(newValue)
    }

    private func persist(_ settings: PomodoroSettings) {
        defaults.set(settings.readySec, forKey: Key.readySec)
        defaults.set(settings.focusSec, forKey: Key.focusSec)
        defaults.set(settings.shortBreakSec, forKey: Key.shortBreakSec)
        defaults.set(settings.longBreakSec, forKey: Key.longBreakSec)
        defaults.set(settings.longBreakInterval, forKey: Key.longBreakInterval)
        defaults.set(settings.workoutImageSeries.map(\.rawValue), forKey: Key.workoutImageSeries)
        defaults.set(settings.randomizeWorkoutImageSeries, forKey: Key.randomizeWorkoutImageSeries)
    }

    private static func loadWorkoutImageSeries(from defaults: UserDefaults) -> Set<WorkoutImageSeries> {
        guard let rawValues = defaults.object(forKey: Key.workoutImageSeries) as? [String] else {
            return PomodoroSettings.default.workoutImageSeries
        }
        return Set(rawValues.compactMap(WorkoutImageSeries.init(rawValue:)))
    }
}
