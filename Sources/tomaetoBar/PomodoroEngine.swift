import Foundation
import AppKit
import OSLog

@MainActor
final class PomodoroEngine: ObservableObject {
    @Published private(set) var engineState: EngineState = .idle
    @Published private(set) var remainingSec: Int = 0
    @Published private(set) var currentFocusIndex: Int = 1
    @Published private(set) var overlayPresentationID: Int = 0

    private let settingsStore: SettingsStore
    private let notificationService: PhaseNotifying
    private let mediaKeyService: MediaKeyToggling
    private let sleepAssertionController: SleepAssertionControlling
    private let countdownSoundService: CountdownSoundPlaying
    private let nowProvider: () -> Date
    private let logger = Logger(subsystem: "tomaetoBar", category: "engine")

    private var phaseEndAt: Date?
    private var pausedRemainingSec: Int?
    private var ticker: DispatchSourceTimer?
    private var wakeObserver: NSObjectProtocol?
    private var lastCountdownTickPhase: RunningPhase?
    private var lastCountdownTickRemaining: Int?

    init(
        settingsStore: SettingsStore,
        notificationService: PhaseNotifying,
        mediaKeyService: MediaKeyToggling,
        sleepAssertionController: SleepAssertionControlling,
        countdownSoundService: CountdownSoundPlaying,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.settingsStore = settingsStore
        self.notificationService = notificationService
        self.mediaKeyService = mediaKeyService
        self.sleepAssertionController = sleepAssertionController
        self.countdownSoundService = countdownSoundService
        self.nowProvider = nowProvider

        let initialSettings = settingsStore.settings.normalized()
        self.remainingSec = initialSettings.readySec > 0 ? initialSettings.readySec : initialSettings.focusSec

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleWakeEvent()
            }
        }
    }

    var menuBarTitle: String {
        let icon = "🍅"
        let phase = engineState.runningPhase
        let rem = remainingSec.mmss

        switch engineState {
        case .idle:
            let settings = settingsStore.settings.normalized()
            let idleRemaining = settings.readySec > 0 ? settings.readySec : settings.focusSec
            let label = settings.readySec > 0 ? "Ready" : "Focus"
            return "\(icon) \(label) \(idleRemaining.mmss)"
        case .paused(let phase):
            return "\(icon) \(pausedLabel(for: phase)) \(rem)"
        case .running:
            switch phase {
            case .ready:
                return "\(icon) Ready \(rem)"
            case .focus(let index):
                return "\(icon) Work\(index) \(rem)"
            case .shortBreak:
                return "\(icon) Break\(currentFocusIndex) \(rem)"
            case .longBreak:
                return "\(icon) LBreak \(rem)"
            case .none:
                return "\(icon) Ready \(rem)"
            }
        }
    }

    var cycleRoundText: String {
        let interval = settingsStore.settings.normalized().longBreakInterval
        let cycleInRound = ((currentFocusIndex - 1) % interval) + 1
        let round = ((currentFocusIndex - 1) / interval) + 1
        return "Cycle \(cycleInRound)/\(interval) · Round \(round)"
    }

    var currentPhaseDurationSec: Int {
        let settings = settingsStore.settings.normalized()
        switch engineState.runningPhase {
        case .ready:
            return settings.readySec
        case .focus:
            return settings.focusSec
        case .shortBreak:
            return settings.shortBreakSec
        case .longBreak:
            return settings.longBreakSec
        case .none:
            return settings.readySec > 0 ? settings.readySec : settings.focusSec
        }
    }

    private func pausedLabel(for phase: RunningPhase) -> String {
        switch phase {
        case .focus(let index):
            return "Paused\(index)"
        case .shortBreak, .longBreak:
            return "Paused\(currentFocusIndex)"
        case .ready:
            return "Paused"
        }
    }

    func start() {
        guard case .idle = engineState else { return }

        notificationService.requestAuthorizationIfNeeded()
        currentFocusIndex = 1
        lastCountdownTickPhase = nil
        lastCountdownTickRemaining = nil

        let settings = settingsStore.settings.normalized()
        let firstPhase: RunningPhase = settings.readySec > 0 ? .ready : .focus(index: 1)
        transition(to: firstPhase, anchor: nowProvider(), previousPhase: nil)
        updateForCurrentTime(nowProvider())
    }

    func pause() {
        updateForCurrentTime(nowProvider())
        guard case .running(let phase) = engineState else { return }

        let remaining = max(0, calculateRemaining(now: nowProvider()))
        guard remaining > 0 else {
            handlePhaseCompletion(
                phase: phase,
                completionTime: nowProvider(),
                reason: .timedOut,
                recalculateAtCurrentTime: true
            )
            return
        }

        pausedRemainingSec = remaining
        phaseEndAt = nil
        engineState = .paused(phase)
        lastCountdownTickPhase = nil
        lastCountdownTickRemaining = nil

        stopTicker()
        sleepAssertionController.endIfNeeded()
    }

    func resume() {
        guard case .paused(let phase) = engineState else { return }

        let remaining = max(1, pausedRemainingSec ?? remainingSec)
        let now = nowProvider()

        phaseEndAt = now.addingTimeInterval(TimeInterval(remaining))
        pausedRemainingSec = nil
        engineState = .running(phase)
        lastCountdownTickPhase = nil
        lastCountdownTickRemaining = nil
        if case .focus = phase {
            logger.notice("Media toggle requested on resume to focus")
            mediaKeyService.togglePlayPauseIfPossible()
        }

        startTickerIfNeeded()
        sleepAssertionController.beginIfNeeded()
        updateForCurrentTime(now)
    }

    func skip() {
        let now = nowProvider()
        switch engineState {
        case .running(let phase):
            handlePhaseCompletion(
                phase: phase,
                completionTime: now,
                reason: .skipped,
                recalculateAtCurrentTime: true
            )
        case .paused(let phase):
            pausedRemainingSec = nil
            handlePhaseCompletion(
                phase: phase,
                completionTime: now,
                reason: .skipped,
                recalculateAtCurrentTime: true
            )
        case .idle:
            return
        }
    }

    func adjustRemaining(by deltaSec: Int) {
        switch engineState {
        case .running:
            let now = nowProvider()
            let phaseBeforeAdvance = engineState.runningPhase
            advanceCompletedPhases(until: now)
            if phaseBeforeAdvance != engineState.runningPhase {
                updateForCurrentTime(now)
            }
            let current = max(1, calculateRemaining(now: now))
            let adjusted = max(1, current + deltaSec)
            phaseEndAt = now.addingTimeInterval(TimeInterval(adjusted))
            remainingSec = adjusted
            lastCountdownTickPhase = nil
            lastCountdownTickRemaining = nil
            playCountdownTickIfNeeded(remaining: adjusted)
        case .paused:
            let current = max(1, pausedRemainingSec ?? remainingSec)
            let adjusted = max(1, current + deltaSec)
            pausedRemainingSec = adjusted
            remainingSec = adjusted
            lastCountdownTickPhase = nil
            lastCountdownTickRemaining = nil
        case .idle:
            return
        }
    }

    func reset() {
        stopTicker()
        sleepAssertionController.endIfNeeded()

        engineState = .idle
        phaseEndAt = nil
        pausedRemainingSec = nil
        currentFocusIndex = 1
        lastCountdownTickPhase = nil
        lastCountdownTickRemaining = nil

        let settings = settingsStore.settings.normalized()
        remainingSec = settings.readySec > 0 ? settings.readySec : settings.focusSec
    }

    func updateForCurrentTime(_ now: Date) {
        guard case .running = engineState, phaseEndAt != nil else { return }
        advanceCompletedPhases(until: now)
        let nextRemaining = max(0, calculateRemaining(now: now))
        remainingSec = nextRemaining
        playCountdownTickIfNeeded(remaining: nextRemaining)
    }

    private func durationSec(for phase: RunningPhase) -> Int {
        let settings = settingsStore.settings.normalized()
        switch phase {
        case .ready:
            return settings.readySec
        case .focus:
            return settings.focusSec
        case .shortBreak:
            return settings.shortBreakSec
        case .longBreak:
            return settings.longBreakSec
        }
    }

    private func nextPhase(after phase: RunningPhase) -> RunningPhase {
        let settings = settingsStore.settings.normalized()

        switch phase {
        case .ready:
            return .focus(index: 1)
        case .focus(let index):
            if index % settings.longBreakInterval == 0 {
                return .longBreak
            }
            return .shortBreak
        case .shortBreak, .longBreak:
            return .focus(index: currentFocusIndex + 1)
        }
    }

    private func transition(to next: RunningPhase, anchor: Date, previousPhase: RunningPhase?) {
        if case .focus(let index) = next {
            currentFocusIndex = index
        }

        if shouldPresentOverlay(next: next, previous: previousPhase) {
            overlayPresentationID += 1
        }

        if next.isBreak, previousPhase?.isBreak != true {
            logger.notice("Media toggle requested on break start")
            mediaKeyService.togglePlayPauseIfPossible()
        }
        if case .focus = next, previousPhase?.isBreak == true {
            logger.notice("Media toggle requested on break end")
            mediaKeyService.togglePlayPauseIfPossible()
        }

        playPhaseStartCue(next: next)

        let duration = durationSec(for: next)
        engineState = .running(next)
        phaseEndAt = anchor.addingTimeInterval(TimeInterval(duration))
        pausedRemainingSec = nil
        lastCountdownTickPhase = nil
        lastCountdownTickRemaining = nil

        startTickerIfNeeded()
        sleepAssertionController.beginIfNeeded()
    }

    private func playCountdownTickIfNeeded(remaining: Int) {
        guard case .running(let phase) = engineState else { return }
        guard (1...5).contains(remaining) else { return }
        guard lastCountdownTickPhase != phase || lastCountdownTickRemaining != remaining else { return }

        countdownSoundService.playCountdownTick()

        lastCountdownTickPhase = phase
        lastCountdownTickRemaining = remaining
    }

    private func playPhaseStartCue(next: RunningPhase) {
        switch next {
        case .focus:
            countdownSoundService.playFocusStartCue()
        case .shortBreak:
            countdownSoundService.playShortBreakStartCue()
        case .longBreak:
            countdownSoundService.playLongBreakStartCue()
        case .ready:
            break
        }
    }

    private func shouldPresentOverlay(next: RunningPhase, previous: RunningPhase?) -> Bool {
        switch next {
        case .ready:
            return previous == nil
        case .shortBreak, .longBreak:
            return previous?.isBreak != true
        case .focus:
            return false
        }
    }

    private func handlePhaseCompletion(
        phase: RunningPhase,
        completionTime: Date,
        reason: PhaseCompletionReason,
        recalculateAtCurrentTime: Bool
    ) {
        if reason == .timedOut {
            notificationService.notifyPhaseCompleted(phase)
        }

        let next = nextPhase(after: phase)
        transition(to: next, anchor: completionTime, previousPhase: phase)
        if recalculateAtCurrentTime {
            updateForCurrentTime(nowProvider())
        }
    }

    private func advanceCompletedPhases(until now: Date) {
        while case .running(let phase) = engineState,
              let endAt = phaseEndAt,
              now >= endAt {
            handlePhaseCompletion(
                phase: phase,
                completionTime: endAt,
                reason: .timedOut,
                recalculateAtCurrentTime: false
            )
        }
    }

    private func calculateRemaining(now: Date) -> Int {
        guard let phaseEndAt else { return pausedRemainingSec ?? remainingSec }
        return Int(ceil(phaseEndAt.timeIntervalSince(now)))
    }

    private func startTickerIfNeeded() {
        guard ticker == nil else { return }

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(100), leeway: .milliseconds(10))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.updateForCurrentTime(self.nowProvider())
        }
        ticker = timer
        timer.resume()
    }

    private func stopTicker() {
        ticker?.setEventHandler {}
        ticker?.cancel()
        ticker = nil
    }

    private func handleWakeEvent() {
        updateForCurrentTime(nowProvider())
    }
}
