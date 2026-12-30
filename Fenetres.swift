import AppKit
import ApplicationServices

// MARK: - Fenêtres des autres apps (API d'accessibilité)

enum Windows {
    /// Vrai si macOS autorise Panorama à déplacer les fenêtres. Avec ask, macOS ouvre sa demande.
    static func trusted(ask: Bool = false) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: ask] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// La fenêtre active de l'app au premier plan (jamais Panorama lui-même).
    static func focused() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let window = value, CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        return (window as! AXUIElement) // swiftlint:disable:this force_cast
    }

    /// Position (coin en haut à gauche, coordonnées de l'accessibilité) et taille de la fenêtre.
    static func frame(of window: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero, size = CGSize.zero
        guard let position = value(window, kAXPositionAttribute), AXValueGetValue(position, .cgPoint, &origin),
              let dimension = value(window, kAXSizeAttribute), AXValueGetValue(dimension, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func value(_ window: AXUIElement, _ attribute: String) -> AXValue? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, attribute as CFString, &value) == .success,
              let raw = value, CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        return (raw as! AXValue) // swiftlint:disable:this force_cast
    }

    /// Met la fenêtre dans le rectangle donné (coordonnées d'AppKit).
    @discardableResult
    static func move(_ window: AXUIElement, to rect: CGRect) -> Bool {
        let primary = NSScreen.screens.first?.frame.height ?? rect.maxY
        let target = flipped(rect, primaryHeight: primary)
        var origin = target.origin
        var size = target.size
        guard let position = AXValueCreate(.cgPoint, &origin), let dimension = AXValueCreate(.cgSize, &size) else { return false }
        // Taille, position, puis taille encore : certaines apps refusent une taille qui sortirait de l'écran.
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, dimension)
        let moved = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position) == .success
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, dimension)
        return moved
    }
}

// MARK: - Placer la fenêtre active

/// Envoie la fenêtre active dans une zone. Deux zones de suite en moins de 1,5 s : la fenêtre s'étale de l'une à l'autre.
final class Placer {
    private struct Last {
        let zone: Int
        let window: AXUIElement
        let at: Date
    }
    private var last: Last?
    var zones: () -> [CGRect] = { [] }
    var onMissingPermission: () -> Void = {}

    func place(inZone index: Int, now: Date = Date()) {
        guard Windows.trusted() else { onMissingPermission(); return }
        let all = zones()
        guard all.indices.contains(index), let window = Windows.focused() else { NSSound.beep(); return }
        var target = all[index]
        if let previous = last, previous.zone != index, now.timeIntervalSince(previous.at) < 1.5,
           CFEqual(previous.window, window), all.indices.contains(previous.zone) {
            target = spanned(from: previous.zone, to: index, in: all)
        }
        last = Last(zone: index, window: window, at: now)
        Windows.move(window, to: target)
    }

    /// Place une fenêtre précise (celle qu'on vient de glisser).
    func place(_ window: AXUIElement, inZone index: Int) {
        let all = zones()
        guard all.indices.contains(index) else { return }
        last = nil
        Windows.move(window, to: all[index])
    }
}

/// Toutes les zones entre deux zones, bornes comprises.
func spanned(from a: Int, to b: Int, in zones: [CGRect]) -> CGRect {
    union(Array(zones[min(a, b)...max(a, b)]))
}

// MARK: - Glisser une fenêtre avec ⇧ enfoncée

/// Quand une fenêtre bouge pendant un glisser avec ⇧, les zones s'affichent ; au relâché, la fenêtre prend la zone sous le pointeur.
final class DragSnapper {
    private var monitor: Any?
    private var window: AXUIElement?
    private var startFrame: CGRect?
    private var moving = false
    private var lastCheck = Date.distantPast
    var zones: () -> [CGRect] = { [] }
    var highlight: (Int?) -> Void = { _ in }
    var drop: (AXUIElement, Int) -> Void = { _, _ in }

    func start(_ enabled: Bool) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard enabled else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] event in
            self?.handle(event)
        }
    }

    private func handle(_ event: NSEvent) {
        let shift = NSEvent.modifierFlags.contains(.shift)
        if event.type == .leftMouseUp {
            if moving, shift, let window, let index = zoneIndex(at: NSEvent.mouseLocation, in: zones()) {
                drop(window, index)
            }
            highlight(nil)
            window = nil
            startFrame = nil
            moving = false
            return
        }
        // Début du glisser : on retient la fenêtre active et sa place, pour savoir si c'est elle qui bouge.
        if window == nil {
            guard Windows.trusted(), let focused = Windows.focused() else { return }
            window = focused
            startFrame = Windows.frame(of: focused)
            return
        }
        if !moving, Date().timeIntervalSince(lastCheck) > 0.05, let window, let start = startFrame {
            lastCheck = Date()
            if let now = Windows.frame(of: window), now.origin != start.origin, now.size == start.size { moving = true }
        }
        highlight(moving && shift ? zoneIndex(at: NSEvent.mouseLocation, in: zones()) : nil)
    }
}
