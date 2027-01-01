import AppKit
import SwiftUI
import Combine
import Darwin
@preconcurrency import UserNotifications
import DayBootCore

private let kReopenNotification = Notification.Name("com.dayboot.app.reopen")

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = DayBootStore()
    let focusTimer = FocusTimerModel()
    let blocker = BlockerWindowManager()

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var companionWindow: NSWindow?
    private var rolloverTimer: Timer?
    private var inboxTimer: Timer?
    private var remindersTimer: Timer?
    private var bodyCheckTimer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var reopenDistributedObserver: NSObjectProtocol?
    private var cancellables: Set<AnyCancellable> = []
    private var lockFD: Int32 = -1

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Bulletproof single-instance guard (works even across different .app bundle paths!)
        if !acquireSingleInstanceLock() {
            DistributedNotificationCenter.default().postNotificationName(
                kReopenNotification,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            exit(0)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Regular macOS app: shows in Dock, Cmd+Tab, Stage Manager, and gives
        // the native macOS Window menu (including "Move to <iPad / Sidecar>").
        NSApp.setActivationPolicy(.regular)
        installMainMenu()

        setupMenuBar()
        observeMenuBarTitle()
        setupRolloverMonitoring()
        setupInboxPolling()
        scheduleBodyNeedsTimer()

        reopenDistributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: kReopenNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.bringPrimaryUIToFront()
            }
        }

        if store.needsDailyBoot {
            presentBlocker()
        } else if !CommandLine.arguments.contains("--background") {
            showCompanionWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        bringPrimaryUIToFront()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSApp.presentationOptions = []
        rolloverTimer?.invalidate()
        inboxTimer?.invalidate()
        remindersTimer?.invalidate()
        bodyCheckTimer?.invalidate()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        if let reopenDistributedObserver {
            DistributedNotificationCenter.default().removeObserver(reopenDistributedObserver)
        }
        if lockFD >= 0 {
            flock(lockFD, LOCK_UN)
            close(lockFD)
            lockFD = -1
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if store.isBlockerActive {
            blocker.refocusIfActive()
            return .terminateCancel
        }
        return .terminateNow
    }

    // MARK: - Single Instance Lock

    private func acquireSingleInstanceLock() -> Bool {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("DayBoot", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let lockPath = dir.appendingPathComponent("dayboot.lock").path

        let fd = open(lockPath, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { return true }
        if flock(fd, LOCK_EX | LOCK_NB) == 0 {
            lockFD = fd
            return true
        }
        close(fd)
        return false
    }

    // MARK: - Standard macOS Menu Bar (enables Cmd+C/V & Window → Move to iPad / Sidecar)

    private func installMainMenu() {
        let mainMenu = NSMenu()

        // App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "DayBoot")
        appMenu.addItem(withTitle: "Open Companion Window", action: #selector(openCompanionFromMenu), keyEquivalent: "0")
        appMenu.addItem(withTitle: "Open Morning Sheet", action: #selector(openSheetFromMenu), keyEquivalent: "n")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide DayBoot", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit DayBoot", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit Menu (restores standard Cut/Copy/Paste/Select All in SwiftUI TextFields)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Window Menu (macOS automatically appends "Move to <iPad / Sidecar>" & tiling options!)
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    @objc private func openCompanionFromMenu() {
        showCompanionWindow()
    }

    @objc private func openSheetFromMenu() {
        presentBlocker()
    }

    private func bringPrimaryUIToFront() {
        if store.needsDailyBoot || store.isBlockerActive {
            presentBlocker()
        } else {
            showCompanionWindow()
        }
    }

    // MARK: - Status Bar & Companion Window

    private func makeCompanionView(onReopen: @escaping () -> Void) -> CompanionPopoverView {
        CompanionPopoverView(
            store: store,
            focusTimer: focusTimer,
            onReopenSheet: onReopen,
            onQuit: {
                NSApp.presentationOptions = []
                NSApp.terminate(nil)
            }
        )
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "sun.horizon.fill", accessibilityDescription: "DayBoot")
            button.imagePosition = .imageLeading
            button.action = #selector(togglePopover)
            button.target = self
        }
        statusItem = item
        updateStatusBarTitle()

        let pop = NSPopover()
        pop.behavior = .transient
        pop.contentSize = NSSize(width: 400, height: 520)
        pop.contentViewController = NSHostingController(
            rootView: makeCompanionView { [weak self] in
                self?.popover?.performClose(nil)
                self?.presentBlocker()
            }
        )
        popover = pop
    }

    private func observeMenuBarTitle() {
        focusTimer.$remainingSeconds
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateStatusBarTitle() }
            .store(in: &cancellables)
        focusTimer.$label
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateStatusBarTitle() }
            .store(in: &cancellables)
        focusTimer.$isRunning
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateStatusBarTitle() }
            .store(in: &cancellables)
        store.$currentPlan
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateStatusBarTitle() }
            .store(in: &cancellables)
    }

    private func truncate(_ text: String, maxChars: Int) -> String {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count > maxChars else { return clean }
        return String(clean.prefix(maxChars - 1)) + "…"
    }

    private func updateStatusBarTitle() {
        guard let button = statusItem?.button else { return }
        if focusTimer.isRunning {
            let taskPart = truncate(focusTimer.label, maxChars: 24)
            if taskPart.isEmpty {
                button.title = " \(focusTimer.formattedRemaining)"
            } else {
                button.title = " \(taskPart) · \(focusTimer.formattedRemaining)"
            }
            button.toolTip = "\(focusTimer.label) — \(focusTimer.formattedRemaining) remaining"
        } else if let top = store.currentPlan.topPriorityTask, !top.isCompleted {
            let short = truncate(top.title, maxChars: 20)
            button.title = " \(short)"
            button.toolTip = "Top priority: \(top.title)"
        } else {
            button.title = ""
            button.toolTip = "DayBoot"
        }
    }

    @objc private func togglePopover() {
        guard let button = statusItem?.button, let popover else {
            showCompanionWindow()
            return
        }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func showCompanionWindow() {
        popover?.performClose(nil)
        if let companionWindow {
            companionWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "DayBoot"
        win.minSize = NSSize(width: 390, height: 460)
        win.isReleasedWhenClosed = false
        win.collectionBehavior = [.managed, .moveToActiveSpace]
        win.center()
        win.contentView = NSHostingView(
            rootView: makeCompanionView { [weak self] in
                self?.companionWindow?.orderOut(nil)
                self?.presentBlocker()
            }
        )
        companionWindow = win
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Blocker Control

    func presentBlocker() {
        popover?.performClose(nil)
        companionWindow?.orderOut(nil)
        blocker.present(store: store) { [weak self] in
            self?.scheduleBodyNeedsTimer()
            self?.updateStatusBarTitle()
        }
    }

    // MARK: - Wake & Rollover Detection

    private func setupRolloverMonitoring() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.checkForNewDay()
            }
        }

        rolloverTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkForNewDay()
            }
        }
    }

    private func setupInboxPolling() {
        inboxTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.store.ingestInbox()
            }
        }
        RemindersExporter.shared.export(from: store)
        remindersTimer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                RemindersExporter.shared.export(from: self.store)
            }
        }
    }

    private func checkForNewDay() {
        let rolled = store.ensureCurrentDayPlan()
        if rolled { RemindersExporter.shared.export(from: store) }
        _ = store.ingestInbox()
        if (rolled || store.needsDailyBoot) && store.settings.lockOnWakeNewDay && store.needsDailyBoot && !store.isBlockerActive {
            presentBlocker()
        }
    }

    // MARK: - Gentle Body-Needs Check-In

    private func scheduleBodyNeedsTimer() {
        bodyCheckTimer?.invalidate()
        let mins = store.settings.bodyCheckIntervalMinutes
        guard mins > 0 else { return }

        bodyCheckTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(mins * 60), repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.store.isBlockerActive else { return }
                self.postBodyCheckNotification()
            }
        }
    }

    private func postBodyCheckNotification() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Quick body & focus check"
            content.body = "Water? Food? Bathroom? Stretch? And: what main task are you on right now?"
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: "dayboot.bodycheck.\(UUID().uuidString)",
                content: content,
                trigger: nil
            )
            center.add(request)
        }
    }
}
