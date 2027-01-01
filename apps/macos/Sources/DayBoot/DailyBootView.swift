import SwiftUI
import AppKit
import DayBootCore

@MainActor
final class DailyBootUIState: ObservableObject {
    @Published var newTaskText = ""
    @Published var emergencyTapCount = 0
    @Published var showEmergencyConfirm = false
    @Published var showICSAlert = false
    @Published var icsMessage = ""
    @Published var selectedDumpTaskForEdit: UUID?
    @Published var guidedStepIndex: Int = 0
    @Published var showSuggestedTray: Bool = false
    @Published var showPasteBrief: Bool = false
    @Published var briefText: String = ""
    @Published var briefStatus: String = ""
}

struct DailyBootView: View {
    @ObservedObject var store: DayBootStore
    @ObservedObject var emergencyTrigger: EmergencyTrigger
    @ObservedObject var displayController: DisplayController
    var onUnlock: () -> Void

    @StateObject private var ui = DailyBootUIState()

    private let stageOrder = ["ritual", "setup", "dump", "edit", "prioritize", "timebox", "selfcare", "closing"]

    private var guidedMode: Bool {
        store.settings.guidedStepMode
    }

    var body: some View {
        ZStack {
            DayBootTheme.canvasBackdrop.ignoresSafeArea()

            VStack(spacing: 0) {
                sheetHeader

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            sageBanner

                            if guidedMode {
                                guidedStepperBar
                                activeGuidedStage
                                guidedNavFooter
                            } else {
                                fullSheetStages
                            }

                            closingBanner(proxy: proxy)
                        }
                        .frame(maxWidth: 880)
                        .background(DayBootTheme.sheetPaper)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .shadow(color: .black.opacity(0.45), radius: 28, y: 12)
                        .padding(.vertical, 24)
                        .padding(.horizontal, 24)
                    }
                }
            }
        }
        .onChange(of: emergencyTrigger.requestId) { _, _ in
            ui.showEmergencyConfirm = true
        }
        .alert("Calendar Appointment", isPresented: $ui.showICSAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(ui.icsMessage)
        }
        .confirmationDialog(
            "Emergency Unlock?",
            isPresented: $ui.showEmergencyConfirm,
            titleVisibility: .visible
        ) {
            Button("Unlock Mac for now", role: .destructive) {
                store.emergencyUnlock()
                onUnlock()
            }
            Button("Stay and finish planning", role: .cancel) {}
        } message: {
            Text("Use this whenever something urgent needs your Mac right now. You can reopen today's sheet from the menu bar anytime.")
        }
    }

    // MARK: - Stage Lists

    @ViewBuilder
    private var fullSheetStages: some View {
        stageBlock("ritual")
        stageBlock("setup")
        stageBlock("dump")
        stageBlock("edit")
        stageBlock("prioritize")
        stageBlock("timebox")
        stageBlock("selfcare")
        stageBlock("closing")
    }

    @ViewBuilder
    private var activeGuidedStage: some View {
        let idx = max(0, min(stageOrder.count - 1, ui.guidedStepIndex))
        stageBlock(stageOrder[idx])
    }

    private var guidedStepperBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(stageOrder.enumerated()), id: \.offset) { idx, key in
                    let isActive = idx == ui.guidedStepIndex
                    Button {
                        ui.guidedStepIndex = idx
                    } label: {
                        Text("\(idx + 1). \(key.uppercased())")
                            .font(.system(size: 10, weight: isActive ? .bold : .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(isActive ? DayBootTheme.headerBlack : DayBootTheme.rowTint)
                            .foregroundStyle(isActive ? .white : DayBootTheme.inkSecondary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .background(DayBootTheme.sheetPaper)
        .overlay(alignment: .bottom) {
            Rectangle().fill(DayBootTheme.hairline).frame(height: 1)
        }
    }

    private var guidedNavFooter: some View {
        HStack {
            Button {
                ui.guidedStepIndex = max(0, ui.guidedStepIndex - 1)
            } label: {
                Label("Back", systemImage: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(DayBootTheme.rowTint)
                    .foregroundStyle(DayBootTheme.inkPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .disabled(ui.guidedStepIndex == 0)
            .opacity(ui.guidedStepIndex == 0 ? 0.4 : 1)

            Spacer()

            Text("Step \(ui.guidedStepIndex + 1) of \(stageOrder.count)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DayBootTheme.inkSecondary)

            Spacer()

            // Multi-display / Sidecar switcher while full-screen sheet is active
            if displayController.availableDisplays.count > 1 {
                Menu {
                    ForEach(displayController.availableDisplays) { display in
                        Button {
                            displayController.select(display.id)
                        } label: {
                            if display.id == displayController.selectedDisplayID {
                                Label(display.name, systemImage: "checkmark")
                            } else {
                                Text(display.name)
                            }
                        }
                    }
                } label: {
                    Label("Screen", systemImage: "display.2")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.14))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Move the planning sheet to another display or Sidecar iPad")
            }

            Button {
                ui.guidedStepIndex = min(stageOrder.count - 1, ui.guidedStepIndex + 1)
            } label: {
                Label("Next", systemImage: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(DayBootTheme.headerBlack)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .disabled(ui.guidedStepIndex == stageOrder.count - 1)
            .opacity(ui.guidedStepIndex == stageOrder.count - 1 ? 0.4 : 1)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(DayBootTheme.sheetPaper)
    }

    @ViewBuilder
    private func stageBlock(_ key: String) -> some View {
        switch key {
        case "ritual":
            sheetRow(rail: "RITUAL", id: "ritual", isComplete: store.currentPlan.ritualDone) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("When you're ready, close your eyes and take 3 deep breaths.")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(DayBootTheme.inkPrimary)
                    Text("Ok... now actually take a moment for them.")
                        .font(.system(size: 12, weight: .medium))
                        .italic()
                        .foregroundStyle(DayBootTheme.inkSecondary)
                    BreathPacerView(store: store)
                        .padding(.top, 4)
                }
            }
        case "setup":
            sheetRow(rail: "SETUP", id: "setup", isComplete: true) {
                setupSection
            }
        case "dump":
            let nonMeditateCount = store.currentPlan.todayDumpTasks.filter {
                $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != "meditate"
            }.count
            let dumpDone = store.currentPlan.hasMeditate && (!store.settings.requireSecondDumpTask || nonMeditateCount >= 1)
            sheetRow(rail: "DUMP", id: "dump", isComplete: dumpDone) {
                dumpSection
            }
        case "edit":
            sheetRow(rail: "EDIT", id: "edit", isComplete: true) {
                editSection
            }
        case "prioritize":
            let hasTop = store.currentPlan.topPriorityTask != nil
            let needsImp = store.settings.requireImportantTask && store.currentPlan.capacity != .low
            let impCount = store.currentPlan.tasks.filter { $0.priorityTier == .important }.count
            let prioDone = hasTop && (!needsImp || impCount >= 1)
            sheetRow(rail: "PRIORITIZE", id: "prioritize", isComplete: prioDone) {
                prioritizeSection
            }
        case "timebox":
            sheetRow(rail: "TIME BOX", id: "timebox", isComplete: store.currentPlan.topPriorityStartMinutes != nil) {
                timeBoxSection
            }
        case "selfcare":
            let selfCareDone = !store.currentPlan.selfCare.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            sheetRow(rail: "SELF CARE", id: "selfcare", isComplete: selfCareDone) {
                selfCareSection
            }
        case "closing":
            let closingDone = !store.currentPlan.mantra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            sheetRow(rail: "CLOSING", id: "closing", isComplete: closingDone) {
                closingSection
            }
        default:
            EmptyView()
        }
    }

    // MARK: - Header & Banners

    private var sheetHeader: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Plan Your Day in 15 minutes")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                Text("Today's Date: \(DayBootDateHelper.displayDate())")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
            }

            Spacer()

            // Multi-display / Sidecar switcher while full-screen sheet is active
            if displayController.availableDisplays.count > 1 {
                Menu {
                    ForEach(displayController.availableDisplays) { display in
                        Button {
                            displayController.select(display.id)
                        } label: {
                            if display.id == displayController.selectedDisplayID {
                                Label(display.name, systemImage: "checkmark")
                            } else {
                                Text(display.name)
                            }
                        }
                    }
                } label: {
                    Label("Screen", systemImage: "display.2")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.14))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Move the planning sheet to another display or Sidecar iPad")
            }

            Button {
                store.settings.guidedStepMode.toggle()
                store.save()
            } label: {
                Label(guidedMode ? "Full sheet" : "One step at a time", systemImage: guidedMode ? "list.bullet.rectangle" : "rectangle.stack")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.14))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Switch between full sheet and step-by-step focus mode")

            let items = store.readinessChecklist()
            let doneCount = items.filter(\.satisfied).count
            HStack(spacing: 8) {
                ProgressView(value: Double(doneCount), total: Double(max(1, items.count)))
                    .progressViewStyle(.linear)
                    .tint(DayBootTheme.sageBanner)
                    .frame(width: 96)

                Text("\(doneCount)/\(items.count) ready")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(doneCount == items.count ? DayBootTheme.sageBanner : .white.opacity(0.9))
            }

            Button {
                ui.emergencyTapCount += 1
                if ui.emergencyTapCount >= 3 {
                    ui.emergencyTapCount = 0
                    ui.showEmergencyConfirm = true
                }
            } label: {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(6)
                    .help("Triple-click or press ⌘⇧⌥E for emergency unlock")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Emergency unlock control. Triple-click or press Command Shift Option E.")
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 14)
        .background(DayBootTheme.headerBlack)
    }

    private var sageBanner: some View {
        HStack {
            Spacer()
            VStack(spacing: 2) {
                Text("You got this.")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(DayBootTheme.bannerSageInk)
                if store.currentPlan.capacity == .low {
                    Text("Minimum Viable Day mode active — gentle scope, zero guilt.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DayBootTheme.bannerSageInk)
                }
            }
            Spacer()
        }
        .padding(.vertical, 16)
        .background(DayBootTheme.sageBanner)
    }

    private func closingBanner(proxy: ScrollViewProxy) -> some View {
        let checklist = store.readinessChecklist()
        let missing = checklist.filter { !$0.satisfied }
        let ready = missing.isEmpty

        return VStack(spacing: 14) {
            if !ready {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Before unlocking your Mac, finish:")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DayBootTheme.bannerCoralInk)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), alignment: .leading)], spacing: 6) {
                        ForEach(checklist) { item in
                            Button {
                                if guidedMode, let idx = stageOrder.firstIndex(of: item.stageKey) {
                                    ui.guidedStepIndex = idx
                                } else {
                                    withAnimation(.easeInOut(duration: 0.35)) {
                                        proxy.scrollTo(item.stageKey, anchor: .center)
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: item.satisfied ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 12))
                                        .foregroundStyle(item.satisfied ? DayBootTheme.sageInk : DayBootTheme.bannerCoralInk)
                                    Text(item.label)
                                        .font(.system(size: 12, weight: item.satisfied ? .regular : .semibold))
                                        .foregroundStyle(DayBootTheme.bannerCoralInk.opacity(item.satisfied ? 0.7 : 1.0))
                                        .strikethrough(item.satisfied)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
                .background(Color.white.opacity(0.45))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Button {
                guard ready else {
                    if let firstMissing = missing.first {
                        if guidedMode, let idx = stageOrder.firstIndex(of: firstMissing.stageKey) {
                            ui.guidedStepIndex = idx
                        } else {
                            withAnimation { proxy.scrollTo(firstMissing.stageKey, anchor: .center) }
                        }
                    }
                    return
                }
                store.completeDailyBoot()
                onUnlock()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: ready ? "lock.open.fill" : "lock.fill")
                        .font(.system(size: 16, weight: .bold))
                    Text("Now Go Own Your Day.")
                        .font(.system(size: 20, weight: .bold))
                }
                .foregroundStyle(DayBootTheme.bannerCoralInk.opacity(ready ? 1.0 : 0.68))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(ready ? Color.white.opacity(0.4) : Color.black.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(ready ? DayBootTheme.bannerCoralInk.opacity(0.35) : Color.clear, lineWidth: 1.5)
                )
            }
            .buttonStyle(.plain)
            .accessibilityHint(ready ? "Unlocks your Mac and opens the menu bar companion." : "Scrolls to the next incomplete section.")
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
        .background(ready ? DayBootTheme.coralClosingReady : DayBootTheme.coralClosing.opacity(0.86))
    }

    // MARK: - Sheet Row Container

    private func sheetRow<Content: View>(
        rail: String,
        id: String,
        isComplete: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .trailing, spacing: 4) {
                Text(rail)
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(isComplete ? DayBootTheme.sageInk : DayBootTheme.railText)
                if isComplete {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(DayBootTheme.sageInk)
                        .accessibilityLabel("\(rail) complete")
                }
            }
            .frame(width: 96, alignment: .trailing)
            .padding(.top, 20)
            .padding(.trailing, 16)

            Rectangle()
                .fill(DayBootTheme.hairline)
                .frame(width: 1)

            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
        }
        .background(DayBootTheme.sheetPaper)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(DayBootTheme.hairline)
                .frame(height: 1)
        }
        .id(id)
    }

    // MARK: - Stage 2: SETUP

    private var setupSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Rename today's sheet to your liking")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(DayBootTheme.inkPrimary)

            TextField("e.g. Wednesday — Ship & Breathe", text: $store.currentPlan.sheetTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(DayBootTheme.inkPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(DayBootTheme.rowTint)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .onChange(of: store.currentPlan.sheetTitle) { _, _ in store.save() }

            if let prevShutdown = store.previousDayPlan?.shutdown, !prevShutdown.nextFirstStep.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.turn.down.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(DayBootTheme.sageInk)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Note left by yesterday-you:")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(DayBootTheme.sageInk)
                        Text(prevShutdown.nextFirstStep)
                            .font(.system(size: 12))
                            .foregroundStyle(DayBootTheme.inkPrimary)
                    }
                    Spacer()
                    Button("Add to Dump") {
                        store.addTask(title: prevShutdown.nextFirstStep)
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(DayBootTheme.headerBlack)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(DayBootTheme.smallTaskFill.opacity(0.65))
                .clipShape(RoundedRectangle(cornerRadius: 7))
            }

            let carryover = store.previousDayUnfinishedTasks
            if !carryover.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Unfinished from yesterday (click to pull in, or leave behind):")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DayBootTheme.inkSecondary)
                    FlowChipWrap(items: carryover.map(\.title)) { title in
                        if let found = carryover.first(where: { $0.title == title }) {
                            store.importCarryoverTask(found)
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    // MARK: - Stage 3: DUMP

    private var dumpSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("List all the tasks you have to do today")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(DayBootTheme.inkPrimary)
            Text("Use your calendar and yesterday's list. Pinned daily habits (including 'meditate') appear automatically.")
                .font(.system(size: 12))
                .foregroundStyle(DayBootTheme.inkSecondary)

            // Suggested from your tools (append-only inbox tray — never bypasses PRIORITIZE)
            if !store.currentPlan.inboxSuggestions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        ui.showSuggestedTray.toggle()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: ui.showSuggestedTray ? "chevron.down" : "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                            Text("Suggested from your tools (\(store.currentPlan.inboxSuggestions.count))")
                                .font(.system(size: 11.5, weight: .bold))
                            Spacer()
                            Text("Pull in what fits today")
                                .font(.system(size: 10))
                                .foregroundStyle(DayBootTheme.inkSecondary)
                        }
                        .foregroundStyle(DayBootTheme.sageInk)
                    }
                    .buttonStyle(.plain)

                    if ui.showSuggestedTray {
                        ForEach(store.currentPlan.inboxSuggestions.prefix(8)) { s in
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(s.title)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(DayBootTheme.inkPrimary)
                                        if let provider = s.origin?.provider {
                                            Text(provider)
                                                .font(.system(size: 9, weight: .bold))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(Color.white)
                                                .foregroundStyle(DayBootTheme.inkSecondary)
                                                .clipShape(Capsule())
                                        }
                                        if let url = s.origin?.safeURL {
                                            Button {
                                                NSWorkspace.shared.open(url)
                                            } label: {
                                                Image(systemName: "arrow.up.right.square")
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(DayBootTheme.sageInk)
                                            }
                                            .buttonStyle(.plain)
                                            .help("Open \(url.absoluteString)")
                                        }
                                    }
                                    if !s.firstPhysicalStep.isEmpty {
                                        Text(s.firstPhysicalStep)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(DayBootTheme.inkSecondary)
                                    }
                                }
                                Spacer()
                                Button("Add") { store.acceptSuggestion(UUIDOrString(s.id)) }
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(DayBootTheme.headerBlack)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                                    .buttonStyle(.plain)
                                Button("Park") { store.parkSuggestion(s.id) }
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(DayBootTheme.inkSecondary)
                                    .buttonStyle(.plain)
                                Button {
                                    store.dismissSuggestion(s.id)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10))
                                        .foregroundStyle(DayBootTheme.inkSecondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(8)
                            .background(Color.white.opacity(0.75))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .padding(10)
                .background(DayBootTheme.smallTaskFill.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 7))
            }

            HStack(spacing: 8) {
                Button {
                    ui.showPasteBrief.toggle()
                } label: {
                    Label(ui.showPasteBrief ? "Hide Agent Brief" : "Paste Agent Brief", systemImage: "doc.on.clipboard")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DayBootTheme.inkSecondary)
                }
                .buttonStyle(.plain)

                Button {
                    let r = store.ingestInbox()
                    ui.briefStatus = r.processed > 0 ? "Pulled \(r.processed) item(s) from inbox." : "Inbox is up to date."
                    if r.processed > 0 { ui.showSuggestedTray = true }
                } label: {
                    Label("Sync Inbox", systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DayBootTheme.inkSecondary)
                }
                .buttonStyle(.plain)

                if !ui.briefStatus.isEmpty {
                    Text(ui.briefStatus)
                        .font(.system(size: 10.5))
                        .foregroundStyle(DayBootTheme.sageInk)
                }
                Spacer()
            }

            if ui.showPasteBrief {
                VStack(alignment: .leading, spacing: 6) {
                    TextEditor(text: $ui.briefText)
                        .font(.system(size: 11.5, design: .monospaced))
                        .frame(height: 82)
                        .padding(4)
                        .background(DayBootTheme.rowTint)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(DayBootTheme.hairline))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    HStack {
                        Text("Accepts Markdown `- [ ]` bullets or `dayboot-inbox.v1` JSON.")
                            .font(.system(size: 10))
                            .foregroundStyle(DayBootTheme.inkSecondary)
                        Spacer()
                        Button("Queue Suggestions") {
                            let added = store.ingestAgentBrief(ui.briefText)
                            ui.briefStatus = added > 0 ? "Added \(added) suggestion(s) above." : "No new items found."
                            if added > 0 {
                                ui.briefText = ""
                                ui.showPasteBrief = false
                                ui.showSuggestedTray = true
                            }
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(DayBootTheme.headerBlack)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                TextField("Type a task and press Return…", text: $ui.newTaskText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(DayBootTheme.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(DayBootTheme.rowTint)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(DayBootTheme.hairline, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .onSubmit(submitNewTask)

                Button(action: submitNewTask) {
                    Label("Add", systemImage: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(DayBootTheme.headerBlack)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 0) {
                ForEach(store.currentPlan.tasks) { task in
                    HStack(spacing: 10) {
                        Image(systemName: task.isPinnedDaily ? "leaf.fill" : (task.bucket == .today ? "circle" : "tray.and.arrow.down"))
                            .font(.system(size: 11))
                            .foregroundStyle(task.isPinnedDaily ? DayBootTheme.sageInk : DayBootTheme.inkSecondary)

                        Text(task.title)
                            .font(.system(size: 13, weight: task.isPinnedDaily ? .semibold : .regular))
                            .foregroundStyle(task.bucket == .today ? DayBootTheme.inkPrimary : DayBootTheme.inkSecondary)

                        if task.isPinnedDaily {
                            Text("DAILY")
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(DayBootTheme.sageBanner.opacity(0.7))
                                .foregroundStyle(DayBootTheme.bannerSageInk)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }

                        if let provider = task.origin?.provider {
                            Text(provider)
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.white)
                                .foregroundStyle(DayBootTheme.inkSecondary)
                                .clipShape(Capsule())
                        }

                        if let url = task.origin?.safeURL {
                            Button {
                                NSWorkspace.shared.open(url)
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                                    .font(.system(size: 11))
                                    .foregroundStyle(DayBootTheme.sageInk)
                            }
                            .buttonStyle(.plain)
                            .help("Open source: \(url.absoluteString)")
                        }

                        Spacer()

                        if let tier = task.priorityTier {
                            Text(tier.label)
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(DayBootTheme.fill(for: tier))
                                .foregroundStyle(DayBootTheme.accentInk(for: tier))
                                .clipShape(Capsule())
                        }

                        if !task.isPinnedDaily {
                            Button {
                                store.updateTask(task.id) { t in
                                    t.bucket = (t.bucket == .today) ? .parked : .today
                                    if t.bucket == .parked {
                                        t.priorityTier = nil
                                        t.prioritySlotIndex = nil
                                    }
                                }
                            } label: {
                                Text(task.bucket == .today ? "Park" : "Move to Today")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(DayBootTheme.inkSecondary)
                            }
                            .buttonStyle(.plain)

                            Button {
                                store.removeTask(id: task.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10))
                                    .foregroundStyle(DayBootTheme.inkSecondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(task.title)")
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(task.isPinnedDaily ? DayBootTheme.smallTaskFill.opacity(0.55) : DayBootTheme.rowTint)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Color.white).frame(height: 1)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(DayBootTheme.hairline, lineWidth: 1))
        }
    }

    private func submitNewTask() {
        let trimmed = ui.newTaskText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.addTask(title: trimmed)
        ui.newTaskText = ""
    }

    // MARK: - Stage 4: EDIT

    private var editSection: some View {
        let todayTasks = store.currentPlan.todayDumpTasks
        let vagueTasks = todayTasks.filter { TaskClarityChecker.looksLikeProject($0.title) }

        return VStack(alignment: .leading, spacing: 10) {
            Text("Wait a sec. Make sure those are real tasks—not vague projects.")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(DayBootTheme.inkPrimary)
            Text("\"Presentation\" is hard to start; \"Design slides 1–10\" is clear. Turn items into something you can physically start today.")
                .font(.system(size: 12))
                .foregroundStyle(DayBootTheme.inkSecondary)

            if !vagueTasks.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(DayBootTheme.amberWarning)
                    Text("\(vagueTasks.count) item(s) look broad—clarify the first visible step below.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DayBootTheme.amberWarning)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(DayBootTheme.amberSoft)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            VStack(spacing: 8) {
                ForEach(todayTasks) { task in
                    let isVague = TaskClarityChecker.looksLikeProject(task.title)
                    let isExpanded = ui.selectedDumpTaskForEdit == task.id || isVague

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            TextField("Task title", text: Binding(
                                get: { task.title },
                                set: { val in
                                    if !task.isPinnedDaily {
                                        store.updateTask(task.id) { $0.title = val }
                                    }
                                }
                            ))
                            .textFieldStyle(.plain)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DayBootTheme.inkPrimary)
                            .disabled(task.isPinnedDaily)

                            if isVague {
                                Text("Project?")
                                    .font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(DayBootTheme.amberSoft)
                                    .foregroundStyle(DayBootTheme.amberWarning)
                                    .clipShape(Capsule())
                            }

                            Menu {
                                ForEach([5, 10, 15, 25, 30, 45, 60, 90, 120], id: \.self) { mins in
                                    Button("\(mins) min") {
                                        store.updateTask(task.id) { $0.estimatedMinutes = mins }
                                        if task.priorityTier == .topPriority {
                                            store.currentPlan.topPriorityDurationMinutes = mins
                                            store.save()
                                        }
                                    }
                                }
                            } label: {
                                Text("\(task.estimatedMinutes)m")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(DayBootTheme.inkPrimary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.white)
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(DayBootTheme.hairline))
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()

                            Button {
                                ui.selectedDumpTaskForEdit = (ui.selectedDumpTaskForEdit == task.id) ? nil : task.id
                            } label: {
                                Image(systemName: isExpanded ? "chevron.up" : "slider.horizontal.3")
                                    .font(.system(size: 11))
                                    .foregroundStyle(DayBootTheme.inkSecondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(isExpanded ? "Collapse details for \(task.title)" : "Edit first step for \(task.title)")
                        }

                        if isVague {
                            Text(TaskClarityChecker.suggestion(for: task.title))
                                .font(.system(size: 11))
                                .foregroundStyle(DayBootTheme.amberWarning)
                        }

                        if isExpanded {
                            HStack(spacing: 10) {
                                TextField("First visible action (under 30 seconds)", text: Binding(
                                    get: { task.firstPhysicalStep },
                                    set: { val in store.updateTask(task.id) { $0.firstPhysicalStep = val } }
                                ))
                                .textFieldStyle(.plain)
                                .font(.system(size: 11))
                                .foregroundStyle(DayBootTheme.inkPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 4))

                                TextField("Done enough when…", text: Binding(
                                    get: { task.doneEnough },
                                    set: { val in store.updateTask(task.id) { $0.doneEnough = val } }
                                ))
                                .textFieldStyle(.plain)
                                .font(.system(size: 11))
                                .foregroundStyle(DayBootTheme.inkPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                        }
                    }
                    .padding(10)
                    .background(isVague ? DayBootTheme.amberSoft.opacity(0.6) : DayBootTheme.rowTint.opacity(0.8))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
        }
    }

    // MARK: - Stage 5: PRIORITIZE

    private var prioritizeSection: some View {
        let unassigned = store.currentPlan.todayDumpTasks.filter { $0.priorityTier == nil }

        return VStack(alignment: .leading, spacing: 12) {
            Text("Choose which tasks matter most today.")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(DayBootTheme.inkPrimary)
            Text("Anything that doesn't fit in these slots probably doesn't fit in today.")
                .font(.system(size: 12))
                .foregroundStyle(DayBootTheme.inkSecondary)

            if !unassigned.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Tap a task to place it in the next open slot:")
                        .font(.system(size: 11))
                        .foregroundStyle(DayBootTheme.inkSecondary)
                    FlowChipWrap(items: unassigned.map(\.title)) { title in
                        if let task = unassigned.first(where: { $0.title == title }) {
                            store.promoteToNextOpenSlot(taskID: task.id)
                        }
                    }
                }
            }

            VStack(spacing: 0) {
                prioritySlotRow(tier: .topPriority, slot: 0)
                ForEach(0..<3, id: \.self) { slot in
                    prioritySlotRow(tier: .important, slot: slot)
                }
                ForEach(0..<5, id: \.self) { slot in
                    prioritySlotRow(tier: .smallTask, slot: slot)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(DayBootTheme.hairline, lineWidth: 1))

            if let top = store.currentPlan.topPriorityTask {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Resistance check on your top priority:")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(DayBootTheme.inkSecondary)
                        Spacer()
                        Picker("", selection: Binding(
                            get: { top.friction },
                            set: { val in store.updateTask(top.id) { $0.friction = val } }
                        )) {
                            ForEach(FrictionReason.allCases) { reason in
                                Text(reason.label).tag(reason)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .frame(maxWidth: 190)
                    }
                    if top.friction != .none {
                        Text(top.friction.nudge)
                            .font(.system(size: 11))
                            .foregroundStyle(DayBootTheme.sageInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(DayBootTheme.smallTaskFill.opacity(0.75))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
        }
    }

    private func prioritySlotRow(tier: PriorityTier, slot: Int) -> some View {
        let assigned = store.currentPlan.task(tier: tier, slot: slot)
        let choices = store.currentPlan.todayDumpTasks

        return HStack(spacing: 0) {
            Menu {
                ForEach(choices) { task in
                    Button {
                        store.assignPriority(taskID: task.id, tier: tier, slot: slot)
                    } label: {
                        Text(task.isPinnedDaily ? "🌿 \(task.title)" : task.title)
                    }
                }
                if assigned != nil {
                    Divider()
                    Button("Clear slot", role: .destructive) {
                        if let assigned {
                            store.clearPriority(taskID: assigned.id)
                        }
                    }
                }
            } label: {
                HStack {
                    if let assigned {
                        Text(assigned.title)
                            .font(.system(size: 13, weight: tier == .topPriority ? .semibold : .regular))
                            .foregroundStyle(DayBootTheme.inkPrimary)
                    } else {
                        Text("Choose a task…")
                            .font(.system(size: 12))
                            .foregroundStyle(DayBootTheme.inkSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9))
                        .foregroundStyle(DayBootTheme.inkSecondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)

            Text(tier.label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DayBootTheme.accentInk(for: tier))
                .frame(width: 140, alignment: .center)
                .padding(.vertical, 9)
                .background(DayBootTheme.fill(for: tier))
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(DayBootTheme.hairline).frame(height: 1)
        }
    }

    // MARK: - Stage 6: TIME BOX

    private var timeBoxSection: some View {
        let top = store.currentPlan.topPriorityTask
        let startMins = store.currentPlan.topPriorityStartMinutes ?? 9 * 60
        let duration = store.currentPlan.topPriorityDurationMinutes

        return VStack(alignment: .leading, spacing: 12) {
            Text("Schedule your top priority task into today.")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(DayBootTheme.inkPrimary)
            Text("Give it a real appointment on the clock so you don't have to guess when to start.")
                .font(.system(size: 12))
                .foregroundStyle(DayBootTheme.inkSecondary)

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("START TIME")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(DayBootTheme.railText)
                    DatePicker(
                        "",
                        selection: Binding(
                            get: {
                                DayBootDateHelper.dateFromDayKey(store.currentPlan.dayKey, hour: startMins / 60, minute: startMins % 60) ?? Date()
                            },
                            set: { date in
                                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                                store.currentPlan.topPriorityStartMinutes = (c.hour ?? 9) * 60 + (c.minute ?? 0)
                                store.save()
                            }
                        ),
                        displayedComponents: .hourAndMinute
                    )
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("DURATION")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(DayBootTheme.railText)
                    HStack(spacing: 6) {
                        ForEach([15, 25, 45, 60, 90], id: \.self) { mins in
                            Button("\(mins)m") {
                                store.currentPlan.topPriorityDurationMinutes = mins
                                store.save()
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(duration == mins ? DayBootTheme.headerBlack : DayBootTheme.rowTint)
                            .foregroundStyle(duration == mins ? .white : DayBootTheme.inkPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer()

                if top != nil {
                    Button(action: exportICS) {
                        Label("Add to Calendar", systemImage: "calendar.badge.plus")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(DayBootTheme.topPriorityFill)
                            .foregroundStyle(DayBootTheme.accentInk(for: .topPriority))
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                }
            }

            dayTimelineBar(startMinutes: startMins, duration: duration, title: top?.title ?? "Top Priority")

            HStack(spacing: 10) {
                Image(systemName: "clock.badge.exclamationmark")
                    .font(.system(size: 12))
                    .foregroundStyle(DayBootTheme.inkSecondary)
                TextField("Optional: upcoming appointment to guard (stops waiting mode)…", text: $store.currentPlan.waitingEventLabel)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(DayBootTheme.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(DayBootTheme.rowTint)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .onChange(of: store.currentPlan.waitingEventLabel) { _, _ in store.save() }

                if !store.currentPlan.waitingEventLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    DatePicker(
                        "",
                        selection: Binding(
                            get: {
                                let wm = store.currentPlan.waitingEventStartMinutes ?? (14 * 60)
                                return DayBootDateHelper.dateFromDayKey(store.currentPlan.dayKey, hour: wm / 60, minute: wm % 60) ?? Date()
                            },
                            set: { d in
                                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                                store.currentPlan.waitingEventStartMinutes = (c.hour ?? 14) * 60 + (c.minute ?? 0)
                                store.save()
                            }
                        ),
                        displayedComponents: .hourAndMinute
                    )
                    .labelsHidden()
                }
            }
        }
    }

    private func dayTimelineBar(startMinutes: Int, duration: Int, title: String) -> some View {
        let dayStart = 6 * 60
        let dayEnd = 22 * 60
        let span = CGFloat(dayEnd - dayStart)
        let clampedStart = CGFloat(max(dayStart, min(dayEnd - 15, startMinutes)) - dayStart)
        let clampedDur = CGFloat(min(duration, dayEnd - max(dayStart, startMinutes)))

        return GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(DayBootTheme.rowTint)

                ForEach([6, 9, 12, 15, 18, 21], id: \.self) { hr in
                    let x = (CGFloat(hr * 60 - dayStart) / span) * w
                    VStack(spacing: 2) {
                        Rectangle().fill(DayBootTheme.hairline).frame(width: 1, height: 18)
                        Text(hr == 12 ? "12p" : hr < 12 ? "\(hr)a" : "\(hr - 12)p")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(DayBootTheme.railText)
                    }
                    .offset(x: max(4, min(w - 22, x - 8)))
                }

                let blockX = (clampedStart / span) * w
                let blockW = max(28, (clampedDur / span) * w)
                RoundedRectangle(cornerRadius: 5)
                    .fill(DayBootTheme.topPriorityFill)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(DayBootTheme.coralClosing, lineWidth: 1))
                    .overlay {
                        Text(title)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(DayBootTheme.accentInk(for: .topPriority))
                            .lineLimit(1)
                            .padding(.horizontal, 4)
                    }
                    .frame(width: blockW, height: 22)
                    .offset(x: blockX, y: -7)
            }
        }
        .frame(height: 36)
    }

    private func exportICS() {
        guard let ics = store.generateTopPriorityICS() else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DayBoot-TopPriority.ics")
        do {
            try ics.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(url)
            store.currentPlan.calendarExported = true
            store.save()
            ui.icsMessage = "Opened your Top Priority time box in Calendar."
        } catch {
            ui.icsMessage = "Could not create calendar file: \(error.localizedDescription)"
        }
        ui.showICSAlert = true
    }

    // MARK: - Stage 7: SELF CARE

    private var selfCareSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What is one small thing you're going to do for yourself today?")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(DayBootTheme.inkPrimary)

            TextField("e.g. 10-minute walk without my phone…", text: $store.currentPlan.selfCare)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(DayBootTheme.inkPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(DayBootTheme.rowTint)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .onChange(of: store.currentPlan.selfCare) { _, _ in store.save() }

            VStack(alignment: .leading, spacing: 5) {
                Text("Quick-pick from your Dopamenu:")
                    .font(.system(size: 11))
                    .foregroundStyle(DayBootTheme.inkSecondary)
                FlowChipWrap(items: store.settings.dopamenuItems) { item in
                    store.currentPlan.selfCare = item
                    store.save()
                }
            }
        }
    }

    // MARK: - Stage 8: CLOSING

    private var closingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What is your mantra or reminder to keep in mind today?")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(DayBootTheme.inkPrimary)

            TextField("e.g. Consistency follows support, not pressure.", text: $store.currentPlan.mantra)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(DayBootTheme.inkPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(DayBootTheme.rowTint)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .onChange(of: store.currentPlan.mantra) { _, _ in store.save() }

            FlowChipWrap(items: FieldGuideData.mantras) { item in
                store.currentPlan.mantra = item
                store.save()
            }
        }
    }
}

struct FlowChipWrap: View {
    let items: [String]
    let onTap: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.self) { item in
                Button {
                    onTap(item)
                } label: {
                    Text(item)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DayBootTheme.inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(DayBootTheme.rowTint)
                        .overlay(RoundedRectangle(cornerRadius: 99).stroke(DayBootTheme.hairline, lineWidth: 1))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 600
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += lineHeight + spacing
                lineHeight = 0
            }
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += lineHeight + spacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
