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

public struct InboxIngestReport: Equatable, Sendable {
    public var processed: Int = 0
    public var rejected: Int = 0
    public var duplicates: Int = 0
    public init(processed: Int = 0, rejected: Int = 0, duplicates: Int = 0) {
        self.processed = processed
        self.rejected = rejected
        self.duplicates = duplicates
    }
}

@MainActor
public final class DayBootStore: ObservableObject {
    @Published public var currentPlan: DayPlan
    @Published public var history: [DayPlan] = []
    @Published public var sideQuests: [SideQuestItem] = []
    @Published public var settings: AppSettings = AppSettings()
    @Published public var isBlockerActive: Bool = false
    @Published public var lastSyncStatus: String = ""

    public let baseDirectory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    private var stateURL: URL { baseDirectory.appendingPathComponent("state.json") }
    public var exportDirectoryURL: URL { baseDirectory.appendingPathComponent("export", isDirectory: true) }
    public var inboxDirectoryURL: URL { baseDirectory.appendingPathComponent("inbox", isDirectory: true) }
    public var todayJSONURL: URL { exportDirectoryURL.appendingPathComponent("today.json") }
    public var todayMarkdownURL: URL { exportDirectoryURL.appendingPathComponent("TODAY.md") }

    private struct PersistedState: Codable {
        var schemaVersion: Int?
        var plans: [String: DayPlan]
        var sideQuests: [SideQuestItem]
        var settings: AppSettings
    }

    private struct TodayExport: Codable {
        var schemaVersion: Int
        var dayKey: String
        var sheetTitle: String
        var capacity: String
        var isUnlocked: Bool
        var topPriority: ExportTask?
        var important: [ExportTask]
        var smallTasks: [ExportTask]
        var unprioritizedDump: [ExportTask]
        var suggestedCount: Int
        var parkedSideQuests: [ExportSideQuest]
        var waitingEvent: String?
        var selfCare: String?
        var mantra: String?
        var bodyNeeds: BodyNeedsCheck?
        var shutdown: EveningShutdown?
        var updatedAt: String
    }

    private struct ExportTask: Codable {
        var id: String
        var title: String
        var isCompleted: Bool
        var isPinnedDaily: Bool
        var firstPhysicalStep: String?
        var doneEnough: String?
        var estimatedMinutes: Int
        var origin: TaskOrigin?
    }

    private struct ExportSideQuest: Codable {
        var id: String
        var text: String
        var origin: TaskOrigin?
    }

    private var plansByDay: [String: DayPlan] = [:]
    private let maxInboxFileBytes = 256 * 1024
    private let allowedOps: Set<String> = ["propose_task", "park_side_quest", "complete_task", "save_shutdown_note"]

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
        let fm = FileManager.default
        try? fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: exportDirectoryURL, withIntermediateDirectories: true)
        try? fm.createDirectory(at: inboxDirectoryURL, withIntermediateDirectories: true)

        if let data = try? Data(contentsOf: stateURL),
           let state = try? decoder.decode(PersistedState.self, from: data) {
            self.plansByDay = state.plans
            self.sideQuests = state.sideQuests
            self.settings = state.settings
        }

        ensureCurrentDayPlan(now: now)
        _ = ingestInbox(now: now)
        writeAgentExports()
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
        writeAgentExports()
        rebuildHistory()
    }

    // MARK: - Agent Outbox Exports (Single-Writer: today.json + TODAY.md)

    public func renderTodayMarkdown() -> String {
        let includePrivate = settings.exportPrivateReflections
        var lines: [String] = [
            "# DayBoot — \(currentPlan.sheetTitle)",
            "",
            "- **Date:** \(currentPlan.dayKey)",
            "- **Capacity:** \(currentPlan.capacity.title)",
            "- **Morning sheet:** \(currentPlan.isLockedComplete ? "Completed" : "In progress")"
        ]

        if let start = currentPlan.topPriorityStartMinutes {
            let hr = start / 60
            let min = start % 60
            lines.append(String(format: "- **Top Priority time box:** %02d:%02d (%d min)", hr, min, currentPlan.topPriorityDurationMinutes))
        }
        if !currentPlan.waitingEventLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("- **Guarded appointment:** \(currentPlan.waitingEventLabel)")
        }

        lines.append("")
        lines.append("## Top Priority")
        if let top = currentPlan.topPriorityTask {
            lines.append(formatMarkdownTask(top))
        } else {
            lines.append("_Not chosen yet._")
        }

        let importants = currentPlan.prioritizedTasks.filter { $0.priorityTier == .important }
        if !importants.isEmpty {
            lines.append("")
            lines.append("## Important or Urgent")
            importants.forEach { lines.append(formatMarkdownTask($0)) }
        }

        let smalls = currentPlan.prioritizedTasks.filter { $0.priorityTier == .smallTask }
        if !smalls.isEmpty {
            lines.append("")
            lines.append("## Small Tasks")
            smalls.forEach { lines.append(formatMarkdownTask($0)) }
        }

        let unprioritized = currentPlan.todayDumpTasks.filter { $0.priorityTier == nil }
        if !unprioritized.isEmpty {
            lines.append("")
            lines.append("## Unprioritized Dump")
            unprioritized.forEach { lines.append(formatMarkdownTask($0)) }
        }

        if !currentPlan.inboxSuggestions.isEmpty {
            lines.append("")
            lines.append("## Suggested From Tools (\(currentPlan.inboxSuggestions.count))")
            for s in currentPlan.inboxSuggestions {
                let tag = s.origin.map { " [\($0.provider)]" } ?? ""
                lines.append("- \(s.title)\(tag)")
            }
        }

        if !openSideQuests.isEmpty {
            lines.append("")
            lines.append("## Parked Side Quests")
            for q in openSideQuests {
                lines.append("- \(q.text)")
            }
        }

        if includePrivate {
            lines.append("")
            lines.append("## Private Reflections (Opt-in)")
            if !currentPlan.selfCare.isEmpty { lines.append("- **Self care:** \(currentPlan.selfCare)") }
            if !currentPlan.mantra.isEmpty { lines.append("- **Mantra:** \(currentPlan.mantra)") }
            if let sh = currentPlan.shutdown, !sh.isEmpty {
                if !sh.whereIStopped.isEmpty { lines.append("- **Stopped at:** \(sh.whereIStopped)") }
                if !sh.nextFirstStep.isEmpty { lines.append("- **Next first step:** \(sh.nextFirstStep)") }
                if !sh.oneWin.isEmpty { lines.append("- **One win:** \(sh.oneWin)") }
            }
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private func formatMarkdownTask(_ t: DayTask) -> String {
        let box = t.isCompleted ? "[x]" : "[ ]"
        let provider = t.origin.map { " `[\($0.provider)]`" } ?? ""
        var line = "- \(box) **\(t.title)** (\(t.estimatedMinutes)m)\(provider)"
        if !t.firstPhysicalStep.isEmpty { line += "\n  - First step: \(t.firstPhysicalStep)" }
        if !t.doneEnough.isEmpty { line += "\n  - Done enough: \(t.doneEnough)" }
        if let url = t.origin?.safeURL { line += "\n  - Source: \(url.absoluteString)" }
        return line
    }

    private func toExportTask(_ t: DayTask) -> ExportTask {
        ExportTask(
            id: t.id.uuidString,
            title: t.title,
            isCompleted: t.isCompleted,
            isPinnedDaily: t.isPinnedDaily,
            firstPhysicalStep: t.firstPhysicalStep.isEmpty ? nil : t.firstPhysicalStep,
            doneEnough: t.doneEnough.isEmpty ? nil : t.doneEnough,
            estimatedMinutes: t.estimatedMinutes,
            origin: t.origin
        )
    }

    public func writeAgentExports() {
        let includePrivate = settings.exportPrivateReflections
        let iso = ISO8601DateFormatter()
        let payload = TodayExport(
            schemaVersion: 1,
            dayKey: currentPlan.dayKey,
            sheetTitle: currentPlan.sheetTitle,
            capacity: currentPlan.capacity.rawValue,
            isUnlocked: currentPlan.isLockedComplete,
            topPriority: currentPlan.topPriorityTask.map(toExportTask),
            important: currentPlan.prioritizedTasks.filter { $0.priorityTier == .important }.map(toExportTask),
            smallTasks: currentPlan.prioritizedTasks.filter { $0.priorityTier == .smallTask }.map(toExportTask),
            unprioritizedDump: currentPlan.todayDumpTasks.filter { $0.priorityTier == nil }.map(toExportTask),
            suggestedCount: currentPlan.inboxSuggestions.count,
            parkedSideQuests: openSideQuests.map { ExportSideQuest(id: $0.id.uuidString, text: $0.text, origin: $0.origin) },
            waitingEvent: currentPlan.waitingEventLabel.isEmpty ? nil : currentPlan.waitingEventLabel,
            selfCare: includePrivate && !currentPlan.selfCare.isEmpty ? currentPlan.selfCare : nil,
            mantra: includePrivate && !currentPlan.mantra.isEmpty ? currentPlan.mantra : nil,
            bodyNeeds: includePrivate ? currentPlan.bodyNeeds : nil,
            shutdown: includePrivate ? currentPlan.shutdown : nil,
            updatedAt: iso.string(from: Date())
        )

        guard let jsonData = try? encoder.encode(payload),
              let mdData = renderTodayMarkdown().data(using: .utf8) else { return }

        var targets: [URL] = [exportDirectoryURL]
        if let custom = settings.syncFolderPath?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            targets.append(URL(fileURLWithPath: custom, isDirectory: true))
        }

        let fm = FileManager.default
        for dir in targets {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try? jsonData.write(to: dir.appendingPathComponent("today.json"), options: .atomic)
            try? mdData.write(to: dir.appendingPathComponent("TODAY.md"), options: .atomic)
            if dir != exportDirectoryURL {
                try? fm.createDirectory(at: dir.appendingPathComponent("inbox", isDirectory: true), withIntermediateDirectories: true)
            }
        }
    }

    // MARK: - Append-Only Inbox Ingestor (dayboot-inbox.v1)

    @discardableResult
    public func ingestInbox(now: Date = Date()) -> InboxIngestReport {
        var report = InboxIngestReport()
        var inboxDirs: [URL] = [inboxDirectoryURL]
        if let custom = settings.syncFolderPath?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            let mirrorInbox = URL(fileURLWithPath: custom, isDirectory: true).appendingPathComponent("inbox", isDirectory: true)
            if mirrorInbox.standardizedFileURL != inboxDirectoryURL.standardizedFileURL {
                inboxDirs.append(mirrorInbox)
            }
        }

        let fm = FileManager.default
        var changed = false

        for dir in inboxDirs {
            guard fm.fileExists(atPath: dir.path) else { continue }
            let processedDir = dir.appendingPathComponent("processed", isDirectory: true)
            let rejectedDir = dir.appendingPathComponent("rejected", isDirectory: true)

            guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) else {
                continue
            }

            let jsonFiles = files
                .filter { $0.pathExtension.lowercased() == "json" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }

            for fileURL in jsonFiles {
                let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                if size <= 0 || size > maxInboxFileBytes {
                    moveFile(fileURL, into: rejectedDir)
                    report.rejected += 1
                    continue
                }

                guard let data = try? Data(contentsOf: fileURL),
                      let event = try? decoder.decode(InboxEvent.self, from: data),
                      event.schemaVersion == 1,
                      allowedOps.contains(event.op),
                      DayBootURIValidator.isSafe(event.origin?.uri) else {
                    moveFile(fileURL, into: rejectedDir)
                    report.rejected += 1
                    continue
                }

                let outcome = applyInboxEvent(event, now: now)
                switch outcome {
                case .applied:
                    report.processed += 1
                    changed = true
                    moveFile(fileURL, into: processedDir)
                case .duplicate:
                    report.duplicates += 1
                    moveFile(fileURL, into: processedDir)
                case .rejected:
                    report.rejected += 1
                    moveFile(fileURL, into: rejectedDir)
                }
            }
        }

        if changed {
            save()
        }
        if report.processed > 0 || report.rejected > 0 {
            lastSyncStatus = "Synced \(report.processed) event(s)" + (report.rejected > 0 ? ", rejected \(report.rejected)" : "")
        }
        return report
    }

    private enum ApplyOutcome {
        case applied, duplicate, rejected
    }

    private func applyInboxEvent(_ event: InboxEvent, now: Date) -> ApplyOutcome {
        if currentPlan.processedEventIds.contains(event.eventId) {
            return .duplicate
        }

        let safeOrigin: TaskOrigin? = event.origin.map { orig in
            TaskOrigin(
                kind: orig.kind,
                provider: String(orig.provider.prefix(64)),
                externalId: orig.externalId.map { String($0.prefix(256)) },
                uri: DayBootURIValidator.isSafe(orig.uri) ? orig.uri : nil,
                contextHint: orig.contextHint.map { String($0.prefix(280)) },
                syncedAt: orig.syncedAt ?? now
            )
        }

        switch event.op {
        case "propose_task":
            guard let rawTitle = event.title?.trimmingCharacters(in: .whitespacesAndNewlines), !rawTitle.isEmpty else {
                return .rejected
            }
            let title = String(rawTitle.prefix(240))
            // Deduplicate by (provider, externalId) when present
            if let extId = safeOrigin?.externalId, let provider = safeOrigin?.provider {
                let existsInTasks = currentPlan.tasks.contains { $0.origin?.provider == provider && $0.origin?.externalId == extId }
                let existsInInbox = currentPlan.inboxSuggestions.contains { $0.origin?.provider == provider && $0.origin?.externalId == extId }
                if existsInTasks || existsInInbox {
                    currentPlan.processedEventIds.append(event.eventId)
                    return .duplicate
                }
            } else if currentPlan.inboxSuggestions.contains(where: { $0.title.lowercased() == title.lowercased() }) ||
                      currentPlan.tasks.contains(where: { $0.title.lowercased() == title.lowercased() }) {
                currentPlan.processedEventIds.append(event.eventId)
                return .duplicate
            }

            let suggestion = InboxSuggestion(
                id: event.eventId,
                title: title,
                firstPhysicalStep: event.firstPhysicalStep ?? "",
                doneEnough: event.doneEnough ?? "",
                estimatedMinutes: max(1, min(720, event.estimatedMinutes ?? 30)),
                createdAt: now,
                origin: safeOrigin
            )
            currentPlan.inboxSuggestions.append(suggestion)

        case "park_side_quest":
            guard let rawText = event.title?.trimmingCharacters(in: .whitespacesAndNewlines), !rawText.isEmpty else {
                return .rejected
            }
            sideQuests.insert(SideQuestItem(text: String(rawText.prefix(240)), createdAt: now, origin: safeOrigin), at: 0)

        case "complete_task":
            if let taskId = event.taskId, let uuid = UUID(uuidString: taskId),
               let idx = currentPlan.tasks.firstIndex(where: { $0.id == uuid }) {
                currentPlan.tasks[idx].isCompleted = true
            } else if let extId = safeOrigin?.externalId,
                      let idx = currentPlan.tasks.firstIndex(where: { $0.origin?.externalId == extId && $0.origin?.provider == safeOrigin?.provider }) {
                currentPlan.tasks[idx].isCompleted = true
            } else if let title = event.title?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !title.isEmpty,
                      let idx = currentPlan.tasks.firstIndex(where: { $0.title.lowercased() == title || $0.title.lowercased().contains(title) }) {
                currentPlan.tasks[idx].isCompleted = true
            } else {
                return .rejected
            }

        case "save_shutdown_note":
            var existing = currentPlan.shutdown ?? EveningShutdown()
            if let s = event.whereIStopped, !s.isEmpty { existing.whereIStopped = s }
            if let n = event.nextFirstStep, !n.isEmpty { existing.nextFirstStep = n }
            if let w = event.oneWin, !w.isEmpty { existing.oneWin = w }
            existing.completedAt = now
            currentPlan.shutdown = existing

        default:
            return .rejected
        }

        currentPlan.processedEventIds.append(event.eventId)
        if currentPlan.processedEventIds.count > 500 {
            currentPlan.processedEventIds = Array(currentPlan.processedEventIds.suffix(500))
        }
        return .applied
    }

    private func moveFile(_ url: URL, into folder: URL) {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var dest = folder.appendingPathComponent(url.lastPathComponent)
        if fm.fileExists(atPath: dest.path) {
            dest = folder.appendingPathComponent("\(UUID().uuidString)-\(url.lastPathComponent)")
        }
        try? fm.moveItem(at: url, to: dest)
    }

    // MARK: - Suggestion Tray & Paste Agent Brief Actions

    public func acceptSuggestion(_ id: UUIDOrString) {
        guard let idx = currentPlan.inboxSuggestions.firstIndex(where: { $0.id == id.value }) else { return }
        let s = currentPlan.inboxSuggestions.remove(at: idx)
        if !currentPlan.tasks.contains(where: { $0.title.lowercased() == s.title.lowercased() }) {
            currentPlan.tasks.append(DayTask(
                title: s.title,
                bucket: .today,
                firstPhysicalStep: s.firstPhysicalStep,
                doneEnough: s.doneEnough,
                estimatedMinutes: s.estimatedMinutes,
                origin: s.origin
            ))
        }
        save()
    }

    public func parkSuggestion(_ id: String) {
        guard let idx = currentPlan.inboxSuggestions.firstIndex(where: { $0.id == id }) else { return }
        let s = currentPlan.inboxSuggestions.remove(at: idx)
        sideQuests.insert(SideQuestItem(text: s.title, origin: s.origin), at: 0)
        save()
    }

    public func dismissSuggestion(_ id: String) {
        currentPlan.inboxSuggestions.removeAll(where: { $0.id == id })
        save()
    }

    @discardableResult
    public func ingestAgentBrief(_ rawText: String) -> Int {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        var added = 0

        // Try JSON (single InboxEvent or array of InboxEvent)
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            let data = Data(trimmed.utf8)
            if let events = try? decoder.decode([InboxEvent].self, from: data) {
                for evt in events.prefix(20) {
                    if applyInboxEvent(evt, now: Date()) == .applied { added += 1 }
                }
                if added > 0 { save() }
                return added
            }
            if let evt = try? decoder.decode(InboxEvent.self, from: data) {
                if applyInboxEvent(evt, now: Date()) == .applied {
                    added += 1
                    save()
                }
                return added
            }
        }

        // Fallback: Markdown checkboxes / bullet lines / plain lines
        let lines = trimmed.components(separatedBy: .newlines)
        for line in lines.prefix(20) {
            var clean = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.isEmpty || clean.hasPrefix("#") { continue }
            for prefix in ["- [ ] ", "- [x] ", "- [X] ", "* [ ] ", "- ", "* ", "• "] {
                if clean.hasPrefix(prefix) {
                    clean = String(clean.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                    break
                }
            }
            if clean.isEmpty { continue }
            let evt = InboxEvent(
                schemaVersion: 1,
                eventId: "brief-\(UUID().uuidString)",
                op: "propose_task",
                createdAt: ISO8601DateFormatter().string(from: Date()),
                title: String(clean.prefix(240)),
                origin: TaskOrigin(kind: "manual", provider: "brief")
            )
            if applyInboxEvent(evt, now: Date()) == .applied { added += 1 }
        }
        if added > 0 { save() }
        return added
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

    public func addTask(title: String, bucket: TaskBucket = .today, origin: TaskOrigin? = nil) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if trimmed.lowercased() == "meditate" && currentPlan.hasMeditate { return }
        let task = DayTask(title: trimmed, bucket: bucket, origin: origin)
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
            friction: task.friction,
            origin: task.origin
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

    public func addSideQuest(_ text: String, origin: TaskOrigin? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        sideQuests.insert(SideQuestItem(text: trimmed, origin: origin), at: 0)
        save()
    }

    public func promoteSideQuestToToday(_ id: UUID) {
        guard let idx = sideQuests.firstIndex(where: { $0.id == id }) else { return }
        let item = sideQuests[idx]
        sideQuests[idx].promotedToDayKey = currentPlan.dayKey
        addTask(title: item.text, bucket: .today, origin: item.origin)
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
            top.origin?.safeURL.map { "Source: \($0.absoluteString)" },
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

public struct UUIDOrString: Sendable {
    public let value: String
    public init(_ value: String) { self.value = value }
}
