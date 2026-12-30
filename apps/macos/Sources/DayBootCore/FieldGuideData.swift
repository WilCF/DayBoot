import Foundation

/// Original, public-domain coaching cards (Unlicense) covering everyday ADHD
/// friction patterns. Written clean-room; see docs/ATTRIBUTIONS.md for
/// conceptual inspirations and further reading links.
public struct FieldGuideEntry: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let category: String
    public let shift: String
    public let tryNow: String
    public let furtherNote: String

    public init(id: String, title: String, category: String, shift: String, tryNow: String, furtherNote: String) {
        self.id = id
        self.title = title
        self.category = category
        self.shift = shift
        self.tryNow = tryNow
        self.furtherNote = furtherNote
    }
}

public enum FieldGuideData {
    public static let mantras: [String] = [
        "Consistency follows support, not pressure.",
        "Start tiny—contact counts as progress.",
        "Today's energy sets today's scope.",
        "Good enough finishes the job.",
        "Park the detour, keep the main thread.",
        "One visible step is plenty to begin.",
        "Curiosity beats self-criticism every time."
    ]

    public static let entries: [FieldGuideEntry] = [
        FieldGuideEntry(
            id: "tiny-start",
            title: "Hard to start",
            category: "Starting",
            shift: "Drop the threshold until starting feels effortless.",
            tryNow: "Pick one physical move that takes under 30 seconds—open the file, grab the folder, or write a rough title. Stop there if you want.",
            furtherNote: "Momentum usually shows up after contact, rarely before."
        ),
        FieldGuideEntry(
            id: "frozen",
            title: "Stuck / frozen",
            category: "Starting",
            shift: "Calm your body first before chasing output.",
            tryNow: "Take three slow exhales, unclench your jaw, and notice what feels blocked: unclear steps, too much noise, low fuel, or worry.",
            furtherNote: "Treating freeze like laziness usually makes it stickier."
        ),
        FieldGuideEntry(
            id: "visible-step",
            title: "Vague task",
            category: "Starting",
            shift: "Replace abstract goals with a camera-visible action.",
            tryNow: "Rewrite the item so an observer could literally see you doing step one (e.g., \"Draft 3 bullets\" instead of \"Report\").",
            furtherNote: "Fuzzy tasks drain working memory before you even begin."
        ),
        FieldGuideEntry(
            id: "finish-line",
            title: "Unclear finish line",
            category: "Finishing",
            shift: "Define \"done enough\" before polishing forever.",
            tryNow: "Write one line describing the minimum acceptable result. When you hit that line, close the loop.",
            furtherNote: "Perfectionism often disguises itself as \"just one more tweak.\""
        ),
        FieldGuideEntry(
            id: "warmup",
            title: "Cold, boring task",
            category: "Energy",
            shift: "Preview for two minutes instead of committing to finish.",
            tryNow: "Launch the 2-minute warm-up timer. Read the first page, lay out materials, or talk through the idea aloud.",
            furtherNote: "Low-stakes contact lowers resistance rapidly."
        ),
        FieldGuideEntry(
            id: "side-quest",
            title: "New idea mid-task",
            category: "Focus",
            shift: "Save the spark safely without abandoning your lane.",
            tryNow: "Open the Park tab, jot one short line, and return directly to the task in front of you.",
            furtherNote: "Your brain trusts a capture list it knows you will check."
        ),
        FieldGuideEntry(
            id: "time-drift",
            title: "Time slipping away",
            category: "Time",
            shift: "Put remaining time where your eyes can see it.",
            tryNow: "Start a visible focus block timer and add a small buffer for switching tasks or standing up.",
            furtherNote: "External clocks beat internal guesswork."
        ),
        FieldGuideEntry(
            id: "waiting-mode",
            title: "Stuck waiting on a meeting",
            category: "Time",
            shift: "Let a timer guard the appointment for you.",
            tryNow: "Enter the meeting time in Time Box, pick a safe 15- or 30-minute task, and stop checking the clock.",
            furtherNote: "You only need a clear exit bell, not an empty afternoon."
        ),
        FieldGuideEntry(
            id: "emotional-wall",
            title: "Heavy resistance / dread",
            category: "Feelings",
            shift: "Acknowledge what feels hard about the task first.",
            tryNow: "Ask: am I worried about judgment, past setbacks, boredom, or doing it wrong? Name it neutrally, then shrink the task to 2 minutes.",
            furtherNote: "Removing shame often unlocks movement faster than willpower."
        ),
        FieldGuideEntry(
            id: "self-criticism",
            title: "Harsh inner loop",
            category: "Feelings",
            shift: "Keep accountability without turning a slip into identity.",
            tryNow: "Write the plain fact (\"I skipped the email yesterday\") separately from the story (\"I always fail\"). Then choose one tiny reset.",
            furtherNote: "Practical repair works; beating yourself up stalls you."
        ),
        FieldGuideEntry(
            id: "body-check",
            title: "Foggy or irritable",
            category: "Body & Rest",
            shift: "Scan basic needs before blaming your focus.",
            tryNow: "Run a 30-second sweep: water, snack, meds, bathroom, stretch, screen brightness, noise level, rest.",
            furtherNote: "Delayed body cues often masquerade as sudden burnout."
        ),
        FieldGuideEntry(
            id: "low-battery",
            title: "Low-energy day",
            category: "Body & Rest",
            shift: "Shrink the plan to match the battery you actually have.",
            tryNow: "Switch Capacity to Low / Minimum Viable Day. One anchor task + meds/food/water + `meditate` is a complete day.",
            furtherNote: "Restoring capacity tomorrow matters more than forcing output today."
        ),
        FieldGuideEntry(
            id: "attention-trail",
            title: "Hard to stop or switch",
            category: "Finishing",
            shift: "Leave breadcrumbs so stepping away feels safe.",
            tryNow: "Use the Wrap tab to jot three lines: where I paused, the next tiny step, and one win from today.",
            furtherNote: "Clear stopping notes cut tomorrow's restart friction in half."
        )
    ]

    public static func entries(for category: String) -> [FieldGuideEntry] {
        entries.filter { $0.category == category }
    }

    public static var categories: [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for entry in entries {
            if seen.insert(entry.category).inserted {
                ordered.append(entry.category)
            }
        }
        return ordered
    }
}
