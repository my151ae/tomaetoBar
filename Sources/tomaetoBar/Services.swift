import Foundation
@preconcurrency import UserNotifications
#if canImport(AppKit)
import AppKit
#if canImport(ApplicationServices)
import ApplicationServices
#endif
#endif
#if canImport(IOKit)
import IOKit.pwr_mgt
import IOKit.hidsystem
#endif
import OSLog

@MainActor
protocol PhaseNotifying {
    func requestAuthorizationIfNeeded()
    func notifyPhaseCompleted(_ phase: RunningPhase)
}

@MainActor
protocol MediaKeyToggling {
    func togglePlayPauseIfPossible()
}

@MainActor
protocol SleepAssertionControlling {
    func beginIfNeeded()
    func endIfNeeded()
}

@MainActor
protocol CountdownSoundPlaying {
    func playCountdownTick()
    func playFocusStartCue()
    func playShortBreakStartCue()
    func playLongBreakStartCue()
}

@MainActor
final class NotificationService: ObservableObject, PhaseNotifying {
    private let centerProvider: () -> UNUserNotificationCenter?
    private let logger = Logger(subsystem: "tomaetoBar", category: "notifications")

    init(centerProvider: @escaping () -> UNUserNotificationCenter? = {
        // UNUserNotificationCenter.current() can crash when no app bundle proxy is available.
        guard Bundle.main.bundleURL.pathExtension == "app" else { return nil }
        return UNUserNotificationCenter.current()
    }) {
        self.centerProvider = centerProvider
    }

    func requestAuthorizationIfNeeded() {
        guard let center = centerProvider() else {
            logger.info("Notification center unavailable outside app bundle. Notifications disabled.")
            return
        }
        let logger = self.logger

        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }

            center.requestAuthorization(options: [.alert, .sound]) { granted, error in
                if let error {
                    logger.error("Notification authorization error: \(error.localizedDescription, privacy: .public)")
                    return
                }
                logger.info("Notification authorization granted: \(granted)")
            }
        }
    }

    func notifyPhaseCompleted(_ phase: RunningPhase) {
        guard let center = centerProvider() else { return }

        let content = UNMutableNotificationContent()
        content.title = "tomaetoBar"
        content.body = message(for: phase)
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )

        center.add(request) { [logger] error in
            if let error {
                logger.error("Notification scheduling failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func message(for phase: RunningPhase) -> String {
        switch phase {
        case .ready:
            return "準備が完了しました。作業を開始します。"
        case .focus:
            return "作業セッションが終了しました。休憩に入ります。"
        case .shortBreak, .longBreak:
            return "休憩が終了しました。作業に戻ります。"
        }
    }
}

@MainActor
final class MediaKeyService: ObservableObject, MediaKeyToggling {
    private let logger = Logger(subsystem: "tomaetoBar", category: "media-key")

    func togglePlayPauseIfPossible() {
        #if canImport(AppKit)
        logger.notice("Media key toggle requested")
        #if canImport(ApplicationServices)
        if !AXIsProcessTrusted() {
            logger.error("Accessibility permission is not granted. Media key may be ignored by macOS.")
        }
        #endif
        let key = Int32(NX_KEYTYPE_PLAY)
        postMediaKey(key: key, keyDown: true)
        postMediaKey(key: key, keyDown: false)
        logger.notice("Media key toggle sent")
        #else
        logger.info("Media key toggle is unavailable on this platform.")
        #endif
    }

    #if canImport(AppKit)
    private func postMediaKey(key: Int32, keyDown: Bool) {
        let keyFlags: Int32 = keyDown ? 0xA : 0xB
        let data1 = Int((key << 16) | (keyFlags << 8))

        guard let event = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: 0xA00),
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8,
            data1: data1,
            data2: -1
        ) else {
            logger.error("Failed to build media key NSEvent")
            return
        }

        guard let cgEvent = event.cgEvent else {
            logger.error("Failed to convert media key event to CGEvent")
            return
        }

        cgEvent.post(tap: CGEventTapLocation.cgSessionEventTap)
        logger.debug("Media key event posted to session tap. keyDown=\(keyDown, privacy: .public)")
    }
    #endif
}

@MainActor
final class SleepAssertionController: ObservableObject, SleepAssertionControlling {
    private let logger = Logger(subsystem: "tomaetoBar", category: "sleep-assertion")
    #if canImport(IOKit)
    private var assertionID: IOPMAssertionID = 0
    #endif

    func beginIfNeeded() {
        #if canImport(IOKit)
        guard assertionID == 0 else { return }

        let reason = "Pomodoro timer running" as CFString
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypeNoDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &assertionID
        )

        guard result == kIOReturnSuccess else {
            logger.error("Failed to create power assertion. IOReturn: \(result)")
            assertionID = 0
            return
        }
        #else
        logger.info("Sleep assertion is unavailable on this platform.")
        #endif
    }

    func endIfNeeded() {
        #if canImport(IOKit)
        guard assertionID != 0 else { return }
        let result = IOPMAssertionRelease(assertionID)
        if result != kIOReturnSuccess {
            logger.error("Failed to release power assertion. IOReturn: \(result)")
        }
        assertionID = 0
        #endif
    }

    #if canImport(IOKit)
    deinit {
        if assertionID != 0 {
            IOPMAssertionRelease(assertionID)
        }
    }
    #endif
}

@MainActor
final class CountdownSoundService: ObservableObject, CountdownSoundPlaying {
    private let logger = Logger(subsystem: "tomaetoBar", category: "countdown-sound")
    #if canImport(AppKit)
    private let countdownPlayer = SoundPlayer(soundName: "Ping")
    private let focusStartPlayer = SoundPlayer(soundName: "Glass")
    private let shortBreakStartPlayer = SoundPlayer(soundName: "Ping")
    private let longBreakStartPlayer = SoundPlayer(soundName: "Hero")
    #endif

    func playCountdownTick() {
        #if canImport(AppKit)
        if !countdownPlayer.play() {
            NSSound.beep()
        }
        #else
        logger.info("Countdown sound is unavailable on this platform.")
        #endif
    }

    func playFocusStartCue() {
        #if canImport(AppKit)
        if !focusStartPlayer.play() {
            NSSound.beep()
        }
        #endif
    }

    func playShortBreakStartCue() {
        #if canImport(AppKit)
        if !shortBreakStartPlayer.play() {
            NSSound.beep()
        }
        #endif
    }

    func playLongBreakStartCue() {
        #if canImport(AppKit)
        if !longBreakStartPlayer.play() {
            NSSound.beep()
        }
        #endif
    }
}

#if canImport(AppKit)
@MainActor
private final class SoundPlayer {
    private let sound: NSSound?

    init(soundName: String) {
        if let loaded = NSSound(named: NSSound.Name(soundName)) {
            loaded.volume = 1.0
            self.sound = loaded
        } else {
            self.sound = nil
        }
    }

    @discardableResult
    func play() -> Bool {
        guard let sound else { return false }
        sound.stop()
        return sound.play()
    }
}
#endif
