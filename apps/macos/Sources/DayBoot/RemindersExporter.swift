import EventKit
import Foundation
import DayBootCore

/// Read-only: copies due reminders from one chosen list into sources/reminders.json,
/// where `dayboot reconcile` compares them with today's plan. Never saves to EventKit.
@MainActor
final class RemindersExporter {
    static let shared = RemindersExporter()
    private let eventStore = EKEventStore()

    private struct Item: Codable, Sendable {
        var id: String
        var title: String
        var due: String
    }

    private struct Snapshot: Codable, Sendable {
        var day: String
        var fetchedAt: String
        var list: String
        var items: [Item]
    }

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .reminder) == .fullAccess }

    var listNames: [String] {
        hasAccess ? eventStore.calendars(for: .reminder).map(\.title).sorted() : []
    }

    /// Shows the macOS permission prompt. Only called from the Settings button.
    func requestAccess() async -> Bool {
        let granted = await Self.requestFullAccessOffActor()
        if granted { eventStore.reset() }
        return granted
    }

    private nonisolated static func requestFullAccessOffActor() async -> Bool {
        let store = EKEventStore()
        return (try? await store.requestFullAccessToReminders()) ?? false
    }

    func export(from store: DayBootStore) {
        guard hasAccess, let name = store.settings.remindersListName else { return }
        let lists = eventStore.calendars(for: .reminder).filter { $0.title == name }
        let day = store.currentPlan.dayKey
        // No matching list: write nothing, so the sync reports Reminders as not checked.
        guard !lists.isEmpty, let noon = DayBootDateHelper.dateFromDayKey(day, hour: 12) else { return }
        let endOfDay = Calendar.current.startOfDay(for: noon).addingTimeInterval(86_399)
        let folder = store.baseDirectory.appendingPathComponent("sources", isDirectory: true)
        let predicate = eventStore.predicateForIncompleteReminders(
            withDueDateStarting: nil, ending: endOfDay, calendars: lists)

        eventStore.fetchReminders(matching: predicate) { @Sendable reminders in
            guard let reminders else { return }
            let items = reminders.compactMap { r -> Item? in
                guard let due = r.dueDateComponents, let y = due.year, let m = due.month, let d = due.day else { return nil }
                return Item(id: r.calendarItemExternalIdentifier ?? r.calendarItemIdentifier,
                            title: r.title ?? "Untitled reminder",
                            due: String(format: "%04d-%02d-%02d", y, m, d))
            }
            let snapshot = Snapshot(day: day, fetchedAt: ISO8601DateFormatter().string(from: Date()),
                                    list: name, items: items.sorted { $0.id < $1.id })
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: folder.appendingPathComponent("reminders.json"), options: .atomic)
        }
    }
}
