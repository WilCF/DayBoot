import AppKit
import SwiftUI
import DayBootCore

final class BlockerPanelWindow: NSWindow {
    var allowDismissal: Bool = false
    var onEmergencyShortcut: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        if allowDismissal {
            super.cancelOperation(sender)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // Keyboard-accessible Emergency Unlock chord: Cmd+Shift+Option+E
        if !allowDismissal && flags == [.command, .shift, .option] && key == "e" {
            onEmergencyShortcut?()
            return true
        }

        if !allowDismissal && flags.contains(.command) {
            // Allow Cut/Copy/Paste/SelectAll inside text inputs; block app-exit/hide chords.
            if ["q", "w", "h", "m"].contains(key) {
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

struct DisplayChoice: Identifiable, Equatable {
    let id: CGDirectDisplayID
    let name: String
}

@MainActor
final class DisplayController: ObservableObject {
    @Published var availableDisplays: [DisplayChoice] = []
    @Published var selectedDisplayID: CGDirectDisplayID?
    var onSelectDisplay: ((CGDirectDisplayID) -> Void)?

    func refresh(current: CGDirectDisplayID?) {
        let choices: [DisplayChoice] = NSScreen.screens.enumerated().map { idx, screen in
            let id = Self.displayID(for: screen)
            let name = screen.localizedName.isEmpty ? "Display \(idx + 1)" : screen.localizedName
            return DisplayChoice(id: id, name: name)
        }
        availableDisplays = choices
        if let current, choices.contains(where: { $0.id == current }) {
            selectedDisplayID = current
        } else {
            selectedDisplayID = choices.first?.id
        }
    }

    func select(_ id: CGDirectDisplayID) {
        guard id != selectedDisplayID else { return }
        selectedDisplayID = id
        onSelectDisplay?(id)
    }

    static func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

@MainActor
final class BlockerWindowManager {
    private var windows: [BlockerPanelWindow] = []
    private var screenObserver: NSObjectProtocol?
    private weak var store: DayBootStore?
    private var onUnlocked: (() -> Void)?
    private let emergencySignal = EmergencyTrigger()
    private let displayController = DisplayController()
    private var preferredDisplayID: CGDirectDisplayID?

    func present(store: DayBootStore, onUnlocked: @escaping () -> Void) {
        self.store = store
        self.onUnlocked = onUnlocked
        store.isBlockerActive = true

        displayController.onSelectDisplay = { [weak self] id in
            self?.preferredDisplayID = id
            self?.rebuildWindows()
        }

        applyKioskLock(true)
        rebuildWindows()

        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.store?.isBlockerActive == true else { return }
                    self.rebuildWindows()
                }
            }
        }

        NSApp.activate(ignoringOtherApps: true)
    }

    func dismiss() {
        for window in windows {
            window.allowDismissal = true
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()

        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }

        applyKioskLock(false)
        store?.isBlockerActive = false
        onUnlocked?()
    }

    func refocusIfActive() {
        guard store?.isBlockerActive == true else { return }
        applyKioskLock(true)
        NSApp.activate(ignoringOtherApps: true)
        windows.first(where: { $0.canBecomeKey })?.makeKeyAndOrderFront(nil)
    }

    private func applyKioskLock(_ locked: Bool) {
        if locked {
            let options: NSApplication.PresentationOptions = [
                .hideDock,
                .hideMenuBar,
                .disableProcessSwitching,
                .disableHideApplication,
                .disableSessionTermination
            ]
            NSApp.presentationOptions = options
        } else {
            NSApp.presentationOptions = []
        }
    }

    private func rebuildWindows() {
        for window in windows {
            window.allowDismissal = true
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()

        guard let store else { return }
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }

        let targetScreen: NSScreen = {
            if let preferredDisplayID,
               let match = screens.first(where: { DisplayController.displayID(for: $0) == preferredDisplayID }) {
                return match
            }
            return NSScreen.main ?? screens[0]
        }()

        let targetID = DisplayController.displayID(for: targetScreen)
        preferredDisplayID = targetID
        displayController.refresh(current: targetID)

        for screen in screens {
            let window = BlockerPanelWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            window.setFrame(screen.frame, display: true)
            window.isReleasedWhenClosed = false
            window.level = .screenSaver
            window.backgroundColor = NSColor(srgbRed: 0.067, green: 0.071, blue: 0.078, alpha: 1.0)
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            window.hidesOnDeactivate = false
            window.isOpaque = true
            window.onEmergencyShortcut = { [weak self] in
                Task { @MainActor in
                    self?.emergencySignal.requestId += 1
                }
            }

            if screen == targetScreen {
                let root = DailyBootView(
                    store: store,
                    emergencyTrigger: emergencySignal,
                    displayController: displayController,
                    onUnlock: { [weak self] in
                        self?.dismiss()
                    }
                )
                window.contentView = NSHostingView(rootView: root)
                window.makeKeyAndOrderFront(nil)
            } else {
                let otherName = targetScreen.localizedName.isEmpty ? "your main display" : targetScreen.localizedName
                let secondaryView = SecondaryScreenCurtainView(targetDisplayName: otherName) { [weak self] in
                    let thisID = DisplayController.displayID(for: screen)
                    self?.preferredDisplayID = thisID
                    self?.rebuildWindows()
                }
                window.contentView = NSHostingView(rootView: secondaryView)
                window.orderFrontRegardless()
            }
            windows.append(window)
        }
    }
}

@MainActor
final class EmergencyTrigger: ObservableObject {
    @Published var requestId: Int = 0
}

struct SecondaryScreenCurtainView: View {
    var targetDisplayName: String
    var onMoveHere: () -> Void

    var body: some View {
        ZStack {
            DayBootTheme.canvasBackdrop.ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "sun.horizon.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(DayBootTheme.sageBanner)
                    .accessibilityHidden(true)
                Text("Plan your day on \(targetDisplayName)")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                Text("Once your morning sheet is complete, all screens unlock together.")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.68))
                Button("Move Sheet to This Screen", action: onMoveHere)
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.14))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
            }
        }
    }
}
