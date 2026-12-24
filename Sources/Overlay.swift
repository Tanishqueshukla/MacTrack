import AppKit

/// A borderless, click-through panel that shows the pad while right Command is held.
final class OverlayController {
    private var panel: NSPanel?
    private let view = PadView()

    init() {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = NSSize(width: 720, height: 470)
        let origin = NSPoint(x: frame.midX - size.width / 2,
                             y: frame.minY + max(40, frame.height * 0.10))
        let panel = NSPanel(contentRect: NSRect(origin: origin, size: size),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered,
                            defer: false)
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentView = view
        panel.isReleasedWhenClosed = false
        self.panel = panel
    }

    func update(_ state: PadState) {
        view.state = state
        view.needsDisplay = true
        guard let panel = panel else { return }
        if state.active {
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
        }
    }
}

final class PadView: NSView {
    var state = PadState()

    private let colorVolume = NSColor(calibratedRed: 0.30, green: 0.86, blue: 0.50, alpha: 1)
    private let colorBrightness = NSColor(calibratedRed: 1.00, green: 0.78, blue: 0.25, alpha: 1)
    private let colorMedia = NSColor(calibratedRed: 0.36, green: 0.66, blue: 1.00, alpha: 1)
    private let colorEdit = NSColor(calibratedRed: 0.74, green: 0.52, blue: 1.00, alpha: 1)
    private let colorPad = NSColor(calibratedWhite: 1.0, alpha: 1)

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let s = state

        // Panel background.
        let panelRect = bounds.insetBy(dx: 1, dy: 1)
        let bgPath = NSBezierPath(roundedRect: panelRect, xRadius: 28, yRadius: 28)
        NSColor(calibratedWhite: 0.055, alpha: 0.88).setFill()
        bgPath.fill()
        NSColor(calibratedWhite: 1, alpha: 0.18).setStroke()
        bgPath.lineWidth = 1
        bgPath.stroke()

        // Layout: a header line at the top, then the pad with the same proportions as a trackpad.
        let headerHeight: CGFloat = 38
        let padRect = NSRect(x: 22, y: 22,
                             width: bounds.width - 44,
                             height: bounds.height - 22 - headerHeight - 10)
        let edgeW = padRect.width * CGFloat(PadEngine.edge)
        let edgeH = padRect.height * CGFloat(PadEngine.edge)
        let innerW = padRect.width - 2 * edgeW
        let innerH = padRect.height - 2 * edgeH

        let leftRect = NSRect(x: padRect.minX, y: padRect.minY, width: edgeW, height: padRect.height)
        let rightRect = NSRect(x: padRect.maxX - edgeW, y: padRect.minY, width: edgeW, height: padRect.height)
        let topRect = NSRect(x: padRect.minX + edgeW, y: padRect.maxY - edgeH, width: innerW, height: edgeH)
        let bottomRect = NSRect(x: padRect.minX + edgeW, y: padRect.minY, width: innerW, height: edgeH)
        let middleRect = NSRect(x: padRect.minX + edgeW, y: padRect.minY + edgeH, width: innerW, height: innerH)

        // Header message.
        let header = NSRect(x: 24, y: bounds.height - headerHeight - 6, width: bounds.width - 48, height: headerHeight - 6)
        if let message = s.message {
            drawCentered(message, in: header, font: .systemFont(ofSize: 14, weight: .semibold),
                         color: NSColor(calibratedWhite: 1, alpha: 0.95))
        }

        // Middle draw pad.
        drawZone(middleRect, color: colorPad, active: s.activeZone == .pad && s.fingerX != nil)
        if s.stroke.isEmpty {
            let hintRect = NSRect(x: middleRect.minX + 12, y: middleRect.midY - 16, width: middleRect.width - 24, height: 32)
            drawCentered("Draw a circle here → Mission Control", in: hintRect,
                         font: .systemFont(ofSize: 15, weight: .medium),
                         color: NSColor(calibratedWhite: 1, alpha: 0.55))
        } else {
            let path = NSBezierPath()
            path.lineWidth = 3
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            for (i, p) in s.stroke.enumerated() {
                let pt = NSPoint(x: padRect.minX + p.x * padRect.width,
                                 y: padRect.minY + p.y * padRect.height)
                if i == 0 { path.move(to: pt) } else { path.line(to: pt) }
            }
            NSColor(calibratedWhite: 1, alpha: 0.9).setStroke()
            path.stroke()
        }

        // Left edge: volume slider.
        drawZone(leftRect, color: colorVolume, active: s.activeZone == .left)
        drawSliderFill(in: leftRect, fraction: CGFloat(s.volume), color: colorVolume)
        drawZoneLabels(in: leftRect, title: "Volume", value: s.activeZone == .left || s.volume > 0 ? "\(Int((s.volume * 100).rounded()))%" : "0%")

        // Right edge: brightness slider.
        drawZone(rightRect, color: colorBrightness, active: s.activeZone == .right)
        drawSliderFill(in: rightRect, fraction: CGFloat(s.brightness), color: colorBrightness)
        drawZoneLabels(in: rightRect, title: "Brightness", value: "\(Int((s.brightness * 100).rounded()))%")

        // Top edge: media buttons.
        drawZone(topRect, color: colorMedia, active: s.activeZone == .top)
        drawButtons(in: topRect, color: colorMedia, labels: ["Previous", "Play/Pause", "Next"],
                    pressed: s.activeZone == .top ? s.pressedButton : nil, fontSize: 11.5)

        // Bottom edge: editing buttons.
        drawZone(bottomRect, color: colorEdit, active: s.activeZone == .bottom)
        drawButtons(in: bottomRect, color: colorEdit, labels: ["Copy", "Paste", "Undo"],
                    pressed: s.activeZone == .bottom ? s.pressedButton : nil, fontSize: 12.5)

        // Finger position dot.
        if let fx = s.fingerX, let fy = s.fingerY {
            let pt = NSPoint(x: padRect.minX + CGFloat(fx) * padRect.width,
                             y: padRect.minY + CGFloat(fy) * padRect.height)
            let dotColor: NSColor
            switch s.activeZone {
            case .left: dotColor = colorVolume
            case .right: dotColor = colorBrightness
            case .top: dotColor = colorMedia
            case .bottom: dotColor = colorEdit
            default: dotColor = NSColor.white
            }
            let dot = NSBezierPath(ovalIn: NSRect(x: pt.x - 9, y: pt.y - 9, width: 18, height: 18))
            NSColor(calibratedWhite: 0, alpha: 0.35).setFill()
            dot.fill()
            let inner = NSBezierPath(ovalIn: NSRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12))
            dotColor.setFill()
            inner.fill()
        }
        _ = ctx
    }

    // MARK: - Drawing helpers

    private func drawZone(_ rect: NSRect, color: NSColor, active: Bool) {
        let path = NSBezierPath(roundedRect: rect, xRadius: 14, yRadius: 14)
        color.withAlphaComponent(active ? 0.30 : 0.11).setFill()
        path.fill()
        color.withAlphaComponent(active ? 0.95 : 0.50).setStroke()
        path.lineWidth = active ? 2.0 : 1.4
        path.stroke()
    }

    private func drawSliderFill(in rect: NSRect, fraction: CGFloat, color: NSColor) {
        let inset = rect.insetBy(dx: 4, dy: 4)
        let clamped = max(0, min(1, fraction))
        let fillHeight = inset.height * clamped
        guard fillHeight > 1 else { return }
        let fillRect = NSRect(x: inset.minX, y: inset.minY, width: inset.width, height: fillHeight)
        let path = NSBezierPath(roundedRect: fillRect, xRadius: 10, yRadius: 10)
        color.withAlphaComponent(0.50).setFill()
        path.fill()
    }

    private func drawZoneLabels(in rect: NSRect, title: String, value: String) {
        let titleRect = NSRect(x: rect.minX + 4, y: rect.midY + 2, width: rect.width - 8, height: 22)
        drawCentered(title, in: titleRect, font: .systemFont(ofSize: 13, weight: .semibold),
                     color: NSColor(calibratedWhite: 1, alpha: 0.95))
        let valueRect = NSRect(x: rect.minX + 4, y: rect.midY - 22, width: rect.width - 8, height: 22)
        drawCentered(value, in: valueRect, font: .systemFont(ofSize: 12.5, weight: .medium),
                     color: NSColor(calibratedWhite: 1, alpha: 0.75))
    }

    private func drawButtons(in rect: NSRect, color: NSColor, labels: [String], pressed: Int?, fontSize: CGFloat) {
        let gap: CGFloat = 4
        let inset = rect.insetBy(dx: 4, dy: 4)
        let count = CGFloat(labels.count)
        let cellW = (inset.width - gap * (count - 1)) / count
        for (i, label) in labels.enumerated() {
            let cell = NSRect(x: inset.minX + CGFloat(i) * (cellW + gap), y: inset.minY, width: cellW, height: inset.height)
            let path = NSBezierPath(roundedRect: cell, xRadius: 10, yRadius: 10)
            let isPressed = pressed == i
            if isPressed {
                color.withAlphaComponent(0.75).setFill()
                path.fill()
            } else {
                NSColor(calibratedWhite: 1, alpha: 0.06).setFill()
                path.fill()
            }
            drawCentered(label, in: cell, font: .systemFont(ofSize: fontSize, weight: isPressed ? .bold : .medium),
                         color: NSColor(calibratedWhite: 1, alpha: isPressed ? 1.0 : 0.85))
        }
    }

    private func drawCentered(_ text: String, in rect: NSRect, font: NSFont, color: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let drawRect = NSRect(x: rect.minX, y: rect.midY - size.height / 2, width: rect.width, height: size.height)
        (text as NSString).draw(in: drawRect, withAttributes: attrs)
    }
}
