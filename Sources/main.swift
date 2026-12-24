import AppKit

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayController?
    private let engine = PadEngine()
    private let keyMonitor = KeyMonitor()
    private let touchEngine = TouchEngine.shared
    private var statusItem: NSStatusItem?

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

        let keyOK = keyMonitor.start()
        if keyOK {
            keyMonitor.onRightCommand = { [weak self] down in
                self?.engine.setKeyDown(down)
            }
        } else {
            print("[App] WARNING: \(keyMonitor.lastError ?? "Key monitor failed")")
        }

        print("[App] Ready. touchReader=\(touchOK ? "ok" : "FAILED") keyMonitor=\(keyOK ? "ok" : "FAILED")")
        print("[App] Hold RIGHT Command (⌘) and touch the trackpad. Release to exit the pad.")
        fflush(stdout)
    }

    private func addStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "⌘ Pad"
        let menu = NSMenu()
        let quit = NSMenuItem(title: "Quit Trackpad Prototype", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
        item.menu = menu
        statusItem = item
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

let arguments = CommandLine.arguments
if arguments.contains("--selftest") {
    SystemControls.runSelfTest()
    exit(0)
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
