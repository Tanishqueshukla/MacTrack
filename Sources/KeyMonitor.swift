import Foundation
import CoreGraphics

/// Watches for the right Command key and swallows pointer movement while the pad is active.
/// Needs Accessibility permission.
final class KeyMonitor {
    var onRightCommand: ((Bool) -> Void)?

    private(set) var installed = false
    private(set) var rightCommandDown = false
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    var lastError: String?

    func start() -> Bool {
        gKeyMonitor = self
        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.mouseMoved.rawValue) |
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.leftMouseUp.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue)

        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                          place: .headInsertEventTap,
                                          options: .defaultTap,
                                          eventsOfInterest: mask,
                                          callback: keyTapCallback,
                                          userInfo: nil) else {
            lastError = "Could not create the key/pointer monitor. Grant Accessibility permission to MacTrack (or to Terminal if you start it from Terminal)."
            return false
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        installed = true
        return true
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }

        if type == .flagsChanged {
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            if keyCode == 54 { // right Command
                let down = event.flags.contains(.maskCommand)
                if down != rightCommandDown {
                    rightCommandDown = down
                    print("[Key] Right Command \(down ? "DOWN — pad active" : "UP — pad off")")
                    fflush(stdout)
                    onRightCommand?(down)
                }
            }
            return Unmanaged.passUnretained(event)
        }

        // While right Command is held, the pad owns the trackpad: hide pointer moves and clicks
        // from the rest of the system. Scroll and other gestures are not in this mask, so they pass.
        if rightCommandDown {
            return nil
        }
        return Unmanaged.passUnretained(event)
    }
}

private var gKeyMonitor: KeyMonitor?

private let keyTapCallback: CGEventTapCallBack = { _, type, event, _ in
    guard let monitor = gKeyMonitor else { return Unmanaged.passUnretained(event) }
    return monitor.handle(type: type, event: event)
}
