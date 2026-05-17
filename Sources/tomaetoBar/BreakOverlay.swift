import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

#if canImport(AppKit)
@MainActor
final class BreakOverlayWindowController: NSObject {
    private weak var window: NSWindow?
    private var closeDelegate: OverlayWindowDelegate?

    func present(engine: PomodoroEngine, settingsStore: SettingsStore) {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let contentView = BreakOverlayView(engine: engine, settingsStore: settingsStore) { [weak self] in
            self?.dismiss()
        }

        let hosting = NSHostingController(rootView: contentView)
        let newWindow = NSWindow(contentViewController: hosting)
        newWindow.title = "Session Overlay"
        newWindow.styleMask = [.titled, .closable, .fullSizeContentView]
        newWindow.titleVisibility = .hidden
        newWindow.titlebarAppearsTransparent = true
        newWindow.isMovableByWindowBackground = true
        newWindow.backgroundColor = .clear
        newWindow.isOpaque = false
        newWindow.isReleasedWhenClosed = false
        newWindow.level = .floating
        if let screen = NSScreen.main {
            newWindow.setFrame(
                screen.visibleFrame.insetBy(dx: 48, dy: 42),
                display: false
            )
        } else {
            newWindow.setContentSize(NSSize(width: 1180, height: 760))
        }
        newWindow.center()

        let delegate = OverlayWindowDelegate { [weak self] in
            self?.dismiss()
        }

        newWindow.delegate = delegate
        self.closeDelegate = delegate
        self.window = newWindow

        newWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func dismiss() {
        window?.orderOut(nil)
    }
}

private final class OverlayWindowDelegate: NSObject, NSWindowDelegate {
    let onCloseRequested: () -> Void

    init(onCloseRequested: @escaping () -> Void) {
        self.onCloseRequested = onCloseRequested
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        onCloseRequested()
        return false
    }
}

struct BreakOverlayView: View {
    @ObservedObject var engine: PomodoroEngine
    @ObservedObject var settingsStore: SettingsStore
    let onClose: () -> Void
    @State private var selectedAction: OverlayAction = .pauseResume

    var body: some View {
        let kind = overlayKind

        ZStack {
            LinearGradient(
                colors: [Color.black.opacity(0.82), Color.black.opacity(0.74)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            HStack(spacing: 32) {
                if kind.showsWorkoutImage {
                    workoutImage
                    workoutCycleGauge
                }

                VStack(spacing: 28) {
                    VStack(spacing: 14) {
                        Text(kind.title)
                            .font(.system(size: kind.showsWorkoutImage ? 48 : 56, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white)

                        Text(engine.remainingSec.mmss)
                            .font(.system(size: kind.showsWorkoutImage ? 104 : 112, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)

                        Text(kind.subtitle)
                            .font(.system(size: 24, weight: .medium, design: .rounded))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.85))

                        Text(engine.cycleRoundText)
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.8))
                    }

                    HStack(spacing: 12) {
                        Button("< 5") {
                            perform(.backwardFiveMinutes)
                        }
                        .buttonStyle(OverlaySecondaryButtonStyle(isSelected: selectedAction == .backwardFiveMinutes))

                        Button("< 1") {
                            perform(.backwardOneMinute)
                        }
                        .buttonStyle(OverlaySecondaryButtonStyle(isSelected: selectedAction == .backwardOneMinute))

                        Button("1 >") {
                            perform(.forwardOneMinute)
                        }
                        .buttonStyle(OverlaySecondaryButtonStyle(isSelected: selectedAction == .forwardOneMinute))

                        Button("5 >") {
                            perform(.forwardFiveMinutes)
                        }
                        .buttonStyle(OverlaySecondaryButtonStyle(isSelected: selectedAction == .forwardFiveMinutes))
                    }

                    HStack(spacing: 12) {
                        Button("Skip") {
                            perform(.skip)
                        }
                        .buttonStyle(OverlayPrimaryButtonStyle(isSelected: selectedAction == .skip))

                        if engine.engineState.isPaused {
                            Button("Resume") {
                                perform(.pauseResume)
                            }
                            .buttonStyle(OverlaySecondaryButtonStyle(isSelected: selectedAction == .pauseResume))
                        } else {
                            Button("Pause") {
                                perform(.pauseResume)
                            }
                            .buttonStyle(OverlaySecondaryButtonStyle(isSelected: selectedAction == .pauseResume))
                        }

                        Button("Close") {
                            perform(.close)
                        }
                        .buttonStyle(OverlaySecondaryButtonStyle(isSelected: selectedAction == .close))
                    }

                    Button("") {
                        perform(selectedAction)
                    }
                    .keyboardShortcut(.return, modifiers: [])
                    .frame(width: 0, height: 0)
                    .opacity(0)
                    .accessibilityHidden(true)
                }
                .frame(maxWidth: kind.showsWorkoutImage ? 560 : 860)
            }
            .padding(.horizontal, 52)
            .padding(.vertical, 44)
            .frame(maxWidth: kind.showsWorkoutImage ? .infinity : 860)
            .background(Color.clear)
        }
        .frame(minWidth: 880, minHeight: 560)
        .focusable()
        .onAppear {
            selectedAction = .pauseResume
        }
        .onMoveCommand { direction in
            switch direction {
            case .left:
                moveSelection(by: -1)
            case .right:
                moveSelection(by: 1)
            default:
                break
            }
        }
        .onChange(of: engine.engineState) { newValue in
            switch newValue {
            case .running(.ready), .paused(.ready), .running(.shortBreak), .running(.longBreak), .paused(.shortBreak), .paused(.longBreak):
                break
            default:
                onClose()
            }
        }
    }

    private var workoutImage: some View {
        Group {
            if let image = workoutNSImage {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Color.white.opacity(0.16)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 18, x: 0, y: 12)
        .frame(maxWidth: 520, maxHeight: .infinity)
        .accessibilityLabel("Shoulder workout instructions")
    }

    private var workoutNSImage: NSImage? {
        let imageSelection = workoutImageSelection
        let name = imageSelection.series.resourceName(for: imageSelection.imageIndex)
        
        if let image = Bundle.module.image(forResource: NSImage.Name(name)) {
            return image
        }
        
        guard let url = Bundle.module.url(
            forResource: name,
            withExtension: imageSelection.series.resourceExtension,
            subdirectory: imageSelection.series.resourceSubdirectory
        ) else {
            return nil
        }
        return NSImage(contentsOf: url)
    }

    private var workoutImageSelection: WorkoutImageSelection {
        WorkoutImageSelection.current(
            settings: settingsStore.settings,
            currentPhaseDurationSec: engine.currentPhaseDurationSec,
            remainingSec: engine.remainingSec,
            cycleSec: workoutImageCycleSec,
            breakSequenceIndex: engine.currentFocusIndex - 1
        )
    }

    private var workoutCycleGauge: some View {
        GeometryReader { proxy in
            let progress = workoutCycleProgress
            let filledHeight = proxy.size.height * progress

            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.18))

                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.82))
                    .frame(height: filledHeight)
            }
            .animation(.linear(duration: 1.0), value: progress)
        }
        .frame(width: 14, height: 210)
        .accessibilityLabel("Workout image change progress")
    }

    private var workoutCycleProgress: Double {
        let elapsed = max(0, engine.currentPhaseDurationSec - engine.remainingSec)
        let remainingInCycle = workoutImageCycleSec - (elapsed % workoutImageCycleSec)
        return Double(remainingInCycle) / Double(workoutImageCycleSec)
    }

    private var workoutImageCycleSec: Int { 30 }

    private func perform(_ action: OverlayAction) {
        switch action {
        case .backwardFiveMinutes:
            engine.adjustRemaining(by: 5 * 60)
        case .backwardOneMinute:
            engine.adjustRemaining(by: 1 * 60)
        case .forwardOneMinute:
            engine.adjustRemaining(by: -1 * 60)
        case .forwardFiveMinutes:
            engine.adjustRemaining(by: -5 * 60)
        case .skip:
            engine.skip()
            onClose()
        case .pauseResume:
            if engine.engineState.isPaused {
                engine.resume()
            } else {
                engine.pause()
            }
        case .close:
            onClose()
        }
    }

    private func moveSelection(by delta: Int) {
        let actions: [OverlayAction] = [.skip, .backwardFiveMinutes, .backwardOneMinute, .pauseResume, .forwardOneMinute, .forwardFiveMinutes, .close]
        guard let index = actions.firstIndex(of: selectedAction) else {
            selectedAction = .pauseResume
            return
        }
        let nextIndex = (index + delta + actions.count) % actions.count
        selectedAction = actions[nextIndex]
    }

    private var overlayKind: OverlayKind {
        switch engine.engineState {
        case .running(.focus):
            return .workout
        case .paused(.focus):
            return .workoutPaused
        case .running(.ready), .paused(.ready):
            return .ready
        case .running(.shortBreak), .paused(.shortBreak):
            return .breakTime
        case .running(.longBreak), .paused(.longBreak):
            return .longBreak
        default:
            return .breakTime
        }
    }
}

private enum OverlayKind {
    case workout
    case workoutPaused
    case ready
    case breakTime
    case longBreak

    var showsWorkoutImage: Bool {
        switch self {
        case .breakTime, .longBreak:
            return true
        case .workout, .workoutPaused, .ready:
            return false
        }
    }

    var title: String {
        switch self {
        case .workout:
            return "Work Time"
        case .workoutPaused:
            return "Paused"
        case .ready:
            return "Starting Soon"
        case .breakTime:
            return "Break Time"
        case .longBreak:
            return "Long Break"
        }
    }

    var subtitle: String {
        switch self {
        case .workout:
            return "集中セッション中です"
        case .workoutPaused:
            return "作業セッションを一時停止中です"
        case .ready:
            return "集中セッションを開始します"
        case .breakTime, .longBreak:
            return "次は作業セッションに戻ります"
        }
    }
}

private enum OverlayAction: Hashable {
    case backwardFiveMinutes
    case backwardOneMinute
    case forwardOneMinute
    case forwardFiveMinutes
    case skip
    case pauseResume
    case close
}

private struct OverlayPrimaryButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.blue.opacity(configuration.isPressed ? 0.65 : 0.85))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(isSelected ? 0.95 : 0), lineWidth: 2)
            )
    }
}

private struct OverlaySecondaryButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(.white.opacity(0.95))
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.14 : 0.2))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(isSelected ? 0.95 : 0), lineWidth: 2)
            )
    }
}
#else
@MainActor
final class BreakOverlayWindowController: NSObject {
    func present(engine: PomodoroEngine, settingsStore: SettingsStore) {}
    func dismiss() {}
}
#endif
