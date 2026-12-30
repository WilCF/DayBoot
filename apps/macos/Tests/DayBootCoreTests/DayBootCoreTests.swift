import Foundation
import Testing
@testable import DayBootCore

struct DayBootCoreTests {
    private func makeTempDir() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("DayBootTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func dayKeyHonorsResetHour() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Chicago")!
        let lateNight = cal.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 2, minute: 30))!
        #expect(DayBootDateHelper.dayKey(for: lateNight, resetHour: 4, calendar: cal) == "2026-12-29")
        let morning = cal.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 4, minute: 5))!
        #expect(DayBootDateHelper.dayKey(for: morning, resetHour: 4, calendar: cal) == "2026-12-30")
    }

    @Test func vagueProjectDetector() {
        #expect(TaskClarityChecker.looksLikeProject("Presentation"))
        #expect(TaskClarityChecker.looksLikeProject("Dissertation"))
        #expect(TaskClarityChecker.looksLikeProject("taxes"))
        #expect(!TaskClarityChecker.looksLikeProject("Design slides 1-10"))
        #expect(!TaskClarityChecker.looksLikeProject("Edit chapter 3"))
        #expect(!TaskClarityChecker.looksLikeProject("meditate"))
    }

    @Test @MainActor func meditateAlwaysPresentAndPinned() {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DayBootStore(directory: dir)
        #expect(store.currentPlan.hasMeditate)
        let meditate = store.currentPlan.tasks.first(where: { $0.title == "meditate" })!
        #expect(meditate.isPinnedDaily)
        #expect(meditate.priorityTier == .smallTask)
        store.removeTask(id: meditate.id)
        #expect(store.currentPlan.hasMeditate)
    }

    @Test @MainActor func backupExportImportAndValidation() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DayBootStore(directory: dir)
        store.markRitualDone()
        store.addTask(title: "Draft architecture note")
        store.addTask(title: "Reply to Alex email")
        store.saveShutdown(whereIStopped: "Part 1", nextFirstStep: "Draft Part 2", oneWin: "Started")
        let data = try #require(store.exportBackupJSON())

        let dir2 = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir2) }
        let restored = DayBootStore(directory: dir2)
        try restored.importBackupJSON(data)
        #expect(restored.currentPlan.shutdown?.nextFirstStep == "Draft Part 2")
        #expect(throws: (any Error).self) {
            try restored.importBackupJSON(Data("{\"invalid\":true}".utf8))
        }
    }
}
