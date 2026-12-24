import Foundation
import CoreGraphics

enum PadZone: String {
    case left, right, top, bottom, pad
}

struct PadState {
    var active = false
    var volume: Float = 0
    var brightness: Float = 0
    var activeZone: PadZone?
    var fingerX: Double?
    var fingerY: Double?
    var pressedButton: Int?
    var stroke: [CGPoint] = []
    var message: String?
}

/// The pad logic: decides which zone a finger is in and runs actions.
/// All methods run on the main thread.
final class PadEngine {
    static let edge: Double = 0.18          // width of each edge zone, in trackpad units
    static let buttonsPerStrip = 3

    private(set) var state = PadState()
    var onChange: ((PadState) -> Void)?

    private(set) var keyDown = false
    private var interaction: Interaction?
    private var waitForRelease = false
    private var lastSliderLog: TimeInterval = 0
    private var brightnessWarningShown = false

    private enum Interaction {
        case slider(PadZone, id: Int32)
        case buttons(PadZone, id: Int32)
        case draw(id: Int32)

        var id: Int32 {
            switch self {
            case .slider(_, let id), .buttons(_, let id), .draw(let id): return id
            }
        }
    }

    // MARK: - Key state

    func setKeyDown(_ down: Bool) {
        guard down != keyDown else { return }
        keyDown = down
        if down {
            interaction = nil
            state = PadState(active: true,
                             volume: SystemControls.getVolume(),
                             brightness: SystemControls.getBrightness() ?? 0,
                             message: "Right ⌘ held — slide the edges, tap a button, draw a circle")
            print("[Pad] Volume \(percent(state.volume)), brightness \(percent(state.brightness))")
        } else {
            interaction = nil
            waitForRelease = true
            state = PadState(active: false)
        }
        publish()
    }

    // MARK: - Touches

    func handleTouches(_ all: [TouchPoint]) {
        let active = all.filter { $0.state == 3 || $0.state == 4 }
        let count = active.count

        guard keyDown else {
            if count == 0 {
                waitForRelease = false
                interaction = nil
            }
            return
        }

        // Two or more fingers: leave the gesture to macOS and cancel any pad action.
        if count >= 2 {
            if interaction != nil {
                print("[Pad] 2+ fingers — pad cancelled, macOS takes over")
                interaction = nil
                waitForRelease = true
                state.activeZone = nil
                state.pressedButton = nil
                state.stroke = []
            }
            state.fingerX = nil
            state.fingerY = nil
            publish()
            return
        }

        guard let touch = active.first else {
            // No finger on the pad.
            if interaction != nil {
                finishInteraction()
            }
            waitForRelease = false
            state.fingerX = nil
            state.fingerY = nil
            publish()
            return
        }

        state.fingerX = touch.x
        state.fingerY = touch.y

        if let interaction = interaction {
            if touch.id == interaction.id {
                updateInteraction(interaction, touch: touch)
            } else {
                // A different finger: the old one is gone.
                finishInteraction()
            }
        } else if !waitForRelease && touch.state == 3 {
            beginInteraction(touch)
        }
        publish()
    }

    private func beginInteraction(_ touch: TouchPoint) {
        let zone = zoneFor(x: touch.x, y: touch.y)
        state.activeZone = zone
        state.message = nil
        state.pressedButton = nil
        state.stroke = []

        switch zone {
        case .left, .right:
            interaction = .slider(zone, id: touch.id)
            print("[Pad] slider \(zone == .left ? "volume" : "brightness") started")
            applySlider(zone, y: touch.y)
        case .top, .bottom:
            interaction = .buttons(zone, id: touch.id)
            state.pressedButton = buttonIndex(x: touch.x)
        case .pad:
            interaction = .draw(id: touch.id)
            state.stroke = [CGPoint(x: touch.x, y: touch.y)]
        }
    }

    private func updateInteraction(_ interaction: Interaction, touch: TouchPoint) {
        switch interaction {
        case .slider(let zone, _):
            applySlider(zone, y: touch.y)
        case .buttons(let zone, _):
            if zoneFor(x: touch.x, y: touch.y) == zone {
                state.pressedButton = buttonIndex(x: touch.x)
            } else {
                state.pressedButton = nil
            }
        case .draw:
            if let last = state.stroke.last {
                let dx = touch.x - Double(last.x)
                let dy = touch.y - Double(last.y)
                if (dx * dx + dy * dy) > 0.00006 {
                    state.stroke.append(CGPoint(x: touch.x, y: touch.y))
                }
            } else {
                state.stroke.append(CGPoint(x: touch.x, y: touch.y))
            }
        }
    }

    private func finishInteraction() {
        guard let interaction = interaction else { return }
        self.interaction = nil
        waitForRelease = true

        switch interaction {
        case .slider(let zone, _):
            let value = zone == .left ? state.volume : state.brightness
            state.message = "\(zone == .left ? "Volume" : "Brightness") \(percent(value))"
            print("[Pad] slider finished: \(zone == .left ? "volume" : "brightness") \(percent(value))")

        case .buttons(let zone, _):
            if let index = state.pressedButton {
                runButton(zone: zone, index: index)
            }

        case .draw:
            let points = state.stroke
            if Self.isCircle(points) {
                print("[Pad] shape: CIRCLE (\(points.count) points) → Mission Control")
                state.message = "Circle → Mission Control"
                SystemControls.missionControl()
            } else if points.count >= 6 {
                print("[Pad] shape: not recognized (\(points.count) points)")
                state.message = "Shape not recognized"
            }
            state.stroke = []
        }

        state.activeZone = nil
        state.pressedButton = nil
    }

    private func runButton(zone: PadZone, index: Int) {
        if zone == .top {
            switch index {
            case 0:
                SystemControls.mediaPrev()
                print("[Pad] button: Previous track")
                state.message = "Previous track"
            case 1:
                SystemControls.mediaPlayPause()
                print("[Pad] button: Play/Pause")
                state.message = "Play/Pause"
            default:
                SystemControls.mediaNext()
                print("[Pad] button: Next track")
                state.message = "Next track"
            }
        } else {
            switch index {
            case 0:
                SystemControls.copySelection()
                print("[Pad] button: Copy")
                state.message = "Copy"
            case 1:
                SystemControls.pasteClipboard()
                print("[Pad] button: Paste")
                state.message = "Paste"
            default:
                SystemControls.undoLast()
                print("[Pad] button: Undo")
                state.message = "Undo"
            }
        }
    }

    // MARK: - Sliders

    private func applySlider(_ zone: PadZone, y: Double) {
        let value = Float(max(0, min(1, y)))
        if zone == .left {
            guard abs(value - state.volume) > 0.004 else { return }
            state.volume = value
            SystemControls.setVolume(value)
        } else {
            guard abs(value - state.brightness) > 0.004 else { return }
            state.brightness = value
            if !SystemControls.setBrightness(value) && !brightnessWarningShown {
                brightnessWarningShown = true
                print("[Pad] WARNING: brightness API did not accept the change")
            }
        }
        let now = Date().timeIntervalSince1970
        if now - lastSliderLog > 0.12 {
            lastSliderLog = now
            print("[Pad] \(zone == .left ? "volume" : "brightness") → \(percent(value))")
        }
    }

    // MARK: - Geometry

    func zoneFor(x: Double, y: Double) -> PadZone {
        if x <= Self.edge { return .left }
        if x >= 1 - Self.edge { return .right }
        if y >= 1 - Self.edge { return .top }
        if y <= Self.edge { return .bottom }
        return .pad
    }

    func buttonIndex(x: Double) -> Int {
        let inner = 1 - 2 * Self.edge
        let fraction = (x - Self.edge) / inner
        let index = Int(fraction * Double(Self.buttonsPerStrip))
        return max(0, min(Self.buttonsPerStrip - 1, index))
    }

    private func percent(_ value: Float) -> String {
        "\(Int((max(0, min(1, value)) * 100).rounded()))%"
    }

    private func publish() {
        onChange?(state)
    }

    // MARK: - Shape recognition (circle only)

    static func isCircle(_ raw: [CGPoint]) -> Bool {
        guard raw.count >= 8 else { return false }

        // Drop points that are too close together.
        var pts: [CGPoint] = [raw[0]]
        for p in raw.dropFirst() {
            if let last = pts.last, hypot(p.x - last.x, p.y - last.y) > 0.003 {
                pts.append(p)
            }
        }
        guard pts.count >= 8 else { return false }

        var lengths: [CGFloat] = []
        var total: CGFloat = 0
        for i in 1..<pts.count {
            let d = hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)
            lengths.append(d)
            total += d
        }
        guard total > 0.4 else { return false }

        // Resample to 48 evenly spaced points.
        let n = 48
        var res: [CGPoint] = []
        res.reserveCapacity(n)
        var segIndex = 0
        var travelled: CGFloat = 0
        let step = total / CGFloat(n)
        for k in 0..<n {
            let target = step * CGFloat(k)
            while segIndex < lengths.count - 1 && travelled + lengths[segIndex] < target {
                travelled += lengths[segIndex]
                segIndex += 1
            }
            let segLen = lengths[segIndex]
            let t = segLen > 0 ? (target - travelled) / segLen : 0
            let a = pts[segIndex], b = pts[segIndex + 1]
            res.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
        }

        // Round overall size and shape.
        let xs = res.map { $0.x }
        let ys = res.map { $0.y }
        guard let minX = xs.min(), let maxX = xs.max(),
              let minY = ys.min(), let maxY = ys.max() else { return false }
        let w = maxX - minX, h = maxY - minY
        guard w > 0.12, h > 0.12 else { return false }
        let aspect = w / h
        guard aspect > 0.45, aspect < 2.2 else { return false }

        // Points should sit at a steady distance from the centre.
        let cx = xs.reduce(0, +) / CGFloat(n)
        let cy = ys.reduce(0, +) / CGFloat(n)
        let radii = res.map { hypot($0.x - cx, $0.y - cy) }
        let meanRadius = radii.reduce(0, +) / CGFloat(n)
        guard meanRadius > 0.05 else { return false }
        guard let minR = radii.min(), let maxR = radii.max() else { return false }
        guard maxR < meanRadius * 1.9, minR > meanRadius * 0.45 else { return false }

        // One full turn around the centre, mostly in one direction.
        var sweep: CGFloat = 0
        var absSweep: CGFloat = 0
        for i in 0..<n {
            let p1 = res[i], p2 = res[(i + 1) % n]
            let a1 = atan2(p1.y - cy, p1.x - cx)
            let a2 = atan2(p2.y - cy, p2.x - cx)
            var delta = a2 - a1
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            sweep += delta
            absSweep += abs(delta)
        }
        guard abs(sweep) > .pi * 1.75 else { return false } // at least ~315 degrees
        guard abs(sweep) > absSweep * 0.85 else { return false }

        // The stroke should end near where it started.
        let gap = hypot(res[n - 1].x - res[0].x, res[n - 1].y - res[0].y)
        guard gap < max(0.06, meanRadius * 0.7) else { return false }

        return true
    }
}
