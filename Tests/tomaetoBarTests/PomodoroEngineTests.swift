import XCTest
@testable import tomaetoBar

@MainActor
final class PomodoroEngineTests: XCTestCase {
    func testStartUsesReadyWhenReadySecondsIsPositive() {
        let context = makeContext(ready: 3, focus: 10, shortBreak: 4, longBreak: 8, interval: 2)
        context.engine.start()

        XCTAssertEqual(context.engine.engineState, .running(.ready))
        XCTAssertEqual(context.engine.remainingSec, 3)
    }

    func testStartSkipsReadyWhenReadySecondsIsZero() {
        let context = makeContext(ready: 0, focus: 10, shortBreak: 4, longBreak: 8, interval: 2)
        context.engine.start()

        XCTAssertEqual(context.engine.engineState, .running(.focus(index: 1)))
        XCTAssertEqual(context.engine.currentFocusIndex, 1)
    }

    func testLongBreakCountsOnlyFocusSessions() {
        let context = makeContext(ready: 1, focus: 2, shortBreak: 1, longBreak: 3, interval: 2)
        context.engine.start()

        context.now = context.now.addingTimeInterval(1)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.engine.engineState, .running(.focus(index: 1)))

        context.now = context.now.addingTimeInterval(2)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.engine.engineState, .running(.shortBreak))

        context.now = context.now.addingTimeInterval(1)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.engine.engineState, .running(.focus(index: 2)))

        context.now = context.now.addingTimeInterval(2)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.engine.engineState, .running(.longBreak))
    }

    func testPauseResumeAndSkipFromPaused() {
        let context = makeContext(ready: 0, focus: 10, shortBreak: 5, longBreak: 9, interval: 3)
        context.engine.start()
        XCTAssertEqual(context.engine.engineState, .running(.focus(index: 1)))

        context.now = context.now.addingTimeInterval(4)
        context.engine.updateForCurrentTime(context.now)
        context.engine.pause()

        guard case .paused(.focus(index: 1)) = context.engine.engineState else {
            XCTFail("Engine should stay on paused focus")
            return
        }

        let remainingAtPause = context.engine.remainingSec
        context.now = context.now.addingTimeInterval(100)
        context.engine.resume()
        XCTAssertEqual(context.engine.engineState, .running(.focus(index: 1)))
        XCTAssertLessThanOrEqual(context.engine.remainingSec, remainingAtPause)

        context.engine.pause()
        context.engine.skip()
        XCTAssertEqual(context.engine.engineState, .running(.shortBreak))
    }

    func testAbsoluteTimeJumpAdvancesAndRecalculatesRemaining() {
        let context = makeContext(ready: 0, focus: 5, shortBreak: 5, longBreak: 5, interval: 4)
        context.engine.start()

        context.now = context.now.addingTimeInterval(2)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.engine.engineState, .running(.focus(index: 1)))
        XCTAssertEqual(context.engine.remainingSec, 3)

        context.now = context.now.addingTimeInterval(4)
        context.engine.updateForCurrentTime(context.now)

        XCTAssertEqual(context.engine.engineState, .running(.shortBreak))
        XCTAssertEqual(context.engine.remainingSec, 4)
    }

    func testMenuBarTitleShowsIndexedWorkAndBreakLabels() {
        let context = makeContext(ready: 0, focus: 25 * 60, shortBreak: 5 * 60, longBreak: 20 * 60, interval: 4)
        context.engine.start()
        XCTAssertEqual(context.engine.menuBarTitle, "🍅 Work1 25:00")

        context.now = context.now.addingTimeInterval(TimeInterval(25 * 60))
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.engine.menuBarTitle, "🍅 Break1 05:00")
    }

    func testMenuBarTitleShowsPausedAndLongBreakLabels() {
        let context = makeContext(ready: 0, focus: 25 * 60, shortBreak: 5 * 60, longBreak: 20 * 60, interval: 2)
        context.engine.start()

        context.now = context.now.addingTimeInterval(TimeInterval(25 * 60 + 5 * 60 + 1_200))
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.engine.menuBarTitle, "🍅 Work2 05:00")

        context.engine.pause()
        XCTAssertEqual(context.engine.menuBarTitle, "🍅 Paused2 05:00")

        context.now = context.now.addingTimeInterval(TimeInterval(5 * 60))
        context.engine.skip()
        XCTAssertEqual(context.engine.menuBarTitle, "🍅 LBreak 20:00")
    }

    func testCountdownSoundPlaysFromFiveToOneSeconds() {
        let context = makeContext(ready: 0, focus: 10, shortBreak: 5, longBreak: 20, interval: 4)
        context.engine.start()

        context.now = context.now.addingTimeInterval(5)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.sound.playCount, 1)

        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.sound.playCount, 1)

        context.now = context.now.addingTimeInterval(1)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.sound.playCount, 2)

        context.now = context.now.addingTimeInterval(1)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.sound.playCount, 3)

        context.now = context.now.addingTimeInterval(1)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.sound.playCount, 4)

        context.now = context.now.addingTimeInterval(1)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.sound.playCount, 5)
    }

    func testCycleRoundTextProgression() {
        let context = makeContext(ready: 0, focus: 1, shortBreak: 1, longBreak: 1, interval: 2)
        context.engine.start()
        XCTAssertEqual(context.engine.cycleRoundText, "Cycle 1/2 · Round 1")

        context.now = context.now.addingTimeInterval(1)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.engine.cycleRoundText, "Cycle 1/2 · Round 1")

        context.now = context.now.addingTimeInterval(1)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.engine.cycleRoundText, "Cycle 2/2 · Round 1")

        context.now = context.now.addingTimeInterval(1)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.engine.cycleRoundText, "Cycle 2/2 · Round 1")

        context.now = context.now.addingTimeInterval(1)
        context.engine.updateForCurrentTime(context.now)
        XCTAssertEqual(context.engine.cycleRoundText, "Cycle 1/2 · Round 2")
    }

    func testAdjustRemainingByFiveMinutesForRunningAndPaused() {
        let context = makeContext(ready: 0, focus: 10 * 60, shortBreak: 5 * 60, longBreak: 20 * 60, interval: 4)
        context.engine.start()
        XCTAssertEqual(context.engine.remainingSec, 10 * 60)

        context.engine.adjustRemaining(by: -5 * 60)
        XCTAssertEqual(context.engine.remainingSec, 5 * 60)

        context.engine.adjustRemaining(by: 5 * 60)
        XCTAssertEqual(context.engine.remainingSec, 10 * 60)

        context.engine.pause()
        context.engine.adjustRemaining(by: -15 * 60)
        XCTAssertEqual(context.engine.remainingSec, 1)

        context.engine.adjustRemaining(by: 5 * 60)
        XCTAssertEqual(context.engine.remainingSec, 301)
    }
}

@MainActor
private func makeContext(
    ready: Int,
    focus: Int,
    shortBreak: Int,
    longBreak: Int,
    interval: Int
) -> EngineContext {
    let suiteName = "tomaetoBar-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)

    let settingsStore = SettingsStore(defaults: defaults)
    settingsStore.update {
        $0.readySec = ready
        $0.focusSec = focus
        $0.shortBreakSec = shortBreak
        $0.longBreakSec = longBreak
        $0.longBreakInterval = interval
    }

    let notifier = NotifierMock()
    let media = MediaKeyMock()
    let sleep = SleepMock()
    let sound = SoundMock()

    let box = DateBox(now: Date(timeIntervalSince1970: 1_700_000_000))

    let engine = PomodoroEngine(
        settingsStore: settingsStore,
        notificationService: notifier,
        mediaKeyService: media,
        sleepAssertionController: sleep,
        countdownSoundService: sound,
        nowProvider: { box.now }
    )

    return EngineContext(
        nowBox: box,
        engine: engine,
        sound: sound,
        defaults: defaults,
        suiteName: suiteName
    )
}

@MainActor
private final class EngineContext {
    let nowBox: DateBox
    let engine: PomodoroEngine
    let sound: SoundMock
    let defaults: UserDefaults
    let suiteName: String

    var now: Date {
        get { nowBox.now }
        set { nowBox.now = newValue }
    }

    init(
        nowBox: DateBox,
        engine: PomodoroEngine,
        sound: SoundMock,
        defaults: UserDefaults,
        suiteName: String
    ) {
        self.nowBox = nowBox
        self.engine = engine
        self.sound = sound
        self.defaults = defaults
        self.suiteName = suiteName
    }
}

@MainActor
private final class DateBox {
    var now: Date

    init(now: Date) {
        self.now = now
    }
}

@MainActor
private final class NotifierMock: PhaseNotifying {
    func requestAuthorizationIfNeeded() {}
    func notifyPhaseCompleted(_ phase: RunningPhase) {}
}

@MainActor
private final class MediaKeyMock: MediaKeyToggling {
    func togglePlayPauseIfPossible() {}
}

@MainActor
private final class SleepMock: SleepAssertionControlling {
    func beginIfNeeded() {}
    func endIfNeeded() {}
}

@MainActor
private final class SoundMock: CountdownSoundPlaying {
    private(set) var playCount: Int = 0

    func playCountdownTick() {
        playCount += 1
    }

    func playFocusStartCue() {}
    func playShortBreakStartCue() {}
    func playLongBreakStartCue() {}
}
