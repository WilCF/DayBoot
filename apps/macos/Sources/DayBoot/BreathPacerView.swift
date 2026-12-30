import SwiftUI
import AppKit
import DayBootCore

@MainActor
final class BreathPacerState: ObservableObject {
    @Published var isRunning = false
    @Published var phase: BreathPacerView.BreathPhase = .ready
    @Published var circleScale: CGFloat = 0.62
    var timer: Timer?
}

struct BreathPacerView: View {
    @ObservedObject var store: DayBootStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var ui = BreathPacerState()

    enum BreathPhase: String {
        case ready = "Ready"
        case inhale = "Breathe in…"
        case hold = "Hold gently…"
        case exhale = "Exhale slowly…"
        case done = "3 breaths complete"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 20) {
                ZStack {
                    Circle()
                        .fill(DayBootTheme.sageBanner.opacity(reduceMotion ? 0.45 : 0.32))
                        .frame(width: 96, height: 96)
                        .scaleEffect(reduceMotion ? 0.85 : ui.circleScale)

                    Circle()
                        .stroke(DayBootTheme.sageInk.opacity(0.4), lineWidth: 2)
                        .frame(width: 78, height: 78)

                    VStack(spacing: 2) {
                        Text("\(store.currentPlan.breathsCompleted)/3")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(DayBootTheme.sageInk)
                        Text("breaths")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(DayBootTheme.inkSecondary)
                    }
                }
                .frame(width: 104, height: 104)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Breath ritual progress: \(store.currentPlan.breathsCompleted) of 3 breaths. \(ui.phase.rawValue)")

                VStack(alignment: .leading, spacing: 8) {
                    Text(ui.phase.rawValue)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(store.currentPlan.ritualDone ? DayBootTheme.sageInk : DayBootTheme.inkPrimary)

                    HStack(spacing: 10) {
                        if !store.currentPlan.ritualDone {
                            Button(action: startOrAdvance) {
                                HStack(spacing: 6) {
                                    Image(systemName: ui.isRunning ? "waveform" : "wind")
                                    Text(ui.isRunning ? "Breathing…" : "Guide 3 breaths")
                                }
                                .font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(DayBootTheme.headerBlack)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                            .disabled(ui.isRunning)

                            Button("I did them already") {
                                stopTimer()
                                store.markRitualDone()
                                ui.phase = .done
                                playChime()
                            }
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DayBootTheme.inkSecondary)
                            .buttonStyle(.plain)
                        } else {
                            Label("Grounded & ready", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(DayBootTheme.sageInk)

                            Button("Repeat") {
                                stopTimer()
                                store.resetRitual()
                                ui.phase = .ready
                                ui.circleScale = 0.62
                            }
                            .font(.system(size: 12))
                            .foregroundStyle(DayBootTheme.inkSecondary)
                            .buttonStyle(.plain)
                        }
                    }

                    Text("4s in · 2s hold · 6s out — steady your body before organizing")
                        .font(.system(size: 11))
                        .foregroundStyle(DayBootTheme.inkSecondary)
                }

                Spacer()
            }

            Divider()

            // Capacity & Body-Needs Quick Scan
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("How much energy arrived today?")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DayBootTheme.inkPrimary)
                    Spacer()
                    Text("Capacity sets scope")
                        .font(.system(size: 10))
                        .foregroundStyle(DayBootTheme.inkSecondary)
                }

                HStack(spacing: 8) {
                    ForEach(CapacityLevel.allCases) { level in
                        let selected = store.currentPlan.capacity == level
                        Button {
                            store.currentPlan.capacity = level
                            store.save()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 5) {
                                    Image(systemName: level.symbol)
                                        .font(.system(size: 12))
                                    Text(level.title)
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                Text(level.subtitle)
                                    .font(.system(size: 10))
                                    .foregroundStyle(DayBootTheme.inkSecondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(9)
                            .background(selected ? DayBootTheme.sageBanner.opacity(0.55) : DayBootTheme.rowTint)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(selected ? DayBootTheme.sageInk.opacity(0.75) : DayBootTheme.hairline, lineWidth: selected ? 1.5 : 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                    }
                }

                HStack(spacing: 8) {
                    Text("Body check:")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DayBootTheme.inkSecondary)
                    BodyChip(label: "Water", icon: "drop", isOn: Binding(
                        get: { store.currentPlan.bodyNeeds.water },
                        set: { store.currentPlan.bodyNeeds.water = $0; store.save() }
                    ))
                    BodyChip(label: "Food", icon: "fork.knife", isOn: Binding(
                        get: { store.currentPlan.bodyNeeds.food },
                        set: { store.currentPlan.bodyNeeds.food = $0; store.save() }
                    ))
                    BodyChip(label: "Meds", icon: "pills", isOn: Binding(
                        get: { store.currentPlan.bodyNeeds.meds },
                        set: { store.currentPlan.bodyNeeds.meds = $0; store.save() }
                    ))
                    BodyChip(label: "Move", icon: "figure.walk", isOn: Binding(
                        get: { store.currentPlan.bodyNeeds.movement },
                        set: { store.currentPlan.bodyNeeds.movement = $0; store.save() }
                    ))
                    BodyChip(label: "Rest", icon: "bed.double", isOn: Binding(
                        get: { store.currentPlan.bodyNeeds.rest },
                        set: { store.currentPlan.bodyNeeds.rest = $0; store.save() }
                    ))
                    Spacer()
                }
            }
        }
        .onDisappear { stopTimer() }
    }

    private func startOrAdvance() {
        guard !ui.isRunning else { return }
        ui.isRunning = true
        runSingleBreathCycle()
    }

    private func runSingleBreathCycle() {
        ui.phase = .inhale
        if !reduceMotion {
            withAnimation(.easeInOut(duration: 4.0)) {
                ui.circleScale = 1.05
            }
        }

        schedule(after: 4.0) {
            ui.phase = .hold
            schedule(after: 2.0) {
                ui.phase = .exhale
                if !reduceMotion {
                    withAnimation(.easeInOut(duration: 6.0)) {
                        ui.circleScale = 0.62
                    }
                }
                schedule(after: 6.0) {
                    store.completeBreath()
                    playChime()
                    if store.currentPlan.breathsCompleted < 3 {
                        runSingleBreathCycle()
                    } else {
                        ui.isRunning = false
                        ui.phase = .done
                    }
                }
            }
        }
    }

    private func schedule(after seconds: TimeInterval, action: @escaping @MainActor @Sendable () -> Void) {
        ui.timer?.invalidate()
        ui.timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in
            Task { @MainActor in
                action()
            }
        }
    }

    private func stopTimer() {
        ui.timer?.invalidate()
        ui.timer = nil
        ui.isRunning = false
    }

    private func playChime() {
        guard store.settings.gentleSoundsEnabled else { return }
        NSSound(named: "Glass")?.play()
    }
}

struct BodyChip: View {
    let label: String
    let icon: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isOn ? "checkmark.circle.fill" : icon)
                    .font(.system(size: 10))
                Text(label)
                    .font(.system(size: 11, weight: .medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(isOn ? DayBootTheme.sageBanner.opacity(0.6) : DayBootTheme.rowTint)
            .foregroundStyle(isOn ? DayBootTheme.sageInk : DayBootTheme.inkSecondary)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label) \(isOn ? "checked" : "unchecked")")
    }
}
