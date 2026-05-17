import SwiftUI
import Combine

#if canImport(AppKit)
import AppKit

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var cancellables: Set<AnyCancellable> = []

    func configure(
        engine: PomodoroEngine,
        settingsStore: SettingsStore,
        overlayController: BreakOverlayWindowController,
        settingsWindowController: SettingsWindowController
    ) {
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover)
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.title = engine.menuBarTitle
        }

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentSize = NSSize(width: 300, height: 410)
        popover.contentViewController = NSHostingController(
            rootView: StatusMenuView(
                engine: engine,
                settingsStore: settingsStore,
                overlayController: overlayController,
                settingsWindowController: settingsWindowController
            )
        )

        engine.objectWillChange
            .sink { [weak self, weak engine] _ in
                DispatchQueue.main.async {
                    guard let self, let engine else { return }
                    self.statusItem.button?.title = engine.menuBarTitle
                }
            }
            .store(in: &cancellables)
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }

        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
}

private struct StatusMenuView: View {
    @ObservedObject var engine: PomodoroEngine
    @ObservedObject var settingsStore: SettingsStore
    let overlayController: BreakOverlayWindowController
    let settingsWindowController: SettingsWindowController

    @State private var lastObservedOverlayPresentationID: Int = 0

    var body: some View {
        MenuContentView(
            engineState: engine.engineState,
            remainingSec: engine.remainingSec,
            cycleRoundText: engine.cycleRoundText,
            currentPhaseDurationSec: engine.currentPhaseDurationSec,
            currentFocusIndex: engine.currentFocusIndex,
            settings: settingsStore.settings,
            onStart: { engine.start() },
            onPause: {
                engine.pause()
                if case .paused(.focus) = engine.engineState {
                    overlayController.present(engine: engine, settingsStore: settingsStore)
                }
            },
            onResume: { engine.resume() },
            onSkip: { engine.skip() },
            onBackwardOneMinute: { engine.adjustRemaining(by: 1 * 60) },
            onForwardOneMinute: { engine.adjustRemaining(by: -1 * 60) },
            onForwardFiveMinutes: { engine.adjustRemaining(by: -5 * 60) },
            onBackwardFiveMinutes: { engine.adjustRemaining(by: 5 * 60) },
            onShowModal: { overlayController.present(engine: engine, settingsStore: settingsStore) },
            onReset: { engine.reset() },
            openSettings: {
                settingsWindowController.show(settingsStore: settingsStore)
            }
        )
        .onReceive(engine.$overlayPresentationID) { id in
            guard id > lastObservedOverlayPresentationID else { return }
            lastObservedOverlayPresentationID = id
            overlayController.present(engine: engine, settingsStore: settingsStore)
        }
        .onChange(of: engine.engineState) { newValue in
            switch newValue {
            case .idle, .running(.focus):
                overlayController.dismiss()
            case .paused(.focus), .running(.ready), .paused(.ready), .running(.shortBreak), .running(.longBreak), .paused(.shortBreak), .paused(.longBreak):
                break
            }
        }
    }
}
#endif
