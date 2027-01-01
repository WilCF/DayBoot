import Foundation

public enum DayBootURIValidator {
    private static let allowedSchemes: Set<String> = [
        "https", "http", "mailto", "vscode", "obsidian", "shortcuts", "dayboot"
    ]

    public static func isSafe(_ raw: String?) -> Bool {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return true
        }
        guard raw.count <= 2048,
              let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased() else {
            return false
        }
        return allowedSchemes.contains(scheme)
    }

    public static func validatedURL(_ raw: String?) -> URL? {
        guard let raw, isSafe(raw) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed), url.scheme != nil else { return nil }
        return url
    }
}

public struct TaskOrigin: Codable, Equatable, Sendable {
    public var kind: String?
    public var provider: String
    public var externalId: String?
    public var uri: String?
    public var contextHint: String?
    public var syncedAt: Date?

    public init(
        kind: String? = nil,
        provider: String,
        externalId: String? = nil,
        uri: String? = nil,
        contextHint: String? = nil,
        syncedAt: Date? = Date()
    ) {
        self.kind = kind
        self.provider = provider
        self.externalId = externalId
        self.uri = uri
        self.contextHint = contextHint
        self.syncedAt = syncedAt
    }

    public var safeURL: URL? {
        DayBootURIValidator.validatedURL(uri)
    }
}

public struct InboxSuggestion: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var firstPhysicalStep: String
    public var doneEnough: String
    public var estimatedMinutes: Int
    public var createdAt: Date
    public var origin: TaskOrigin?

    public init(
        id: String = UUID().uuidString,
        title: String,
        firstPhysicalStep: String = "",
        doneEnough: String = "",
        estimatedMinutes: Int = 30,
        createdAt: Date = Date(),
        origin: TaskOrigin? = nil
    ) {
        self.id = id
        self.title = title
        self.firstPhysicalStep = firstPhysicalStep
        self.doneEnough = doneEnough
        self.estimatedMinutes = estimatedMinutes
        self.createdAt = createdAt
        self.origin = origin
    }
}

public struct InboxEvent: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var eventId: String
    public var op: String
    public var createdAt: String
    public var title: String?
    public var taskId: String?
    public var firstPhysicalStep: String?
    public var doneEnough: String?
    public var estimatedMinutes: Int?
    public var note: String?
    public var whereIStopped: String?
    public var nextFirstStep: String?
    public var oneWin: String?
    public var origin: TaskOrigin?
}

public enum PriorityTier: String, Codable, CaseIterable, Identifiable, Sendable {
    case topPriority = "top_priority"
    case important = "important"
    case smallTask = "small_task"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .topPriority: return "top priority"
        case .important: return "important or urgent"
        case .smallTask: return "small task"
        }
    }

    public var maxSlots: Int {
        switch self {
        case .topPriority: return 1
        case .important: return 3
        case .smallTask: return 5
        }
    }
}

public enum TaskBucket: String, Codable, CaseIterable, Identifiable, Sendable {
    case today
    case parked
    case waiting

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .today: return "Today"
        case .parked: return "Parked"
        case .waiting: return "Waiting"
        }
    }
}

public enum CapacityLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case low
    case steady
    case high

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .low: return "Low / Minimum Viable Day"
        case .steady: return "Steady"
        case .high: return "High Energy"
        }
    }

    public var subtitle: String {
        switch self {
        case .low: return "Protect bandwidth. 1 priority + essentials is a full win."
        case .steady: return "Normal pace with clear edges and breaks."
        case .high: return "Strong energy today—still schedule real stopping points."
        }
    }

    public var symbol: String {
        switch self {
        case .low: return "battery.25"
        case .steady: return "battery.50"
        case .high: return "battery.100"
        }
    }
}

public enum FrictionReason: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case unclearStart = "Unclear first step"
    case tooManySteps = "Too many steps"
    case boring = "Low interest / cold"
    case heavyEmotion = "Emotional friction"
    case overwhelm = "Sensory / energy load"

    public var id: String { rawValue }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if raw == "Wall of Awful / shame" {
            self = .heavyEmotion
        } else {
            self = FrictionReason(rawValue: raw) ?? .none
        }
    }

    public var label: String {
        switch self {
        case .none: return "Feels clear"
        default: return rawValue
        }
    }

    public var nudge: String {
        switch self {
        case .none: return "Looks clear—give it a real start time."
        case .unclearStart: return "Shrink step one until someone watching through a window could see you do it."
        case .tooManySteps: return "Keep only the next two visible steps on today's sheet."
        case .boring: return "Pair it with music, a short timer sprint, or a buddy."
        case .heavyEmotion: return "Name what feels heavy about it neutrally, then try a 2-minute warm-up."
        case .overwhelm: return "Match scope to today's battery—cut duration or simplify."
        }
    }
}

public struct BodyNeedsCheck: Codable, Equatable, Sendable {
    public var water: Bool = false
    public var food: Bool = false
    public var meds: Bool = false
    public var movement: Bool = false
    public var rest: Bool = false

    public init(water: Bool = false, food: Bool = false, meds: Bool = false, movement: Bool = false, rest: Bool = false) {
        self.water = water
        self.food = food
        self.meds = meds
        self.movement = movement
        self.rest = rest
    }
}

public struct EveningShutdown: Codable, Equatable, Sendable {
    public var whereIStopped: String
    public var nextFirstStep: String
    public var oneWin: String
    public var completedAt: Date?

    public init(whereIStopped: String = "", nextFirstStep: String = "", oneWin: String = "", completedAt: Date? = nil) {
        self.whereIStopped = whereIStopped
        self.nextFirstStep = nextFirstStep
        self.oneWin = oneWin
        self.completedAt = completedAt
    }

    public var isEmpty: Bool {
        whereIStopped.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        nextFirstStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        oneWin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public struct DayTask: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var isPinnedDaily: Bool
    public var isCompleted: Bool
    public var bucket: TaskBucket
    public var priorityTier: PriorityTier?
    public var prioritySlotIndex: Int?
    public var firstPhysicalStep: String
    public var doneEnough: String
    public var estimatedMinutes: Int
    public var friction: FrictionReason
    public var scheduledStartMinutes: Int?
    public var origin: TaskOrigin?

    public init(
        id: UUID = UUID(),
        title: String,
        isPinnedDaily: Bool = false,
        isCompleted: Bool = false,
        bucket: TaskBucket = .today,
        priorityTier: PriorityTier? = nil,
        prioritySlotIndex: Int? = nil,
        firstPhysicalStep: String = "",
        doneEnough: String = "",
        estimatedMinutes: Int = 30,
        friction: FrictionReason = .none,
        scheduledStartMinutes: Int? = nil,
        origin: TaskOrigin? = nil
    ) {
        self.id = id
        self.title = title
        self.isPinnedDaily = isPinnedDaily
        self.isCompleted = isCompleted
        self.bucket = bucket
        self.priorityTier = priorityTier
        self.prioritySlotIndex = prioritySlotIndex
        self.firstPhysicalStep = firstPhysicalStep
        self.doneEnough = doneEnough
        self.estimatedMinutes = estimatedMinutes
        self.friction = friction
        self.scheduledStartMinutes = scheduledStartMinutes
        self.origin = origin
    }
}

public struct SideQuestItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var text: String
    public var createdAt: Date
    public var promotedToDayKey: String?
    public var origin: TaskOrigin?

    public init(id: UUID = UUID(), text: String, createdAt: Date = Date(), promotedToDayKey: String? = nil, origin: TaskOrigin? = nil) {
        self.id = id
        self.text = text
        self.createdAt = createdAt
        self.promotedToDayKey = promotedToDayKey
        self.origin = origin
    }
}

public struct DayPlan: Codable, Identifiable, Equatable, Sendable {
    public var id: String { dayKey }
    public var dayKey: String
    public var sheetTitle: String
    public var createdAt: Date
    public var completedAt: Date?
    public var bypassedEmergency: Bool

    public var breathsCompleted: Int
    public var ritualDone: Bool
    public var capacity: CapacityLevel
    public var bodyNeeds: BodyNeedsCheck

    public var tasks: [DayTask]

    public var topPriorityStartMinutes: Int?
    public var topPriorityDurationMinutes: Int
    public var calendarExported: Bool
    public var waitingEventLabel: String
    public var waitingEventStartMinutes: Int?

    public var selfCare: String
    public var mantra: String
    public var shutdown: EveningShutdown?

    public var inboxSuggestions: [InboxSuggestion]
    public var processedEventIds: [String]

    enum CodingKeys: String, CodingKey {
        case dayKey, sheetTitle, createdAt, completedAt, bypassedEmergency
        case breathsCompleted, ritualDone, capacity, bodyNeeds, tasks
        case topPriorityStartMinutes, topPriorityDurationMinutes, calendarExported
        case waitingEventLabel, waitingEventStartMinutes, selfCare, mantra, shutdown
        case inboxSuggestions, processedEventIds
    }

    public init(
        dayKey: String,
        sheetTitle: String,
        createdAt: Date = Date(),
        completedAt: Date? = nil,
        bypassedEmergency: Bool = false,
        breathsCompleted: Int = 0,
        ritualDone: Bool = false,
        capacity: CapacityLevel = .steady,
        bodyNeeds: BodyNeedsCheck = BodyNeedsCheck(),
        tasks: [DayTask]? = nil,
        topPriorityStartMinutes: Int? = nil,
        topPriorityDurationMinutes: Int = 45,
        calendarExported: Bool = false,
        waitingEventLabel: String = "",
        waitingEventStartMinutes: Int? = nil,
        selfCare: String = "",
        mantra: String = "",
        shutdown: EveningShutdown? = nil,
        inboxSuggestions: [InboxSuggestion] = [],
        processedEventIds: [String] = []
    ) {
        self.dayKey = dayKey
        self.sheetTitle = sheetTitle
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.bypassedEmergency = bypassedEmergency
        self.breathsCompleted = breathsCompleted
        self.ritualDone = ritualDone
        self.capacity = capacity
        self.bodyNeeds = bodyNeeds
        self.tasks = tasks ?? [
            DayTask(
                title: "meditate",
                isPinnedDaily: true,
                bucket: .today,
                priorityTier: .smallTask,
                prioritySlotIndex: 0,
                firstPhysicalStep: "Sit down, start timer, close eyes",
                doneEnough: "Completed breathing session (even 2 minutes counts)",
                estimatedMinutes: 10
            )
        ]
        self.topPriorityStartMinutes = topPriorityStartMinutes
        self.topPriorityDurationMinutes = topPriorityDurationMinutes
        self.calendarExported = calendarExported
        self.waitingEventLabel = waitingEventLabel
        self.waitingEventStartMinutes = waitingEventStartMinutes
        self.selfCare = selfCare
        self.mantra = mantra
        self.shutdown = shutdown
        self.inboxSuggestions = inboxSuggestions
        self.processedEventIds = processedEventIds
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dayKey = try c.decode(String.self, forKey: .dayKey)
        sheetTitle = try c.decode(String.self, forKey: .sheetTitle)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
        bypassedEmergency = try c.decodeIfPresent(Bool.self, forKey: .bypassedEmergency) ?? false
        breathsCompleted = try c.decodeIfPresent(Int.self, forKey: .breathsCompleted) ?? 0
        ritualDone = try c.decodeIfPresent(Bool.self, forKey: .ritualDone) ?? false
        capacity = try c.decodeIfPresent(CapacityLevel.self, forKey: .capacity) ?? .steady
        bodyNeeds = try c.decodeIfPresent(BodyNeedsCheck.self, forKey: .bodyNeeds) ?? BodyNeedsCheck()
        tasks = try c.decode([DayTask].self, forKey: .tasks)
        topPriorityStartMinutes = try c.decodeIfPresent(Int.self, forKey: .topPriorityStartMinutes)
        topPriorityDurationMinutes = try c.decodeIfPresent(Int.self, forKey: .topPriorityDurationMinutes) ?? 45
        calendarExported = try c.decodeIfPresent(Bool.self, forKey: .calendarExported) ?? false
        waitingEventLabel = try c.decodeIfPresent(String.self, forKey: .waitingEventLabel) ?? ""
        waitingEventStartMinutes = try c.decodeIfPresent(Int.self, forKey: .waitingEventStartMinutes)
        selfCare = try c.decodeIfPresent(String.self, forKey: .selfCare) ?? ""
        mantra = try c.decodeIfPresent(String.self, forKey: .mantra) ?? ""
        shutdown = try c.decodeIfPresent(EveningShutdown.self, forKey: .shutdown)
        inboxSuggestions = try c.decodeIfPresent([InboxSuggestion].self, forKey: .inboxSuggestions) ?? []
        processedEventIds = try c.decodeIfPresent([String].self, forKey: .processedEventIds) ?? []
    }

    public var isLockedComplete: Bool {
        completedAt != nil || bypassedEmergency
    }

    public var topPriorityTask: DayTask? {
        tasks.first(where: { $0.priorityTier == .topPriority })
    }

    public func task(tier: PriorityTier, slot: Int) -> DayTask? {
        tasks.first(where: { $0.priorityTier == tier && $0.prioritySlotIndex == slot })
    }

    public var prioritizedTasks: [DayTask] {
        let tierOrder: [PriorityTier: Int] = [.topPriority: 0, .important: 1, .smallTask: 2]
        return tasks
            .filter { $0.priorityTier != nil }
            .sorted { a, b in
                let ta = tierOrder[a.priorityTier ?? .smallTask] ?? 9
                let tb = tierOrder[b.priorityTier ?? .smallTask] ?? 9
                if ta != tb { return ta < tb }
                return (a.prioritySlotIndex ?? 0) < (b.prioritySlotIndex ?? 0)
            }
    }

    public var todayDumpTasks: [DayTask] {
        tasks.filter { $0.bucket == .today }
    }

    public var parkedTasks: [DayTask] {
        tasks.filter { $0.bucket != .today }
    }

    public var hasMeditate: Bool {
        tasks.contains(where: { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "meditate" })
    }

    public var meditateCompleted: Bool {
        tasks.first(where: { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "meditate" })?.isCompleted ?? false
    }
}

public struct ReadinessItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let satisfied: Bool
    public let stageKey: String

    public init(id: String, label: String, satisfied: Bool, stageKey: String) {
        self.id = id
        self.label = label
        self.satisfied = satisfied
        self.stageKey = stageKey
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var resetHour: Int = 4
    public var strictBlockerEnabled: Bool = true
    public var lockOnWakeNewDay: Bool = true
    public var requireImportantTask: Bool = true
    public var requireSecondDumpTask: Bool = true
    public var gentleSoundsEnabled: Bool = true
    public var bodyCheckIntervalMinutes: Int = 90
    public var guidedStepMode: Bool = false
    public var syncFolderPath: String? = nil
    public var remindersListName: String? = nil
    public var exportPrivateReflections: Bool = false
    public var pinnedDailyHabits: [String] = ["meditate"]
    public var dopamenuItems: [String] = [
        "10-min walk outside",
        "Make a good cup of tea",
        "Stretch neck & shoulders",
        "Listen to 1 favorite song",
        "Drink a full glass of water",
        "Text a friend something kind",
        "5 min of sunlight by a window",
        "Eat a real snack (protein)"
    ]

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        resetHour = try c.decodeIfPresent(Int.self, forKey: .resetHour) ?? defaults.resetHour
        strictBlockerEnabled = try c.decodeIfPresent(Bool.self, forKey: .strictBlockerEnabled) ?? defaults.strictBlockerEnabled
        lockOnWakeNewDay = try c.decodeIfPresent(Bool.self, forKey: .lockOnWakeNewDay) ?? defaults.lockOnWakeNewDay
        requireImportantTask = try c.decodeIfPresent(Bool.self, forKey: .requireImportantTask) ?? defaults.requireImportantTask
        requireSecondDumpTask = try c.decodeIfPresent(Bool.self, forKey: .requireSecondDumpTask) ?? defaults.requireSecondDumpTask
        gentleSoundsEnabled = try c.decodeIfPresent(Bool.self, forKey: .gentleSoundsEnabled) ?? defaults.gentleSoundsEnabled
        bodyCheckIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .bodyCheckIntervalMinutes) ?? defaults.bodyCheckIntervalMinutes
        guidedStepMode = try c.decodeIfPresent(Bool.self, forKey: .guidedStepMode) ?? defaults.guidedStepMode
        syncFolderPath = try c.decodeIfPresent(String.self, forKey: .syncFolderPath)
        remindersListName = try c.decodeIfPresent(String.self, forKey: .remindersListName)
        exportPrivateReflections = try c.decodeIfPresent(Bool.self, forKey: .exportPrivateReflections) ?? false
        let habits = try c.decodeIfPresent([String].self, forKey: .pinnedDailyHabits) ?? defaults.pinnedDailyHabits
        pinnedDailyHabits = habits.isEmpty ? ["meditate"] : habits
        let menu = try c.decodeIfPresent([String].self, forKey: .dopamenuItems) ?? defaults.dopamenuItems
        dopamenuItems = menu.isEmpty ? defaults.dopamenuItems : menu
    }
}
