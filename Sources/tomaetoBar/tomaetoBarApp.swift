import SwiftUI

#if os(macOS)
@main
struct tomaetoBarApp: App {
    @StateObject private var settingsStore: SettingsStore
    @StateObject private var notificationService: NotificationService
    @StateObject private var mediaKeyService: MediaKeyService
    @StateObject private var sleepAssertionController: SleepAssertionController
    @StateObject private var countdownSoundService: CountdownSoundService
    @StateObject private var engine: PomodoroEngine

    private let overlayController: BreakOverlayWindowController
    private let settingsWindowController: SettingsWindowController
    private let statusBarController: StatusBarController

    init() {
        let settings = SettingsStore()
        let notifications = NotificationService()
        let mediaKeys = MediaKeyService()
        let sleepController = SleepAssertionController()
        let countdownSound = CountdownSoundService()
        let engine = PomodoroEngine(
            settingsStore: settings,
            notificationService: notifications,
            mediaKeyService: mediaKeys,
            sleepAssertionController: sleepController,
            countdownSoundService: countdownSound
        )
        let overlayController = BreakOverlayWindowController()
        let settingsWindowController = SettingsWindowController()
        let statusBarController = StatusBarController()

        _settingsStore = StateObject(wrappedValue: settings)
        _notificationService = StateObject(wrappedValue: notifications)
        _mediaKeyService = StateObject(wrappedValue: mediaKeys)
        _sleepAssertionController = StateObject(wrappedValue: sleepController)
        _countdownSoundService = StateObject(wrappedValue: countdownSound)
        _engine = StateObject(wrappedValue: engine)

        self.overlayController = overlayController
        self.settingsWindowController = settingsWindowController
        self.statusBarController = statusBarController

        statusBarController.configure(
            engine: engine,
            settingsStore: settings,
            overlayController: overlayController,
            settingsWindowController: settingsWindowController
        )
    }

    var body: some Scene {
        Settings { EmptyView() }
    }
}
#else
@main
struct tomaetoBarApp: App {
    var body: some Scene {
        WindowGroup {
            Text("tomaetoBar supports macOS only.")
                .padding()
        }
    }
}
#endif
