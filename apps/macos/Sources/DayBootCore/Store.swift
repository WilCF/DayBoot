import Foundation
import Combine

public enum DayBootImportError: LocalizedError {
    case invalidJSON
    case missingOrEmptyPlans
    case invalidResetHour
    case invalidDayKey(String)

    public var errorDescription: String? {
        switch self {
        case .invalidJSON:
            return "File is not a valid DayBoot JSON backup."
        case .missingOrEmptyPlans:
            return "Backup file must contain a valid 'plans' object."
        case .invalidResetHour:
            return "Backup 'resetHour' must be between 0 and 11."
        case .invalidDayKey(let key):
            return "Backup contains an invalid date key: \(key)."
        }
    }
}

@MainActor
public final class DayBootStore: ObservableObject {
    @Published public var currentPlan: DayPlan
    @Published public var history: [DayPlan] = []
    @Published public var sideQuests: [SideQuestItem] = []
    @Published public var settings: AppSettings = AppSettings()
    @Published public var isBlockerActive: Bool = false

    private let baseDirectory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    private var stateURL: URL { baseDirectory.appendingPathComponent("state.json") }

    private struct PersistedState: Codable {
        var schemaVersion: Int?
        var plans: [String: DayPlan]
        var sideQuests: [SideQuestItem]
        var settings: AppSettings
    }

    private var plansByDay: [String: DayPlan] = [:]

    public init(directory: URL? = nil, now: Date = Date()) {
        if let directory {
            self.baseDirectory = directory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.baseDirectory = appSupport.appendingPathComponent("DayBoot", isDirectory: true)
        }

        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder.dateEncodingStrategy = .iso8601

        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601

        let key = DayBootDateHelper.dayKey(for: now, resetHour: 4)
        self.currentPlan = DayPlan(dayKey: key, sheetTitle: DayBootDateHelper.defaultSheetTitle(for: now))

        load(now: now)
    }

    // MARK: - Persistence & Rollover

    public func load(now: Date = Date()) {
        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)

        if let data = try? Data(contentsOf: stateURL),
           let state = try? decoder.decode(PersistedState.self, from: data) {
            self.plansByDay = state.plans
            self.sideQuests = state.sideQuests
            self.settings = state.settings
        }

        ensureCurrentDayPlan(now: now)
        rebuildHistory()
    }

    public func save() {
        plansByDay[currentPlan.dayKey] = currentPlan
        let state = PersistedState(
            schemaVersion: 1,
            plans: plansByDay,
            sideQuests: sideQuests,
            settings: settings
        )
        do {
            try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
            let data = try encoder.encode(state)
            try data.write(to: stateURL, options: .atomic)
        } catch {
            // Non-fatal; in-memory state stays usable
        }
        rebuildHistory()
    }

    // MARK: - Cross-Device JSON Backup / Restore (Schema v1 boundary validation)

    public func exportBackupJSON() -> Data? {
        plansByDay[currentPlan.dayKey] = currentPlan
        let state = PersistedState(
            schemaVersion: 1,
            plans: plansByDay,
            sideQuests: sideQuests,
            settings: settings
        )
        return try? encoder.encode(state)
    }

    public func importBackupJSON(_ data: Data, now: Date = Date()) throws {
        let decoded: PersistedState
        do {
            decoded = try decoder.decode(PersistedState.self, from: data)
        } catch {
            throw DayBootImportError.invalidJSON
        }

        if decoded.settings.resetHour < 0 || decoded.settings.resetHour > 11 {
            throw DayBootImportError.invalidResetHour
        }
        for key in decoded.plans.keys {
            let valid = key.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil
            if !valid {
                throw DayBootImportError.invalidDayKey(key)
            }
        }
        if decoded.plans.isEmpty {
            throw DayBootImportError.missingOrEmptyPlans
        }

        self.plansByDay = decoded.plans
        self.sideQuests = decoded.sideQuests
        self.settings = decoded.settings
        ensureCurrentDayPlan(now: now)
        save()
    }

    @discardableResult
    public func ensureCurrentDayPlan(now: Date = Date()) -> Bool {
        let key = DayBootDateHelper.dayKey(for: now, resetHour: settings.resetHour)
        let rolledOver = currentPlan.dayKey != key

        if let existing = plansByDay[key] {
            currentPlan = existing
        } else {
            let suggestedStart = DayBootDateHelper.nextQuarterHour(from: now)
            let comps = Calendar.current.dateComponents([.hour, .minute], from: suggestedStart)
            let startMinutes = (comps.hour ?? 9) * 60 + (comps.minute ?? 0)
            let plan = DayPlan(
                dayKey: key,
                sheetTitle: DayBootDateHelper.defaultSheetTitle(for: now),
                topPriorityStartMinutes: startMinutes,
                topPriorityDurationMinutes: 45
            )
            currentPlan = plan
            plansByDay[key] = plan
        }

        ensurePinnedDailyHabits()
        if rolledOver || !FileManager.default.fileExists(atPath: stateURL.path) {
            save()
        }
        return rolledOver
    }

    public var needsDailyBoot: Bool {
        settings.strictBlockerEnabled && !currentPlan.isLockedComplete
    }

    public var previousDayPlan: DayPlan? {
        guard let prevKey = plansByDay.keys.filter({ $0 < currentPlan.dayKey }).sorted(by: >).first else {
            return nil
        }
        return plansByDay[prevKey]
    }

    public var previousDayUnfinishedTasks: [DayTask] {
        guard let prevPlan = previousDayPlan else { return [] }
        let pinnedLower = Set(settings.pinnedDailyHabits.map { $0.lowercased() } + ["meditate"])
        return prevPlan.tasks.filter {
            !$0.isCompleted &&
            $0.bucket == .today &&
            !pinnedLower.contains($0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        }
    }

    public var openSideQuests: [SideQuestItem] {
        sideQuests.filter { $0.promotedToDayKey == nil }
    }

    public var meditateDaysCount: Int {
        plansByDay.values.filter { $0.meditateCompleted }.count
    }

    public var totalCompletedDays: Int {
        plansByDay.values.filter { $0.completedAt != nil }.count
    }

    private func rebuildHistory() {
        history = plansByDay.values.sorted { $0.dayKey > $1.dayKey }
    }

    // MARK: - Guarantee 'meditate' + custom pinned daily habits every day

    public func ensurePinnedDailyHabits() {
        var required = settings.pinnedDailyHabits
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !required.contains(where: { $0.lowercased() == "meditate" }) {
            required.insert("meditate", at: 0)
        }

        for habit in required {
            let exists = currentPlan.tasks.contains {
                $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == habit.lowercased()
            }
            if !exists {
                let openSlot = (0..<PriorityTier.smallTask.maxSlots).first {
                    currentPlan.task(tier: .smallTask, slot: $0) == nil
                }
                let isMed = habit.lowercased() == "meditate"
                let task = DayTask(
                    title: habit,
                    isPinnedDaily: true,
                    bucket: .today,
                    priorityTier: openSlot != nil ? .smallTask : nil,
                    prioritySlotIndex: openSlot,
                    firstPhysicalStep: isMed ? "Sit down, start timer, close eyes" : "",
                    doneEnough: isMed ? "Completed breathing session (even 2 minutes counts)" : "",
                    estimatedMinutes: isMed ? 10 : 15
                )
                currentPlan.tasks.insert(task, at: isMed ? 0 : currentPlan.tasks.count)
            }
        }
    }

    public func addPinnedHabit(_ title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard !settings.pinnedDailyHabits.contains(where: { $0.lowercased() == trimmed.lowercased() }) else { return }
        settings.pinnedDailyHabits.append(trimmed)
        ensurePinnedDailyHabits()
        save()
    }

    public func removePinnedHabit(_ title: String) {
        if title.lowercased() == "meditate" { return }
        settings.pinnedDailyHabits.removeAll(where: { $0.lowercased() == title.lowercased() })
        save()
    }

    // MARK: - Stage Actions

    public func completeBreath() {
        currentPlan.breathsCompleted = min(3, currentPlan.breathsCompleted + 1)
        if currentPlan.breathsCompleted >= 3 {
            currentPlan.ritualDone = true
        }
        save()
    }

    public func markRitualDone() {
        currentPlan.breathsCompleted = 3
        currentPlan.ritualDone = true
        save()
    }

    public func resetRitual() {
        currentPlan.breathsCompleted = 0
        currentPlan.ritualDone = false
        save()
    }

    public func addTask(title: String, bucket: TaskBucket = .today) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if trimmed.lowercased() == "meditate" && currentPlan.hasMeditate { return }
        let task = DayTask(title: trimmed, bucket: bucket)
        currentPlan.tasks.append(task)
        save()
    }

    public func importCarryoverTask(_ task: DayTask) {
        let exists = currentPlan.tasks.contains {
            $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ==
            task.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        guard !exists else { return }
        let fresh = DayTask(
            title: task.title,
            bucket: .today,
            firstPhysicalStep: task.firstPhysicalStep,
            doneEnough: task.doneEnough,
            estimatedMinutes: task.estimatedMinutes,
            friction: task.friction
        )
        currentPlan.tasks.append(fresh)
        save()
    }

    public func removeTask(id: UUID) {
        guard let idx = currentPlan.tasks.firstIndex(where: { $0.id == id }) else { return }
        if currentPlan.tasks[idx].isPinnedDaily { return }
        currentPlan.tasks.remove(at: idx)
        save()
    }

    public func toggleComplete(id: UUID) {
        guard let idx = currentPlan.tasks.firstIndex(where: { $0.id == id }) else { return }
        currentPlan.tasks[idx].isCompleted.toggle()
        save()
    }

    public func updateTask(_ id: UUID, mutate: (inout DayTask) -> Void) {
        guard let idx = currentPlan.tasks.firstIndex(where: { $0.id == id }) else { return }
        mutate(&currentPlan.tasks[idx])
        save()
    }

    public func assignPriority(taskID: UUID, tier: PriorityTier, slot: Int) {
        guard let targetIdx = currentPlan.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        for i in currentPlan.tasks.indices {
            if currentPlan.tasks[i].priorityTier == tier && currentPlan.tasks[i].prioritySlotIndex == slot {
                currentPlan.tasks[i].priorityTier = nil
                currentPlan.tasks[i].prioritySlotIndex = nil
            }
        }
        currentPlan.tasks[targetIdx].bucket = .today
        currentPlan.tasks[targetIdx].priorityTier = tier
        currentPlan.tasks[targetIdx].prioritySlotIndex = slot

        if tier == .topPriority && currentPlan.topPriorityStartMinutes == nil {
            let next = DayBootDateHelper.nextQuarterHour()
            let comps = Calendar.current.dateComponents([.hour, .minute], from: next)
            currentPlan.topPriorityStartMinutes = (comps.hour ?? 9) * 60 + (comps.minute ?? 0)
        }
        save()
    }

    public func promoteToNextOpenSlot(taskID: UUID, preferredTier: PriorityTier? = nil) {
        let tiers: [PriorityTier] = preferredTier.map { [$0] } ?? [.topPriority, .important, .smallTask]
        for tier in tiers {
            for slot in 0..<tier.maxSlots {
                if currentPlan.task(tier: tier, slot: slot) == nil {
                    assignPriority(taskID: taskID, tier: tier, slot: slot)
                    return
                }
            }
        }
    }

    public func clearPriority(taskID: UUID) {
        guard let idx = currentPlan.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        currentPlan.tasks[idx].priorityTier = nil
        currentPlan.tasks[idx].prioritySlotIndex = nil
        save()
    }

    public func addSideQuest(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        sideQuests.insert(SideQuestItem(text: trimmed), at: 0)
        save()
    }

    public func promoteSideQuestToToday(_ id: UUID) {
        guard let idx = sideQuests.firstIndex(where: { $0.id == id }) else { return }
        let text = sideQuests[idx].text
        sideQuests[idx].promotedToDayKey = currentPlan.dayKey
        addTask(title: text, bucket: .today)
        save()
    }

    public func deleteSideQuest(_ id: UUID) {
        sideQuests.removeAll(where: { $0.id == id })
        save()
    }

    public func saveShutdown(whereIStopped: String, nextFirstStep: String, oneWin: String) {
        currentPlan.shutdown = EveningShutdown(
            whereIStopped: whereIStopped.trimmingCharacters(in: .whitespacesAndNewlines),
            nextFirstStep: nextFirstStep.trimmingCharacters(in: .whitespacesAndNewlines),
            oneWin: oneWin.trimmingCharacters(in: .whitespacesAndNewlines),
            completedAt: Date()
        )
        save()
    }

    // MARK: - Readiness & Completion

    public func readinessChecklist() -> [ReadinessItem] {
        let hasRitual = currentPlan.ritualDone
        let nonMeditateTodayCount = currentPlan.todayDumpTasks.filter {
            $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != "meditate"
        }.count
        let hasDump = currentPlan.hasMeditate && (!settings.requireSecondDumpTask || nonMeditateTodayCount >= 1)
        let hasTopPriority = currentPlan.topPriorityTask != nil
        let importantCount = currentPlan.tasks.filter { $0.priorityTier == .important }.count
        let needsImportant = settings.requireImportantTask && currentPlan.capacity != .low
        let hasImportant = !needsImportant || importantCount >= 1
        let hasTimeBox = currentPlan.topPriorityStartMinutes != nil && currentPlan.topPriorityDurationMinutes >= 5
        let hasSelfCare = !currentPlan.selfCare.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasMantra = !currentPlan.mantra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        var items: [ReadinessItem] = [
            ReadinessItem(id: "ritual", label: "3 deep breaths ritual", satisfied: hasRitual, stageKey: "ritual"),
            ReadinessItem(
                id: "dump",
                label: settings.requireSecondDumpTask ? "Brain dump (meditate + at least 1 task)" : "Brain dump (includes meditate)",
                satisfied: hasDump,
                stageKey: "dump"
            ),
            ReadinessItem(id: "top", label: "Choose 1 top priority", satisfied: hasTopPriority, stageKey: "prioritize")
        ]

        if needsImportant {
            items.append(ReadinessItem(id: "important", label: "Pick at least 1 important/urgent task", satisfied: hasImportant, stageKey: "prioritize"))
        }

        items.append(contentsOf: [
            ReadinessItem(id: "timebox", label: "Time-box your top priority", satisfied: hasTimeBox, stageKey: "timebox"),
            ReadinessItem(id: "selfcare", label: "One self-care intention", satisfied: hasSelfCare, stageKey: "selfcare"),
            ReadinessItem(id: "mantra", label: "Closing mantra", satisfied: hasMantra, stageKey: "closing")
        ])

        return items
    }

    public var canCompleteBoot: Bool {
        readinessChecklist().allSatisfy(\.satisfied)
    }

    public func completeDailyBoot() {
        guard canCompleteBoot else { return }
        currentPlan.completedAt = Date()
        currentPlan.bypassedEmergency = false
        isBlockerActive = false
        save()
    }

    public func emergencyUnlock() {
        currentPlan.bypassedEmergency = true
        isBlockerActive = false
        save()
    }

    public func reopenTodayBoot() {
        currentPlan.completedAt = nil
        currentPlan.bypassedEmergency = false
        isBlockerActive = true
        save()
    }

    // MARK: - Calendar (.ics) Export for Time Box

    public func generateTopPriorityICS() -> String? {
        guard let top = currentPlan.topPriorityTask,
              let startMins = currentPlan.topPriorityStartMinutes else {
            return nil
        }
        let hour = startMins / 60
        let minute = startMins % 60
        guard let startDate = DayBootDateHelper.dateFromDayKey(currentPlan.dayKey, hour: hour, minute: minute),
              let endDate = Calendar.current.date(byAdding: .minute, value: currentPlan.topPriorityDurationMinutes, to: startDate) else {
            return nil
        }

        let fmt = DateFormatter()
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyyMMdd'T'HHmmss'Z'"

        let uid = "\(top.id.uuidString)@dayboot.local"
        let descParts = [
            top.firstPhysicalStep.isEmpty ? nil : "First physical step: \(top.firstPhysicalStep)",
            top.doneEnough.isEmpty ? nil : "Done enough: \(top.doneEnough)",
            currentPlan.mantra.isEmpty ? nil : "Today's mantra: \(currentPlan.mantra)"
        ].compactMap { $0 }

        let description = descParts.joined(separator: "\n")
        return [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//DayBoot//Daily Time Box//EN",
            "BEGIN:VEVENT",
            "UID:\(uid)",
            "DTSTAMP:\(fmt.string(from: Date()))",
            "DTSTART:\(fmt.string(from: startDate))",
            "DTEND:\(fmt.string(from: endDate))",
            "SUMMARY:★ \(escapeICS(top.title))",
            "DESCRIPTION:\(escapeICS(description))",
            "END:VEVENT",
            "END:VCALENDAR"
        ].joined(separator: "\r\n")
    }

    private func escapeICS(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: "\n", with: "\\n")
    }
}
