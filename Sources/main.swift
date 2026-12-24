import AppKit
import ApplicationServices
import ServiceManagement

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayController?
    private let engine = PadEngine()
    private let keyMonitor = KeyMonitor()
    private let touchEngine = TouchEngine.shared
    private var statusItem: NSStatusItem?
    private var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        overlay = OverlayController()
        engine.onChange = { [weak self] state in
            self?.overlay?.update(state)
        }

        addStatusItem()

        let touchOK = touchEngine.start()
        touchEngine.onTouches = { [weak self] touches in
            self?.engine.handleTouches(touches)
        }

        let keyOK = startKeyMonitor()

        print("[App] Ready. touchReader=\(touchOK ? "ok" : "FAILED") keyMonitor=\(keyOK ? "ok" : "FAILED")")
        print("[App] Hold RIGHT Command (⌘) and touch the trackpad. Release to exit the pad.")
        fflush(stdout)

        if !touchOK {
            showInfo(title: "No trackpad found",
                     text: "MacTrack could not read a trackpad on this Mac.\n\nUse the built-in trackpad or connect a Magic Trackpad, then open MacTrack again.")
        }
        if !keyOK {
            askForAccessibility()
        }
    }

    // MARK: - Key monitor and Accessibility permission

    private func startKeyMonitor() -> Bool {
        guard keyMonitor.start() else { return false }
        keyMonitor.onRightCommand = { [weak self] down in
            self?.engine.setKeyDown(down)
        }
        permissionTimer?.invalidate()
        permissionTimer = nil
        print("[App] Accessibility OK — key monitor running")
        fflush(stdout)
        return true
    }

    private func askForAccessibility() {
        let alert = NSAlert()
        alert.messageText = "Allow MacTrack to control the trackpad"
        alert.informativeText = """
        MacTrack needs Accessibility permission to see the right Command key and the trackpad edges.

        1. Click Open Settings.
        2. Find MacTrack in the list and turn it on.
        3. Come back to MacTrack. It starts working by itself.
        """
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Later")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            openAccessibilitySettings()
        }
        startPermissionTimer()
    }

    private func openAccessibilitySettings() {
        // Asking with prompt=true adds MacTrack to the Accessibility list if it is not there yet.
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func startPermissionTimer() {
        guard permissionTimer == nil else { return }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            guard let self = self, AXIsProcessTrusted() else { return }
            if self.startKeyMonitor() {
                self.showInfo(title: "MacTrack is ready",
                              text: "Hold the right Command key (⌘) and touch the trackpad.\n\nRelease the key to go back to normal.")
            }
        }
    }

    // MARK: - Menu bar

    private func addStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "⌘ Pad"
        let menu = NSMenu()

        let how = NSMenuItem(title: "How to Use…", action: #selector(showHowTo), keyEquivalent: "")
        how.target = self
        menu.addItem(how)

        let perm = NSMenuItem(title: "Accessibility Permission…", action: #selector(openPermissionFromMenu), keyEquivalent: "")
        perm.target = self
        menu.addItem(perm)

        let login = NSMenuItem(title: "Start at Login", action: #selector(toggleLoginItem(_:)), keyEquivalent: "")
        login.target = self
        login.state = loginItemEnabled() ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit MacTrack", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        item.menu = menu
        statusItem = item
    }

    @objc private func showHowTo() {
        showInfo(title: "How to Use MacTrack", text: """
        Hold the right Command key (⌘) and touch the trackpad. Release the key to stop.

        Left edge: slide up and down for volume.
        Right edge: slide up and down for brightness.
        Top edge: Previous, Play/Pause, Next.
        Bottom edge: Copy, Paste, Undo.
        Middle: draw a circle to open Mission Control.

        Two fingers make MacTrack step aside, so scroll, pinch and swipe work as usual.
        """)
    }

    private func loginItemEnabled() -> Bool {
        SMAppService.mainApp.status == .enabled
    }

    @objc private func toggleLoginItem(_ sender: NSMenuItem) {
        let service = SMAppService.mainApp
        do {
            if loginItemEnabled() {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            showInfo(title: "Could not change Start at Login",
                     text: "\(error.localizedDescription)\n\nOpen System Settings → General → Login Items and add MacTrack by hand.")
        }
        sender.state = loginItemEnabled() ? .on : .off
    }

    @objc private func openPermissionFromMenu() {
        if AXIsProcessTrusted() {
            showInfo(title: "Accessibility is allowed",
                     text: "MacTrack already has Accessibility permission.")
            return
        }
        openAccessibilitySettings()
        startPermissionTimer()
    }

    private func showInfo(title: String, text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

// MARK: - Demo mode: feed fake touches to test the whole pad without a finger

func runDemo(engine: PadEngine, completion: @escaping () -> Void) {
    print("[Demo] Starting synthetic touch test")
    engine.setKeyDown(true)

    var steps: [(Double, () -> Void)] = []

    func touch(_ id: Int32, _ state: Int32, _ x: Double, _ y: Double) -> TouchPoint {
        TouchPoint(id: id, state: state, x: x, y: y, size: 0.4)
    }

    // 1. Left edge slider: slide from 30% to 65%.
    for i in 0...12 {
        let y = 0.30 + (0.65 - 0.30) * Double(i) / 12.0
        steps.append((Double(i) * 0.03, { engine.handleTouches([touch(1, i == 0 ? 3 : 4, 0.09, y)]) }))
    }
    steps.append((0.42, { engine.handleTouches([]) }))

    // 2. Right edge slider: brightness to 55%.
    for i in 0...8 {
        let y = 0.35 + (0.55 - 0.35) * Double(i) / 8.0
        steps.append((0.50 + Double(i) * 0.03, { engine.handleTouches([touch(2, i == 0 ? 3 : 4, 0.91, y)]) }))
    }
    steps.append((0.80, { engine.handleTouches([]) }))

    // 3. Draw a circle in the middle.
    let circlePoints = 40
    for i in 0...circlePoints {
        let angle = Double(i) / Double(circlePoints) * 2 * Double.pi
        let x = 0.50 + 0.18 * cos(angle)
        let y = 0.50 + 0.18 * sin(angle)
        steps.append((0.95 + Double(i) * 0.02, { engine.handleTouches([touch(3, i == 0 ? 3 : 4, x, y)]) }))
    }
    steps.append((0.95 + Double(circlePoints + 2) * 0.02, { engine.handleTouches([]) }))

    // 4. Draw a straight line: should not match.
    for i in 0...10 {
        let x = 0.30 + 0.30 * Double(i) / 10.0
        steps.append((1.90 + Double(i) * 0.02, { engine.handleTouches([touch(4, i == 0 ? 3 : 4, x, 0.40)]) }))
    }
    steps.append((2.15, { engine.handleTouches([]) }))

    // 5. Two fingers: pad must cancel and stay out of the way.
    steps.append((2.25, {
        engine.handleTouches([touch(5, 3, 0.50, 0.50), touch(6, 3, 0.60, 0.50)])
    }))
    steps.append((2.35, { engine.handleTouches([]) }))

    // 6. Top strip button 2 (Play/Pause), pressed and released.
    steps.append((2.45, { engine.handleTouches([touch(7, 3, 0.66, 0.91)]) }))
    steps.append((2.55, { engine.handleTouches([]) }))

    for (delay, action) in steps {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: action)
    }
    let end = (steps.last?.0 ?? 2.5) + 0.6
    DispatchQueue.main.asyncAfter(deadline: .now() + end) {
        engine.setKeyDown(false)
        print("[Demo] Done.")
        completion()
    }
}

// MARK: - Entry point

func runLoginItemCommand(_ action: String) -> Int32 {
    let service = SMAppService.mainApp
    switch action {
    case "install":
        do {
            try service.register()
        } catch {
            print("[LoginItem] register failed: \(error.localizedDescription)")
            return 1
        }
    case "remove":
        do {
            try service.unregister()
        } catch {
            print("[LoginItem] unregister failed: \(error.localizedDescription)")
            return 1
        }
    default:
        break
    }
    let enabled = service.status == .enabled
    print("[LoginItem] status: \(enabled ? "enabled" : "not enabled (code \(service.status.rawValue))")")
    return (enabled || action == "remove") ? 0 : 1
}

let arguments = CommandLine.arguments
if arguments.contains("--selftest") {
    SystemControls.runSelfTest()
    exit(0)
}
if let index = arguments.firstIndex(of: "--login-item") {
    let action = index + 1 < arguments.count ? arguments[index + 1] : "status"
    exit(runLoginItemCommand(action))
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate

if arguments.contains("--demo") {
    let engine = PadEngine()
    let overlay = OverlayController()
    engine.onChange = { overlay.update($0) }
    print("[Demo] Fake touches will run for about 4 seconds. Watch the pad and the log.")
    fflush(stdout)
    runDemo(engine: engine) {
        exit(0)
    }
    app.run()
} else {
    app.run()
}
