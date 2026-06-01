import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

struct MenuContentView: View {
    let engineState: EngineState
    let remainingSec: Int
    let cycleRoundText: String
    let currentPhaseDurationSec: Int
    let currentFocusIndex: Int
    let settings: PomodoroSettings
    let onStart: () -> Void
    let onPause: () -> Void
    let onResume: () -> Void
    let onSkip: () -> Void
    let onBackwardOneMinute: () -> Void
    let onForwardOneMinute: () -> Void
    let onForwardFiveMinutes: () -> Void
    let onBackwardFiveMinutes: () -> Void
    let onShowModal: () -> Void
    let onReset: () -> Void
    let openSettings: () -> Void

    var body: some View {
        let kind = menuKind

        VStack(alignment: .center, spacing: 12) {
            switch engineState {
            case .idle:
                Button("Start") {
                    onStart()
                }
                .controlSize(.large)
                .frame(width: 180)
                .buttonStyle(PrimaryMenuButtonStyle())
            case .running:
                Button("Pause") {
                    onPause()
                }
                .controlSize(.large)
                .frame(width: 180)
                .buttonStyle(PrimaryMenuButtonStyle())
            case .paused:
                Button("Resume") {
                    onResume()
                }
                .controlSize(.large)
                .frame(width: 180)
                .buttonStyle(PrimaryMenuButtonStyle())
            }

            if case .idle = engineState {
                EmptyView()
            } else {
                HStack(spacing: 10) {
                    Button("Skip") {
                        onSkip()
                    }

                    Button("Modal") {
                        onShowModal()
                    }
                }
                .buttonStyle(SecondaryMenuButtonStyle())

                MenuSessionSummaryView(
                    kind: kind,
                    remainingSec: remainingSec,
                    cycleRoundText: cycleRoundText,
                    currentPhaseDurationSec: currentPhaseDurationSec,
                    currentFocusIndex: currentFocusIndex,
                    settings: settings
                )

                HStack(spacing: 8) {
                    Button("-5m") {
                        onBackwardFiveMinutes()
                    }

                    Button("-1m") {
                        onBackwardOneMinute()
                    }

                    Button("+1m") {
                        onForwardOneMinute()
                    }

                    Button("+5m") {
                        onForwardFiveMinutes()
                    }
                }
                .buttonStyle(.bordered)
            }

            HStack(spacing: 8) {
                Button("Reset") {
                    onReset()
                }

                Button("Settings...") {
                    openSettings()
                }
            }
            .buttonStyle(.bordered)

            Divider()

            Button("Quit") {
                #if canImport(AppKit)
                NSApp.terminate(nil)
                #endif
            }
            .buttonStyle(.bordered)
        }
        .padding(12)
        .frame(width: 300)
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.86), Color.black.opacity(0.76)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .foregroundStyle(.white)
    }

    private var menuKind: MenuOverlayKind {
        switch engineState {
        case .running(.focus):
            return .workout
        case .paused(.focus):
            return .workoutPaused
        case .running(.ready), .paused(.ready), .idle:
            return .ready
        case .running(.shortBreak), .paused(.shortBreak):
            return .breakTime
        case .running(.longBreak), .paused(.longBreak):
            return .longBreak
        }
    }
}

private struct MenuSessionSummaryView: View {
    let kind: MenuOverlayKind
    let remainingSec: Int
    let cycleRoundText: String
    let currentPhaseDurationSec: Int
    let currentFocusIndex: Int
    let settings: PomodoroSettings

    var body: some View {
        VStack(spacing: 10) {
            if kind.showsWorkoutImage {
                HStack(spacing: 10) {
                    workoutImage
                    workoutCycleGauge
                }
                .frame(height: 132)
            }

            VStack(spacing: 5) {
                Text(kind.title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)

                Text(remainingSec.mmss)
                    .font(.system(size: 42, weight: .black, design: .rounded))
                    .monospacedDigit()

                Text(kind.subtitle)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.82))
                    .multilineTextAlignment(.center)

                Text(cycleRoundText)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.78))
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var workoutImage: some View {
        Group {
            #if canImport(AppKit)
            if let image = workoutNSImage {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Color.white.opacity(0.16)
            }
            #else
            Color.white.opacity(0.16)
            #endif
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .frame(maxWidth: .infinity, maxHeight: 132)
        .accessibilityLabel("Shoulder workout instructions")
    }

    private var workoutCycleGauge: some View {
        GeometryReader { proxy in
            let progress = workoutCycleProgress
            let filledHeight = proxy.size.height * progress

            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.18))

                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.82))
                    .frame(height: filledHeight)
            }
        }
        .frame(width: 10, height: 112)
        .accessibilityLabel("Workout image change progress")
    }

    private var workoutCycleProgress: Double {
        let elapsed = max(0, currentPhaseDurationSec - remainingSec)
        let remainingInCycle = workoutImageCycleSec - (elapsed % workoutImageCycleSec)
        return Double(remainingInCycle) / Double(workoutImageCycleSec)
    }

    private var workoutImageSelection: WorkoutImageSelection {
        WorkoutImageSelection.current(
            settings: settings,
            currentPhaseDurationSec: currentPhaseDurationSec,
            remainingSec: remainingSec,
            cycleSec: workoutImageCycleSec,
            breakSequenceIndex: currentFocusIndex - 1
        )
    }

    private var workoutImageCycleSec: Int { 30 }

    #if canImport(AppKit)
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
    #endif
}

private enum MenuOverlayKind {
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

private struct PrimaryMenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(configuration.isPressed ? Color.accentColor.opacity(0.75) : Color.accentColor)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct SecondaryMenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.95))
            .frame(width: 92)
            .padding(.vertical, 7)
            .background(configuration.isPressed ? Color.white.opacity(0.25) : Color.white.opacity(0.16))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

struct SettingsView: View {
    @ObservedObject var settingsStore: SettingsStore

    var body: some View {
        Form {
            Section("Start Delay") {
                NumberInputRow(
                    title: "Delay",
                    value: Binding(
                        get: { settingsStore.settings.readySec },
                        set: { newValue in
                            settingsStore.update { $0.readySec = clamp(newValue, within: 0...120) }
                        }
                    ),
                    unitLabel: "sec",
                    range: 0...120
                )
            }

            Section("Cycle") {
                NumberInputRow(
                    title: "Work Duration",
                    value: Binding(
                        get: { settingsStore.settings.focusSec / 60 },
                        set: { newValue in
                            settingsStore.update { $0.focusSec = clamp(newValue, within: 1...120) * 60 }
                        }
                    ),
                    unitLabel: "min",
                    range: 1...120
                )

                NumberInputRow(
                    title: "Short Break",
                    value: Binding(
                        get: { settingsStore.settings.shortBreakSec / 60 },
                        set: { newValue in
                            settingsStore.update { $0.shortBreakSec = clamp(newValue, within: 1...60) * 60 }
                        }
                    ),
                    unitLabel: "min",
                    range: 1...60
                )
            }

            Section("Round") {
                NumberInputRow(
                    title: "Cycles per Round",
                    value: Binding(
                        get: { settingsStore.settings.longBreakInterval },
                        set: { newValue in
                            settingsStore.update { $0.longBreakInterval = clamp(newValue, within: 1...12) }
                        }
                    ),
                    unitLabel: "cycles",
                    range: 1...12
                )

                NumberInputRow(
                    title: "Long Break",
                    value: Binding(
                        get: { settingsStore.settings.longBreakSec / 60 },
                        set: { newValue in
                            settingsStore.update { $0.longBreakSec = clamp(newValue, within: 1...90) * 60 }
                        }
                    ),
                    unitLabel: "min",
                    range: 1...90
                )
            }

            Section("Break Images") {
                ForEach(WorkoutImageSeries.allCases) { series in
                    Toggle(
                        series.title,
                        isOn: Binding(
                            get: { settingsStore.settings.workoutImageSeries.contains(series) },
                            set: { isOn in
                                settingsStore.update { settings in
                                    if isOn {
                                        settings.workoutImageSeries.insert(series)
                                    } else if settings.workoutImageSeries.count > 1 {
                                        settings.workoutImageSeries.remove(series)
                                    }
                                }
                            }
                        )
                    )
                }

                Toggle(
                    "Random",
                    isOn: Binding(
                        get: { settingsStore.settings.randomizeWorkoutImageSeries },
                        set: { newValue in
                            settingsStore.update { $0.randomizeWorkoutImageSeries = newValue }
                        }
                    )
                )
            }

            Section("Permissions (権限の再設定)") {
                Button(action: {
                    #if canImport(AppKit)
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                    #endif
                }) {
                    Text("アクセシビリティ設定を開く (再生停止など)")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                
                Button(action: {
                    #if canImport(AppKit)
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
                        NSWorkspace.shared.open(url)
                    }
                    #endif
                }) {
                    Text("通知設定を開く")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            
            Spacer().frame(height: 20)
        }
        .formStyle(.grouped)
        .padding(8)
        .frame(width: 480, height: 720, alignment: .top)
    }
}

private struct NumberInputRow: View {
    let title: String
    let value: Binding<Int>
    let unitLabel: String
    let range: ClosedRange<Int>

    var body: some View {
        HStack {
            Text(title)
            Spacer()

            TextField(
                "",
                value: value,
                format: .number
            )
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .frame(width: 72)

            Text(unitLabel)
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .leading)
        }
    }
}

private func clamp(_ value: Int, within range: ClosedRange<Int>) -> Int {
    min(max(value, range.lowerBound), range.upperBound)
}
