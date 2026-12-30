import AppKit
import SwiftUI
import Combine
@preconcurrency import UserNotifications
import DayBootCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = DayBootStore()
    let focusTimer = FocusTimerModel()
    let blocker = BlockerWindowManager()

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var companionWindow: NSWindow?
    private var rolloverTimer: Timer?
    private var bodyCheckTimer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupMenuBar()
        observeMenuBarTitle()
        setupRolloverMonitoring()
        scheduleBodyNeedsTimer()

        if store.needsDailyBoot {
            presentBlocker()
        } else if !CommandLine.arguments.contains("--background") {
            // When launched manually after today's sheet is already completed,
            // open the companion immediately so the app visibly responds
            // (important on notched MacBooks or when menu-bar hiding tools are used).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.showCompanion()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if store.needsDailyBoot || store.isBlockerActive {
            presentBlocker()
        } else {
            showCompanion()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSApp.presentationOptions = []
        rolloverTimer?.invalidate()
        bodyCheckTimer?.invalidate()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if store.isBlockerActive {
            blocker.refocusIfActive()
            return .terminateCancel
        }
        return .terminateNow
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
            rootView: CompanionPopoverView(
                store: store,
                focusTimer: focusTimer,
                onReopenSheet: { [weak self] in
                    self?.popover?.performClose(nil)
                    self?.presentBlocker()
                },
                onQuit: {
                    NSApp.presentationOptions = []
                    NSApp.terminate(nil)
                }
            )
        )
        popover = pop
    }

    private func observeMenuBarTitle() {
        focusTimer.$remainingSeconds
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

    private func updateStatusBarTitle() {
        guard let button = statusItem?.button else { return }
        if focusTimer.isRunning {
            button.title = " \(focusTimer.formattedRemaining)"
        } else if let top = store.currentPlan.topPriorityTask, !top.isCompleted {
            let short = top.title.count > 18 ? String(top.title.prefix(17)) + "…" : top.title
            button.title = " \(short)"
        } else {
            button.title = ""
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

    private func showCompanion() {
        if let button = statusItem?.button,
           let win = button.window,
           win.frame.minX > 0,
           win.frame.maxX <= (NSScreen.main?.frame.maxX ?? 2000),
           let popover {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        showCompanionWindow()
    }

    private func showCompanionWindow() {
        if let companionWindow {
            companionWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 410, height: 540),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "DayBoot"
        win.isReleasedWhenClosed = false
        win.center()
        win.contentView = NSHostingView(
            rootView: CompanionPopoverView(
                store: store,
                focusTimer: focusTimer,
                onReopenSheet: { [weak self] in
                    self?.companionWindow?.orderOut(nil)
                    self?.presentBlocker()
                },
                onQuit: {
                    NSApp.presentationOptions = []
                    NSApp.terminate(nil)
                }
            )
        )
        companionWindow = win
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func presentBlocker() {
        popover?.performClose(nil)
        companionWindow?.orderOut(nil)
        blocker.present(store: store) { [weak self] in
            self?.scheduleBodyNeedsTimer()
            self?.updateStatusBarTitle()
        }
    }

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

    private func checkForNewDay() {
        let rolled = store.ensureCurrentDayPlan()
        if (rolled || store.needsDailyBoot) && store.settings.lockOnWakeNewDay && store.needsDailyBoot && !store.isBlockerActive {
            presentBlocker()
        }
    }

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
