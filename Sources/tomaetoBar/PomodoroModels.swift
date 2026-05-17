import Foundation

struct PomodoroSettings: Equatable {
    var readySec: Int
    var focusSec: Int
    var shortBreakSec: Int
    var longBreakSec: Int
    var longBreakInterval: Int
    var workoutImageSeries: Set<WorkoutImageSeries>
    var randomizeWorkoutImageSeries: Bool

    static let `default` = PomodoroSettings(
        readySec: 10,
        focusSec: 25 * 60,
        shortBreakSec: 5 * 60,
        longBreakSec: 20 * 60,
        longBreakInterval: 4,
        workoutImageSeries: [.classic],
        randomizeWorkoutImageSeries: false
    )

    func normalized() -> PomodoroSettings {
        let selectedSeries = workoutImageSeries.isEmpty ? PomodoroSettings.default.workoutImageSeries : workoutImageSeries
        return PomodoroSettings(
            readySec: max(0, readySec),
            focusSec: max(1, focusSec),
            shortBreakSec: max(1, shortBreakSec),
            longBreakSec: max(1, longBreakSec),
            longBreakInterval: max(1, longBreakInterval),
            workoutImageSeries: selectedSeries,
            randomizeWorkoutImageSeries: randomizeWorkoutImageSeries
        )
    }
}

enum WorkoutImageSeries: String, CaseIterable, Identifiable, Equatable {
    case classic
    case nobra
    case biki

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic:
            return "Classic"
        case .nobra:
            return "Nobra"
        case .biki:
            return "Bikini"
        }
    }

    func resourceName(for index: Int) -> String {
        switch self {
        case .classic:
            return String(format: "%02d", index)
        case .nobra:
            return String(format: "n%02d", index)
        case .biki:
            return String(format: "b%02d", index)
        }
    }

    var resourceExtension: String {
        switch self {
        case .classic:
            return "jpeg"
        case .nobra, .biki:
            return "png"
        }
    }

    var resourceSubdirectory: String? {
        switch self {
        case .classic:
            return "ShoulderWorkout/Classic"
        case .nobra:
            return "ShoulderWorkout/Nobra"
        case .biki:
            return "ShoulderWorkout/Bikini"
        }
    }
}

struct WorkoutImageSelection: Equatable {
    let series: WorkoutImageSeries
    let imageIndex: Int

    static func current(
        settings: PomodoroSettings,
        currentPhaseDurationSec: Int,
        remainingSec: Int,
        cycleSec: Int,
        breakSequenceIndex: Int
    ) -> WorkoutImageSelection {
        let elapsed = max(0, currentPhaseDurationSec - remainingSec)
        let cycleIndex = elapsed / cycleSec
        let imageIndex = cycleIndex % 4 + 1
        let selectedSeries = WorkoutImageSeries.allCases.filter { settings.workoutImageSeries.contains($0) }
        let availableSeries = selectedSeries.isEmpty ? [.classic] : selectedSeries
        let seriesIndex: Int
        let seriesSeed = max(0, breakSequenceIndex)

        if settings.randomizeWorkoutImageSeries {
            seriesIndex = stableRandomIndex(seed: seriesSeed, count: availableSeries.count)
        } else {
            seriesIndex = seriesSeed % availableSeries.count
        }

        return WorkoutImageSelection(series: availableSeries[seriesIndex], imageIndex: imageIndex)
    }

    private static func stableRandomIndex(seed: Int, count: Int) -> Int {
        guard count > 1 else { return 0 }
        var value = UInt64(bitPattern: Int64(seed + 1))
        value &*= 0x9E3779B97F4A7C15
        value ^= value >> 30
        value &*= 0xBF58476D1CE4E5B9
        value ^= value >> 27
        value &*= 0x94D049BB133111EB
        value ^= value >> 31
        return Int(value % UInt64(count))
    }
}

enum RunningPhase: Equatable {
    case ready
    case focus(index: Int)
    case shortBreak
    case longBreak

    var isBreak: Bool {
        switch self {
        case .shortBreak, .longBreak:
            return true
        case .ready, .focus:
            return false
        }
    }
}

enum EngineState: Equatable {
    case idle
    case running(RunningPhase)
    case paused(RunningPhase)

    var runningPhase: RunningPhase? {
        switch self {
        case .running(let phase), .paused(let phase):
            return phase
        case .idle:
            return nil
        }
    }

    var isPaused: Bool {
        if case .paused = self {
            return true
        }
        return false
    }
}

enum PhaseCompletionReason {
    case timedOut
    case skipped
}

extension Int {
    var mmss: String {
        let clamped = Swift.max(0, self)
        let minutes = clamped / 60
        let seconds = clamped % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
