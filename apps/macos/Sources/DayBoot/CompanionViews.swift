import SwiftUI
import AppKit
import UniformTypeIdentifiers
import DayBootCore

@MainActor
final class FocusTimerModel: ObservableObject {
    @Published var isRunning = false
    @Published var label = ""
    @Published var remainingSeconds = 0
    @Published var totalSeconds = 0

    private var timer: Timer?

    var formattedRemaining: String {
        let m = remainingSeconds / 60
        let s = remainingSeconds % 60
        return String(format: "%d:%02d", m, s)
    }

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return Double(totalSeconds - remainingSeconds) / Double(totalSeconds)
    }

    func start(label: String, minutes: Int, playSound: Bool = true) {
        stop()
        self.label = label
        self.totalSeconds = max(1, minutes * 60)
        self.remainingSeconds = self.totalSeconds
        self.isRunning = true

        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.remainingSeconds > 1 {
                    self.remainingSeconds -= 1
                } else {
                    self.remainingSeconds = 0
                    self.stop()
                    if playSound {
                        NSSound(named: "Glass")?.play()
                    }
                }
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
    }
}

@MainActor
final class CompanionUIState: ObservableObject {
    @Published var selectedTab: CompanionPopoverView.Tab = .today
    @Published var sideQuestInput = ""
    @Published var selectedCategory = FieldGuideData.categories.first ?? ""
    @Published var newDopamenuItem = ""
    @Published var newPinnedHabit = ""
    @Published var whereStopped = ""
    @Published var nextFirstStep = ""
    @Published var oneWin = ""
    @Published var statusBanner = ""
}

struct CompanionPopoverView: View {
    @ObservedObject var store: DayBootStore
    @ObservedObject var focusTimer: FocusTimerModel
    var onReopenSheet: () -> Void
    var onQuit: () -> Void

    enum Tab: String, CaseIterable, Identifiable {
        case today = "Today"
        case park = "Park"
        case stuck = "Stuck?"
        case wrap = "Wrap"
        case history = "History"
        case settings = "Settings"

        var id: String { rawValue }
    }

    @StateObject private var ui = CompanionUIState()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.currentPlan.sheetTitle)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                    if !store.currentPlan.mantra.isEmpty {
                        Text(store.currentPlan.mantra)
                            .font(.system(size: 10))
                            .foregroundStyle(DayBootTheme.sageBanner)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Button(action: onReopenSheet) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(5)
                        .help("Open full Daily Boot sheet")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reopen full Daily Boot sheet")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(DayBootTheme.headerBlack)

            HStack(spacing: 1) {
                ForEach(Tab.allCases) { tab in
                    Button {
                        ui.selectedTab = tab
                        if tab == .wrap, let s = store.currentPlan.shutdown {
                            ui.whereStopped = s.whereIStopped
                            ui.nextFirstStep = s.nextFirstStep
                            ui.oneWin = s.oneWin
                        }
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 10.5, weight: ui.selectedTab == tab ? .bold : .medium))
                            .foregroundStyle(ui.selectedTab == tab ? DayBootTheme.inkPrimary : DayBootTheme.inkSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(ui.selectedTab == tab ? DayBootTheme.sageBanner.opacity(0.55) : Color.clear)
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(DayBootTheme.rowTint)
            .overlay(alignment: .bottom) {
                Rectangle().fill(DayBootTheme.hairline).frame(height: 1)
            }

            ScrollView {
                Group {
                    switch ui.selectedTab {
                    case .today: todayTab
                    case .park: parkTab
                    case .stuck: stuckTab
                    case .wrap: wrapTab
                    case .history: historyTab
                    case .settings: settingsTab
                    }
                }
                .padding(14)
            }
            .frame(maxHeight: 420)

            HStack {
                Text("DayBoot")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DayBootTheme.railText)
                Spacer()
                Button("Quit", action: onQuit)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DayBootTheme.inkSecondary)
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(DayBootTheme.rowTint)
            .overlay(alignment: .top) {
                Rectangle().fill(DayBootTheme.hairline).frame(height: 1)
            }
        }
        .frame(minWidth: 390, maxWidth: .infinity, minHeight: 420, maxHeight: .infinity)
        .background(Color.white)
    }

    // MARK: - Today Tab

    private var todayTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            if focusTimer.isRunning {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(focusTimer.label)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DayBootTheme.sageInk)
                            .lineLimit(1)
                        Spacer()
                        Text(focusTimer.formattedRemaining)
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(DayBootTheme.sageInk)
                    }
                    ProgressView(value: focusTimer.progress)
                        .tint(DayBootTheme.sageInk)
                    Button("Stop timer") {
                        focusTimer.stop()
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(DayBootTheme.inkSecondary)
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(DayBootTheme.sageBanner.opacity(0.45))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if let top = store.currentPlan.topPriorityTask {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Button {
                            store.toggleComplete(id: top.id)
                        } label: {
                            Image(systemName: top.isCompleted ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 15))
                                .foregroundStyle(DayBootTheme.accentInk(for: .topPriority))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(top.isCompleted ? "Mark \(top.title) incomplete" : "Complete \(top.title)")

                        VStack(alignment: .leading, spacing: 1) {
                            Text("TOP PRIORITY")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(DayBootTheme.accentInk(for: .topPriority))
                            Text(top.title)
                                .font(.system(size: 13, weight: .semibold))
                                .strikethrough(top.isCompleted)
                                .foregroundStyle(DayBootTheme.inkPrimary)
                        }
                        Spacer()
                    }

                    if !top.firstPhysicalStep.isEmpty {
                        Text("First step: \(top.firstPhysicalStep)")
                            .font(.system(size: 11))
                            .foregroundStyle(DayBootTheme.inkSecondary)
                    }

                    HStack(spacing: 8) {
                        Button {
                            focusTimer.start(label: "2-min warm-up: \(top.title)", minutes: 2, playSound: store.settings.gentleSoundsEnabled)
                        } label: {
                            Label("2m Warm-Up", systemImage: "flame")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(DayBootTheme.inkPrimary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.85))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)

                        Button {
                            focusTimer.start(
                                label: top.title,
                                minutes: store.currentPlan.topPriorityDurationMinutes,
                                playSound: store.settings.gentleSoundsEnabled
                            )
                        } label: {
                            Label("Start \(store.currentPlan.topPriorityDurationMinutes)m Block", systemImage: "timer")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(DayBootTheme.headerBlack)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)

                        if let url = top.origin?.safeURL {
                            Button {
                                NSWorkspace.shared.open(url)
                            } label: {
                                Label("Open", systemImage: "arrow.up.right.square")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(DayBootTheme.accentInk(for: .topPriority))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Color.white.opacity(0.75))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(11)
                .background(DayBootTheme.topPriorityFill)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            let others = store.currentPlan.prioritizedTasks.filter { $0.priorityTier != .topPriority }
            if !others.isEmpty {
                VStack(spacing: 5) {
                    ForEach(others) { task in
                        let tier = task.priorityTier ?? .smallTask
                        HStack(spacing: 8) {
                            Button {
                                store.toggleComplete(id: task.id)
                            } label: {
                                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 13))
                                    .foregroundStyle(DayBootTheme.accentInk(for: tier))
                            }
                            .buttonStyle(.plain)

                            Text(task.isPinnedDaily ? "🌿 \(task.title)" : task.title)
                                .font(.system(size: 12, weight: task.isPinnedDaily ? .semibold : .regular))
                                .strikethrough(task.isCompleted)
                                .foregroundStyle(DayBootTheme.inkPrimary)

                            Spacer()

                            Text(tier == .important ? "important" : "small")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(DayBootTheme.accentInk(for: tier))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(DayBootTheme.fill(for: tier).opacity(0.7))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
            }

            if !store.currentPlan.selfCare.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(DayBootTheme.coralClosing)
                    Text("Self care: \(store.currentPlan.selfCare)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DayBootTheme.inkPrimary)
                    Spacer()
                }
                .padding(9)
                .background(DayBootTheme.rowTint)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    // MARK: - Side-Quest Parking Lot

    private var parkTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Side-Quest Parking Lot")
                .font(.system(size: 13, weight: .bold))
            Text("Notice the detour, capture it here, and return to your main task.")
                .font(.system(size: 11))
                .foregroundStyle(DayBootTheme.inkSecondary)

            HStack(spacing: 6) {
                TextField("Park a stray idea or task…", text: $ui.sideQuestInput)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(DayBootTheme.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(DayBootTheme.rowTint)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .onSubmit(submitSideQuest)

                Button("Park", action: submitSideQuest)
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(DayBootTheme.headerBlack)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .buttonStyle(.plain)
            }

            let items = store.openSideQuests
            if items.isEmpty {
                Text("Nothing parked yet.")
                    .font(.system(size: 11))
                    .foregroundStyle(DayBootTheme.inkSecondary)
                    .padding(.vertical, 12)
            } else {
                ForEach(items) { item in
                    HStack(spacing: 8) {
                        Text(item.text)
                            .font(.system(size: 12))
                            .foregroundStyle(DayBootTheme.inkPrimary)
                        Spacer()
                        Button("→ Today") {
                            store.promoteSideQuestToToday(item.id)
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DayBootTheme.sageInk)
                        .buttonStyle(.plain)

                        Button {
                            store.deleteSideQuest(item.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10))
                                .foregroundStyle(DayBootTheme.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(8)
                    .background(DayBootTheme.rowTint)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
        }
    }

    private func submitSideQuest() {
        let trimmed = ui.sideQuestInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.addSideQuest(trimmed)
        ui.sideQuestInput = ""
    }

    // MARK: - Stuck? Coaching Cards (clean-room original)

    private var stuckTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("When You Feel Stuck")
                .font(.system(size: 13, weight: .bold))
            Text("Pick what matches right now—curiosity first, tiny experiment next.")
                .font(.system(size: 11))
                .foregroundStyle(DayBootTheme.inkSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(FieldGuideData.categories, id: \.self) { category in
                        Button(category) {
                            ui.selectedCategory = category
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(ui.selectedCategory == category ? DayBootTheme.headerBlack : DayBootTheme.rowTint)
                        .foregroundStyle(ui.selectedCategory == category ? .white : DayBootTheme.inkPrimary)
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                    }
                }
            }

            ForEach(FieldGuideData.entries(for: ui.selectedCategory)) { entry in
                VStack(alignment: .leading, spacing: 5) {
                    Text(entry.title)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(DayBootTheme.inkPrimary)
                    Text(entry.shift)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DayBootTheme.sageInk)
                    Text(entry.tryNow)
                        .font(.system(size: 11))
                        .foregroundStyle(DayBootTheme.inkPrimary)
                    Text(entry.furtherNote)
                        .font(.system(size: 9.5))
                        .italic()
                        .foregroundStyle(DayBootTheme.inkSecondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DayBootTheme.smallTaskFill.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 7))
            }
        }
    }

    // MARK: - Wrap (Evening Shutdown)

    private var wrapTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Evening Shutdown (60 seconds)")
                .font(.system(size: 13, weight: .bold))
            Text("Leave breadcrumbs so your mind can clock out cleanly and tomorrow starts warm.")
                .font(.system(size: 11))
                .foregroundStyle(DayBootTheme.inkSecondary)

            labeledField("Where I stopped", placeholder: "e.g. Halfway through section 2", text: $ui.whereStopped)
            labeledField("Next tiny step for tomorrow", placeholder: "Shown automatically in tomorrow's SETUP", text: $ui.nextFirstStep)
            labeledField("One win from today", placeholder: "Even taking a breath counts", text: $ui.oneWin)

            HStack {
                Button("Save Shutdown Note") {
                    store.saveShutdown(
                        whereIStopped: ui.whereStopped,
                        nextFirstStep: ui.nextFirstStep,
                        oneWin: ui.oneWin
                    )
                    ui.statusBanner = "Saved. Tomorrow's SETUP will remind you where to restart."
                }
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(DayBootTheme.headerBlack)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .buttonStyle(.plain)

                if !ui.statusBanner.isEmpty {
                    Text(ui.statusBanner)
                        .font(.system(size: 10))
                        .foregroundStyle(DayBootTheme.sageInk)
                }
            }
        }
    }

    private func labeledField(_ label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DayBootTheme.inkPrimary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(DayBootTheme.inkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(DayBootTheme.rowTint)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    // MARK: - History Tab

    private var historyTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                statPill(value: "\(store.totalCompletedDays)", label: "Days planned", fill: DayBootTheme.smallTaskFill)
                statPill(value: "\(store.meditateDaysCount)", label: "Meditated", fill: DayBootTheme.sageBanner.opacity(0.6))
            }

            ForEach(store.history.prefix(14)) { plan in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(plan.sheetTitle)
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        Text(plan.dayKey)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(DayBootTheme.inkSecondary)
                    }
                    if let top = plan.topPriorityTask {
                        Text("★ \(top.title)")
                            .font(.system(size: 11))
                            .foregroundStyle(DayBootTheme.inkPrimary)
                    }
                    if let win = plan.shutdown?.oneWin, !win.isEmpty {
                        Text("Win: \(win)")
                            .font(.system(size: 10))
                            .foregroundStyle(DayBootTheme.sageInk)
                    }
                    if !plan.mantra.isEmpty {
                        Text("\"\(plan.mantra)\"")
                            .font(.system(size: 10))
                            .italic()
                            .foregroundStyle(DayBootTheme.inkSecondary)
                    }
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DayBootTheme.rowTint)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    private func statPill(value: String, label: String, fill: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(DayBootTheme.sageInk)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(DayBootTheme.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(fill)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Settings Tab

    private var settingsTab: some View {
        VStack(alignment: .leading, spacing: 11) {
            Toggle("Full-screen lock until today's plan is done", isOn: $store.settings.strictBlockerEnabled)
                .font(.system(size: 12))
                .onChange(of: store.settings.strictBlockerEnabled) { _, _ in store.save() }

            Toggle("Re-lock on wake if a new day started", isOn: $store.settings.lockOnWakeNewDay)
                .font(.system(size: 12))
                .onChange(of: store.settings.lockOnWakeNewDay) { _, _ in store.save() }

            Toggle("One-step-at-a-time guided mode", isOn: $store.settings.guidedStepMode)
                .font(.system(size: 12))
                .onChange(of: store.settings.guidedStepMode) { _, _ in store.save() }

            Toggle("Gentle sounds & chimes", isOn: $store.settings.gentleSoundsEnabled)
                .font(.system(size: 12))
                .onChange(of: store.settings.gentleSoundsEnabled) { _, _ in store.save() }

            HStack {
                Text("New day starts at")
                    .font(.system(size: 12))
                Spacer()
                Picker("", selection: $store.settings.resetHour) {
                    ForEach(0..<12, id: \.self) { hr in
                        Text(hr == 0 ? "12:00 AM" : "\(hr):00 AM").tag(hr)
                    }
                }
                .labelsHidden()
                .frame(width: 110)
                .onChange(of: store.settings.resetHour) { _, _ in store.save() }
            }

            HStack {
                Text("Body-needs nudge")
                    .font(.system(size: 12))
                Spacer()
                Picker("", selection: $store.settings.bodyCheckIntervalMinutes) {
                    Text("Off").tag(0)
                    Text("60 min").tag(60)
                    Text("90 min").tag(90)
                    Text("120 min").tag(120)
                }
                .labelsHidden()
                .frame(width: 110)
                .onChange(of: store.settings.bodyCheckIntervalMinutes) { _, _ in store.save() }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Pinned Daily Habits ('meditate' always included)")
                    .font(.system(size: 11.5, weight: .bold))
                HStack(spacing: 6) {
                    TextField("Add daily habit…", text: $ui.newPinnedHabit)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(DayBootTheme.rowTint)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                    Button("Add") {
                        store.addPinnedHabit(ui.newPinnedHabit)
                        ui.newPinnedHabit = ""
                    }
                    .font(.system(size: 11, weight: .semibold))
                }
                FlowChipWrap(items: store.settings.pinnedDailyHabits) { item in
                    store.removePinnedHabit(item)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Personal Dopamenu")
                    .font(.system(size: 11.5, weight: .bold))
                HStack(spacing: 6) {
                    TextField("Add quick self-care item…", text: $ui.newDopamenuItem)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(DayBootTheme.rowTint)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                    Button("Add") {
                        let t = ui.newDopamenuItem.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !t.isEmpty else { return }
                        store.settings.dopamenuItems.append(t)
                        ui.newDopamenuItem = ""
                        store.save()
                    }
                    .font(.system(size: 11, weight: .semibold))
                }
                FlowChipWrap(items: store.settings.dopamenuItems) { item in
                    store.settings.dopamenuItems.removeAll(where: { $0 == item })
                    store.save()
                }
                Text("Tap a chip above to remove it.")
                    .font(.system(size: 9))
                    .foregroundStyle(DayBootTheme.inkSecondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Agent & Folder Sync (MCP / TODAY.md / inbox/)")
                    .font(.system(size: 11.5, weight: .bold))
                Text("DayBoot writes today.json & TODAY.md on every save and ingests events dropped into inbox/.")
                    .font(.system(size: 10))
                    .foregroundStyle(DayBootTheme.inkSecondary)

                if let folder = store.settings.syncFolderPath, !folder.isEmpty {
                    HStack {
                        Text("Mirror: \(folder)")
                            .font(.system(size: 10, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button("Clear") {
                            store.settings.syncFolderPath = nil
                            store.save()
                        }
                        .font(.system(size: 10))
                    }
                }

                HStack(spacing: 8) {
                    Button("Choose Mirror Folder…") { chooseSyncFolder() }
                        .font(.system(size: 11, weight: .semibold))
                    Button("Sync Inbox Now") {
                        let r = store.ingestInbox()
                        ui.statusBanner = "Synced \(r.processed) event(s)" + (r.rejected > 0 ? ", rejected \(r.rejected)" : "")
                    }
                    .font(.system(size: 11, weight: .semibold))
                }

                HStack(spacing: 8) {
                    Button("Copy TODAY.md Path") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(store.todayMarkdownURL.path, forType: .string)
                        ui.statusBanner = "Copied TODAY.md path."
                    }
                    .font(.system(size: 10.5))
                    Button("Open Data Folder") {
                        NSWorkspace.shared.open(store.baseDirectory)
                    }
                    .font(.system(size: 10.5))
                }

                if RemindersExporter.shared.hasAccess {
                    Picker("Reminders list (read-only)", selection: $store.settings.remindersListName) {
                        Text("Off").tag(String?.none)
                        ForEach(RemindersExporter.shared.listNames, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                    .font(.system(size: 11))
                    .onChange(of: store.settings.remindersListName) { _, _ in
                        store.save()
                        RemindersExporter.shared.export(from: store)
                    }
                } else {
                    Button("Connect Reminders (read-only)…") {
                        Task {
                            let granted = await RemindersExporter.shared.requestAccess()
                            ui.statusBanner = granted
                                ? "Reminders connected. Choose a list above."
                                : "Reminders access is off. Allow DayBoot in System Settings > Privacy & Security > Reminders."
                        }
                    }
                    .font(.system(size: 11, weight: .semibold))
                }

                Toggle("Include private reflections in TODAY.md / today.json", isOn: $store.settings.exportPrivateReflections)
                    .font(.system(size: 11))
                    .onChange(of: store.settings.exportPrivateReflections) { _, _ in store.save() }
            }

            Divider()

            HStack(spacing: 8) {
                Button("Export Backup JSON") { exportBackup() }
                    .font(.system(size: 11, weight: .semibold))
                Button("Import Backup JSON") { importBackup() }
                    .font(.system(size: 11, weight: .semibold))
            }
            if !ui.statusBanner.isEmpty {
                Text(ui.statusBanner)
                    .font(.system(size: 10))
                    .foregroundStyle(DayBootTheme.inkSecondary)
            }
        }
    }

    private func chooseSyncFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Select Mirror Folder"
        if panel.runModal() == .OK, let url = panel.url {
            store.settings.syncFolderPath = url.path
            store.save()
            ui.statusBanner = "Mirroring today.json, TODAY.md & inbox/ to \(url.lastPathComponent)."
        }
    }

    private func exportBackup() {
        guard let data = store.exportBackupJSON() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "dayboot-state.json"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try data.write(to: url, options: .atomic)
                ui.statusBanner = "Backup saved to \(url.lastPathComponent)."
            } catch {
                ui.statusBanner = "Export failed: \(error.localizedDescription)"
            }
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                try store.importBackupJSON(data)
                ui.statusBanner = "Imported backup cleanly."
            } catch {
                ui.statusBanner = "Import rejected: \(error.localizedDescription)"
            }
        }
    }
}
