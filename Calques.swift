import AppKit

// MARK: - Calques par-dessus l'écran

/// Une fenêtre transparente, sans bord, qui laisse passer les clics et suit l'utilisateur sur tous les bureaux.
func overlayWindow(_ frame: CGRect) -> NSWindow {
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.ignoresMouseEvents = true
    window.hasShadow = false
    window.level = .statusBar
    window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
    window.isReleasedWhenClosed = false
    return window
}

/// Le dessin d'une zone : fond teinté et numéro (aperçu), ou seulement un cadre (zone partagée).
final class ZoneView: NSView {
    var number: Int?
    var highlighted = false
    var frameOnly = false
    var color = NSColor.systemOrange

    override func draw(_ dirtyRect: NSRect) {
        let inner = bounds.insetBy(dx: 3, dy: 3)
        if frameOnly {
            color.setStroke()
            let path = NSBezierPath(rect: bounds.insetBy(dx: 2, dy: 2))
            path.lineWidth = 4
            path.stroke()
            return
        }
        let shape = NSBezierPath(roundedRect: inner, xRadius: 12, yRadius: 12)
        NSColor.controlAccentColor.withAlphaComponent(highlighted ? 0.35 : 0.14).setFill()
        shape.fill()
        NSColor.controlAccentColor.withAlphaComponent(highlighted ? 0.9 : 0.5).setStroke()
        shape.lineWidth = 3
        shape.stroke()
        guard let number else { return }
        let text = NSAttributedString(string: "\(number)", attributes: [
            .font: NSFont.systemFont(ofSize: min(inner.height, inner.width) * 0.25, weight: .bold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.85)
        ])
        let size = text.size()
        text.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
    }
}

/// Les calques affichés : l'aperçu numéroté des zones et les cadres des zones partagées.
final class Overlays {
    private var preview: [NSWindow] = []
    private var borders: [NSWindow] = []
    private var hideTimer: Timer?

    /// Montre les zones numérotées. Avec duration, elles disparaissent seules.
    func showZones(_ zones: [CGRect], highlight: Int? = nil, duration: TimeInterval? = nil) {
        hideTimer?.invalidate()
        if preview.count != zones.count || zip(preview, zones).contains(where: { $0.frame != $1 }) {
            hideZones()
            preview = zones.enumerated().map { i, rect in
                let window = overlayWindow(rect)
                let view = ZoneView(frame: CGRect(origin: .zero, size: rect.size))
                view.number = i + 1
                window.contentView = view
                return window
            }
        }
        for (i, window) in preview.enumerated() {
            if let view = window.contentView as? ZoneView, view.highlighted != (i == highlight) {
                view.highlighted = i == highlight
                view.needsDisplay = true
            }
            window.orderFrontRegardless()
        }
        if let duration {
            hideTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in self?.hideZones() }
        }
    }

    func hideZones() {
        hideTimer?.invalidate()
        preview.forEach { $0.orderOut(nil) }
        preview = []
    }

    /// Cadre de couleur autour de chaque zone partagée : ce que les autres voient dans Teams.
    func showBorders(_ rects: [CGRect]) {
        borders.forEach { $0.orderOut(nil) }
        borders = rects.map { rect in
            let window = overlayWindow(rect)
            let view = ZoneView(frame: CGRect(origin: .zero, size: rect.size))
            view.frameOnly = true
            window.contentView = view
            window.orderFrontRegardless()
            return window
        }
    }
}
