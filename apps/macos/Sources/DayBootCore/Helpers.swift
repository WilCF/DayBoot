import Foundation

public enum DayBootDateHelper {
    /// Computes the logical day key (e.g. "2026-12-30") honoring the configured reset hour.
    /// For example, if resetHour is 4, then 2:30 AM on Dec 30 still belongs to "2026-12-29"
    /// so late-night work doesn't unexpectedly lock the Mac before bed.
    public static func dayKey(for date: Date = Date(), resetHour: Int = 4, calendar: Calendar = .current) -> String {
        let clampedHour = max(0, min(23, resetHour))
        let adjusted = calendar.date(byAdding: .hour, value: -clampedHour, to: date) ?? date
        let components = calendar.dateComponents([.year, .month, .day], from: adjusted)
        let y = components.year ?? 2026
        let m = components.month ?? 1
        let d = components.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    public static func displayDate(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMMM d, yyyy"
        return formatter.string(from: date)
    }

    public static func defaultSheetTitle(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE MMM d"
        return formatter.string(from: date)
    }

    public static func shortTime(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }

    /// Suggests the next rounded 15-minute slot from now for the Time Box default.
    public static func nextQuarterHour(from date: Date = Date(), calendar: Calendar = .current) -> Date {
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let minute = comps.minute ?? 0
        let add = 15 - (minute % 15)
        let base = calendar.date(from: comps) ?? date
        return calendar.date(byAdding: .minute, value: add, to: base) ?? date
    }

    public static func dateFromDayKey(_ key: String, hour: Int = 9, minute: Int = 0, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        comps.hour = hour
        comps.minute = minute
        return calendar.date(from: comps)
    }
}

public enum TaskClarityChecker {
    /// Detects entries that look like vague projects rather than concrete actions,
    /// mirroring the spreadsheet's EDIT stage:
    /// `"Presentation" or "Dissertation" is not as clear as "Design slides 1-10" or "Edit chapter 3".`
    private static let vagueKeywords: Set<String> = [
        "presentation", "dissertation", "taxes", "tax", "website", "app", "project",
        "report", "essay", "paper", "thesis", "deck", "slides", "cleanup", "clean",
        "organize", "admin", "emails", "email", "inbox", "laundry", "errands",
        "groceries", "work", "study", "research", "planning", "plan", "budget",
        "finances", "portfolio", "resume", "cv", "house", "room", "garage", "closet"
    ]

    private static let concreteActionVerbs: Set<String> = [
        "write", "draft", "edit", "send", "reply", "call", "email", "book", "schedule",
        "design", "build", "fix", "debug", "review", "read", "outline", "create",
        "pay", "submit", "upload", "download", "pack", "wash", "fold", "put", "walk",
        "stretch", "drink", "eat", "take", "buy", "order", "cancel", "renew", "text",
        "message", "refactor", "test", "ship", "deploy", "list", "sort", "clear",
        "open", "finish", "complete", "update", "record", "sketch", "meditate", "check",
        "measure", "cook", "prep", "sweep", "vacuum", "water", "file", "print", "sign"
    ]

    public static func looksLikeProject(_ title: String) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty || trimmed == "meditate" { return false }

        let words = trimmed
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return false }

        // If it starts with a concrete action verb and has >= 2 words, it's probably fine.
        if words.count >= 2 && concreteActionVerbs.contains(words[0]) {
            return false
        }

        // Single generic noun/word like "Presentation" or "Taxes"
        if words.count == 1 && !concreteActionVerbs.contains(words[0]) {
            return true
        }

        // Contains a classic project noun without an action verb prefix
        if words.count <= 2 && words.contains(where: { vagueKeywords.contains($0) }) {
            return true
        }

        return false
    }

    public static func suggestion(for title: String) -> String {
        let lower = title.lowercased()
        if lower.contains("presentation") || lower.contains("slides") || lower.contains("deck") {
            return "Try: \"Design slides 1–5\" or \"Outline 3 talking points\""
        }
        if lower.contains("email") || lower.contains("inbox") {
            return "Try: \"Reply to 3 oldest emails\" or \"Triage inbox for 15 min\""
        }
        if lower.contains("tax") || lower.contains("finance") || lower.contains("budget") {
            return "Try: \"Download W-2 PDFs\" or \"Log this week's receipts\""
        }
        if lower.contains("clean") || lower.contains("organize") || lower.contains("room") || lower.contains("closet") {
            return "Try: \"Clear one desk surface\" or \"Put away 10 items\""
        }
        if lower.contains("dissertation") || lower.contains("paper") || lower.contains("essay") || lower.contains("report") {
            return "Try: \"Edit section 2 for 25 min\" or \"Draft intro paragraph\""
        }
        if lower.contains("laundry") {
            return "Try: \"Start one load of darks\" or \"Fold the basket on the bed\""
        }
        return "Try starting with a visible verb + clear edge (e.g., \"Draft first 3 bullets\")."
    }
}
