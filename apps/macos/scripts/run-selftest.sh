#!/usr/bin/env bash
set -euo pipefail

# Runs DayBootCore self-tests directly via swiftc (zero XCTest / TestingMacros needed,
# so it works cleanly on Command Line Tools-only Macs as well as full Xcode installs).

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MODULE_CACHE="${CLANG_MODULE_CACHE_PATH:-/tmp/dayboot-clang-cache}"
mkdir -p "$MODULE_CACHE"

TEST_SRC="$(mktemp /tmp/dayboot_selftest_XXXXXX.swift)"
TEST_BIN="$(mktemp /tmp/dayboot_selftest_bin_XXXXXX)"
trap 'rm -f "$TEST_SRC" "$TEST_BIN"' EXIT

cat > "$TEST_SRC" <<'SWIFT'
import Foundation

@main
struct Runner {
    static func check(_ cond: Bool, _ msg: String) {
        if !cond {
            print("FAIL: \(msg)")
            exit(1)
        }
        print("PASS: \(msg)")
    }

    @MainActor
    static func main() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Chicago")!
        let lateNight = cal.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 2, minute: 30))!
        check(DayBootDateHelper.dayKey(for: lateNight, resetHour: 4, calendar: cal) == "2026-12-29", "resetHour keeps 2:30 AM on previous day")
        let morning = cal.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 4, minute: 5))!
        check(DayBootDateHelper.dayKey(for: morning, resetHour: 4, calendar: cal) == "2026-12-30", "resetHour rolls at 4:00 AM")

        check(TaskClarityChecker.looksLikeProject("Presentation"), "flags 'Presentation'")
        check(TaskClarityChecker.looksLikeProject("Dissertation"), "flags 'Dissertation'")
        check(TaskClarityChecker.looksLikeProject("taxes"), "flags 'taxes'")
        check(!TaskClarityChecker.looksLikeProject("Design slides 1-10"), "allows 'Design slides 1-10'")
        check(!TaskClarityChecker.looksLikeProject("Edit chapter 3"), "allows 'Edit chapter 3'")
        check(!TaskClarityChecker.looksLikeProject("meditate"), "allows 'meditate'")

        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("DayBootSelfTest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let store = DayBootStore(directory: tmp)
        check(store.currentPlan.hasMeditate, "meditate auto-injected")
        let med = store.currentPlan.tasks.first(where: { $0.title == "meditate" })!
        check(med.isPinnedDaily && med.priorityTier == .smallTask, "meditate pinned to smallTask")
        store.removeTask(id: med.id)
        check(store.currentPlan.hasMeditate, "pinned meditate cannot be deleted")

        check(!store.canCompleteBoot, "fresh day cannot unlock prematurely")
        store.markRitualDone()
        store.addTask(title: "Draft architecture note")
        store.addTask(title: "Reply to Alex email")
        let draft = store.currentPlan.tasks.first(where: { $0.title == "Draft architecture note" })!
        let reply = store.currentPlan.tasks.first(where: { $0.title == "Reply to Alex email" })!
        store.assignPriority(taskID: draft.id, tier: .topPriority, slot: 0)
        store.assignPriority(taskID: reply.id, tier: .important, slot: 0)
        store.currentPlan.topPriorityStartMinutes = 9 * 60 + 30
        store.currentPlan.topPriorityDurationMinutes = 45
        store.currentPlan.selfCare = "10-min walk outside"
        store.currentPlan.mantra = "Start tiny—contact counts as progress."
        store.saveShutdown(whereIStopped: "Section 2", nextFirstStep: "Draft section 3 outline", oneWin: "Finished spec")
        check(store.canCompleteBoot, "ready once all required fields completed")

        let ics = store.generateTopPriorityICS()
        check(ics?.contains("Draft architecture note") == true, "ICS export includes top priority")

        store.completeDailyBoot()
        check(store.currentPlan.isLockedComplete && !store.needsDailyBoot, "unlocks after completion")

        // Export -> import round-trip & malformed payload rejection
        guard let backup = store.exportBackupJSON() else {
            print("FAIL: exportBackupJSON returned nil")
            exit(1)
        }
        check(String(data: backup, encoding: .utf8)?.contains("\"schemaVersion\" : 1") == true, "export stamps schemaVersion 1")

        let tmpRestore = FileManager.default.temporaryDirectory.appendingPathComponent("DayBootRestore-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpRestore) }
        let restored = DayBootStore(directory: tmpRestore)
        do {
            try restored.importBackupJSON(Data("{\"broken\":true}".utf8))
            print("FAIL: malformed backup should throw")
            exit(1)
        } catch {
            check(true, "rejects malformed backup JSON")
        }
        do {
            try restored.importBackupJSON(backup)
            check(restored.currentPlan.isLockedComplete && restored.currentPlan.shutdown?.nextFirstStep == "Draft section 3 outline", "restores full backup cleanly")
        } catch {
            print("FAIL: valid backup threw \(error)")
            exit(1)
        }

        // Minimum Viable Day test
        let tmp2 = FileManager.default.temporaryDirectory.appendingPathComponent("DayBootSelfTest2-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp2) }
        let mvd = DayBootStore(directory: tmp2)
        mvd.currentPlan.capacity = .low
        mvd.markRitualDone()
        mvd.addTask(title: "Send one invoice")
        let inv = mvd.currentPlan.tasks.first(where: { $0.title == "Send one invoice" })!
        mvd.assignPriority(taskID: inv.id, tier: .topPriority, slot: 0)
        mvd.currentPlan.topPriorityStartMinutes = 10 * 60
        mvd.currentPlan.selfCare = "Drink water"
        mvd.currentPlan.mantra = "Today's energy sets today's scope."
        check(mvd.canCompleteBoot, "Minimum Viable Day unlocks without forcing important/urgent slot")

        // Custom pinned daily habit
        mvd.addPinnedHabit("take meds")
        check(mvd.currentPlan.tasks.contains(where: { $0.title == "take meds" && $0.isPinnedDaily }), "custom pinned daily habit auto-added")
        mvd.removePinnedHabit("meditate")
        check(mvd.settings.pinnedDailyHabits.contains(where: { $0.lowercased() == "meditate" }), "meditate cannot be unpinned")

        // Clean-room coaching cards present
        check(!FieldGuideData.entries.isEmpty && !FieldGuideData.categories.isEmpty, "clean-room coaching cards loaded")

        // Phase 1+2: URI validator, agent outbox privacy split, append-only inbox ingest, brief parser
        check(DayBootURIValidator.isSafe("https://mail.google.com/mail/u/0/#inbox/1"), "allows https URI")
        check(DayBootURIValidator.isSafe("vscode://file/project"), "allows vscode URI")
        check(!DayBootURIValidator.isSafe("javascript:alert(1)"), "blocks javascript URI")
        check(!DayBootURIValidator.isSafe("file:///etc/passwd"), "blocks file URI")

        let mdPrivateOff = store.renderTodayMarkdown()
        check(!mdPrivateOff.contains("Start tiny—contact counts as progress."), "TODAY.md omits mantra when exportPrivateReflections is false")
        store.settings.exportPrivateReflections = true
        let mdPrivateOn = store.renderTodayMarkdown()
        check(mdPrivateOn.contains("Start tiny—contact counts as progress."), "TODAY.md includes mantra when exportPrivateReflections is true")

        let inboxDir = store.inboxDirectoryURL
        try! FileManager.default.createDirectory(at: inboxDir, withIntermediateDirectories: true)
        let validEvt = """
        {"schemaVersion":1,"eventId":"evt-mac-1","op":"propose_task","createdAt":"2027-01-01T12:00:00Z","title":"Reply to Sam on roadmap","firstPhysicalStep":"Open Gmail thread","estimatedMinutes":15,"origin":{"provider":"gmail","kind":"email","externalId":"thr-99","uri":"https://mail.google.com/mail/u/0/#inbox/99"}}
        """
        try! Data(validEvt.utf8).write(to: inboxDir.appendingPathComponent("001-valid.json"))
        let badEvt = """
        {"schemaVersion":1,"eventId":"evt-bad-1","op":"propose_task","createdAt":"2027-01-01T12:00:00Z","title":"Bad URI","origin":{"provider":"x","uri":"javascript:alert(1)"}}
        """
        try! Data(badEvt.utf8).write(to: inboxDir.appendingPathComponent("002-bad.json"))
        let report = store.ingestInbox()
        check(report.processed == 1 && report.rejected == 1, "inbox accepts valid event and rejects unsafe URI")
        check(store.currentPlan.inboxSuggestions.contains(where: { $0.title == "Reply to Sam on roadmap" }), "proposal lands in suggested tray, not priority slots")
        check(store.currentPlan.tasks.contains(where: { $0.title == "Reply to Sam on roadmap" }) == false, "proposal does not bypass DUMP/PRIORITIZE")

        let briefAdded = store.ingestAgentBrief("- [ ] Triage 3 GitHub issues\n- [ ] Water plants")
        check(briefAdded == 2, "ingestAgentBrief parses markdown checkboxes")

        store.addTask(title: "Unassigned brain dump item")
        check(store.renderTodayMarkdown().contains("## Unprioritized Dump") && store.renderTodayMarkdown().contains("Unassigned brain dump item"), "TODAY.md includes unprioritized dump items")

        print("ALL SELF-TESTS PASSED (32/32)")
    }
}
SWIFT

CLANG_MODULE_CACHE_PATH="$MODULE_CACHE" swiftc -parse-as-library -target arm64-apple-macosx14.0 \
  "$ROOT_DIR"/Sources/DayBootCore/*.swift "$TEST_SRC" -o "$TEST_BIN"
"$TEST_BIN"
