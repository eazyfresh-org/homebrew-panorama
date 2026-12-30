import AppKit
import CoreMedia
import ScreenCaptureKit

// MARK: - Partage de zones

/// Reçoit les images d'une zone et les affiche dans son calque de la fenêtre de partage.
final class ZoneOutput: NSObject, SCStreamOutput {
    let layer: CALayer

    init(layer: CALayer) {
        self.layer = layer
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let pixels = sampleBuffer.imageBuffer,
              let surface = CVPixelBufferGetIOSurface(pixels)?.takeUnretainedValue() else { return }
        DispatchQueue.main.async { [layer] in
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.contents = surface
            CATransaction.commit()
        }
    }
}

/// Le contenu de la fenêtre que l'on partage dans Teams : les zones choisies, côte à côte.
final class ShareView: NSView {
    private(set) var tiles: [CALayer] = []
    private var sizes: [CGSize] = []
    private let hint = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        hint.textColor = .secondaryLabelColor
        hint.alignment = .center
        hint.font = .systemFont(ofSize: 15)
        addSubview(hint)
    }

    required init?(coder: NSCoder) { nil }

    /// Prépare un calque par zone, dans l'ordre des zones.
    func setZones(_ sizes: [CGSize], message: String) {
        tiles.forEach { $0.removeFromSuperlayer() }
        self.sizes = sizes
        tiles = sizes.map { _ in
            let tile = CALayer()
            tile.contentsGravity = .resizeAspect
            tile.backgroundColor = NSColor(white: 0.08, alpha: 1).cgColor
            layer?.addSublayer(tile)
            return tile
        }
        hint.stringValue = message
        hint.isHidden = !sizes.isEmpty
        needsLayout = true
    }

    override func layout() {
        super.layout()
        hint.frame = bounds.insetBy(dx: 20, dy: bounds.height / 2 - 14)
        let (total, frames) = composition(of: sizes)
        guard total.width > 0 else { return }
        let fit = fitted(total, in: CGSize(width: bounds.width, height: bounds.height))
        let scale = total.width > 0 ? fit.width / total.width : 1
        let offset = CGPoint(x: (bounds.width - fit.width) / 2, y: (bounds.height - fit.height) / 2)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (tile, frame) in zip(tiles, frames) {
            // composition() compte y depuis le haut ; le calque de la vue, depuis le bas.
            tile.frame = CGRect(x: offset.x + frame.minX * scale, y: offset.y + (total.height - frame.maxY) * scale,
                                width: frame.width * scale, height: frame.height * scale)
        }
        CATransaction.commit()
    }
}

/// Filme les zones choisies avec ScreenCaptureKit et les montre dans la fenêtre « Panorama — partage ».
final class Sharing: NSObject, SCStreamDelegate, NSWindowDelegate {
    private(set) var selected: Set<Int> = []
    private var window: NSWindow?
    private let view = ShareView(frame: CGRect(x: 0, y: 0, width: 1280, height: 720))
    private var streams: [SCStream] = []
    private var outputs: [ZoneOutput] = []
    private var generation = 0
    var screen: () -> NSScreen? = { NSScreen.main }
    var zones: () -> [CGRect] = { [] }
    var changed: () -> Void = {}
    /// Identifiants des apps jamais partagées, même quand elles passent dans une zone partagée.
    var excludedApps: () -> Set<String> = { [] }

    static let windowTitle = "Panorama — " + tr("partage", "share")

    var isOpen: Bool { window?.isVisible == true }

    init(selected: Set<Int>) {
        self.selected = selected
        super.init()
    }

    /// Zones partagées qui existent dans la disposition actuelle, dans l'ordre.
    var activeZones: [Int] {
        selected.filter { $0 < zones().count }.sorted()
    }

    func toggle(_ zone: Int) {
        if selected.contains(zone) { selected.remove(zone) } else { selected.insert(zone) }
        if isOpen { restart() } else if !selected.isEmpty { open() }
        changed()
    }

    func set(_ zones: Set<Int>) {
        selected = zones
        if isOpen { restart() }
        changed()
    }

    func toggleWindow() {
        if isOpen { close() } else { open() }
    }

    func open() {
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            permissionAlert()
            return
        }
        if window == nil {
            let w = NSWindow(contentRect: view.frame, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.title = Sharing.windowTitle
            w.contentView = view
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.collectionBehavior = [.canJoinAllSpaces]
            w.setFrameAutosaveName("PanoramaPartage")
            if !w.setFrameUsingName("PanoramaPartage") { w.center() }
            window = w
        }
        window?.orderFrontRegardless()
        restart()
        changed()
    }

    func close() {
        window?.orderOut(nil)
        stop()
        changed()
    }

    func windowWillClose(_ notification: Notification) {
        stop()
        DispatchQueue.main.async { self.changed() }
    }

    private func stop() {
        generation += 1
        streams.forEach { $0.stopCapture(completionHandler: nil) }
        streams = []
        outputs = []
    }

    /// Relance la capture avec les zones choisies (après un changement de zone, de disposition ou d'écran).
    func restart() {
        stop()
        let chosen = activeZones
        let all = zones()
        let rects = chosen.map { all[$0] }
        view.setZones(rects.map(\.size), message: tr("Choisis une zone à partager : ⌃⌥⇧ + son numéro, ou le menu Panorama.",
                                                     "Pick a zone to share: ⌃⌥⇧ + its number, or the Panorama menu."))
        if let w = window {
            if rects.isEmpty {
                // Sans zone, la fenêtre redevient libre de ses proportions.
                w.contentResizeIncrements = NSSize(width: 1, height: 1)
            } else {
                let size = composition(of: rects.map(\.size)).size
                let content = w.contentRect(forFrameRect: w.frame)
                let target = keepingArea(content.size, aspect: size)
                var frame = w.frameRect(forContentRect: CGRect(origin: content.origin, size: target))
                frame.origin.y += w.frame.height - frame.height
                w.setFrame(frame, display: true)
                w.contentAspectRatio = size
            }
        }
        guard !rects.isEmpty, let screen = screen(),
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return }
        let displayID = CGDirectDisplayID(number.uint32Value)
        let scale = screen.backingScaleFactor
        let screenFrame = screen.frame
        let tiles = view.tiles
        let current = generation
        let excluded = excludedApps()
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
            DispatchQueue.main.async {
                guard current == self.generation else { return }
                guard let content, let display = content.displays.first(where: { $0.displayID == displayID }) else {
                    NSLog("Panorama : écran introuvable pour la capture (\(error?.localizedDescription ?? "?"))")
                    return
                }
                // Panorama s'exclut de la capture (pas de fenêtre de partage dans le partage, ni de cadres),
                // avec les apps que l'utilisateur ne veut jamais montrer.
                let hidden = excluded
                let skipped = content.applications.filter {
                    $0.processID == ProcessInfo.processInfo.processIdentifier || hidden.contains($0.bundleIdentifier)
                }
                let filter = SCContentFilter(display: display, excludingApplications: skipped, exceptingWindows: [])
                for (rect, tile) in zip(rects, tiles) {
                    self.capture(captureRect(rect, screenFrame: screenFrame), scale: scale, filter: filter, into: tile)
                }
            }
        }
    }

    private func capture(_ rect: CGRect, scale: CGFloat, filter: SCContentFilter, into tile: CALayer) {
        let config = SCStreamConfiguration()
        config.sourceRect = rect
        config.width = Int(rect.width * scale)
        config.height = Int(rect.height * scale)
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = true
        config.queueDepth = 5
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        let output = ZoneOutput(layer: tile)
        do {
            try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: DispatchQueue(label: "panorama.capture"))
        } catch {
            NSLog("Panorama : capture impossible (\(error.localizedDescription))")
            return
        }
        streams.append(stream)
        outputs.append(output)
        stream.startCapture { error in
            if let error { NSLog("Panorama : la capture n'a pas démarré (\(error.localizedDescription))") }
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        NSLog("Panorama : capture arrêtée (\(error.localizedDescription))")
    }

    private func permissionAlert() {
        let alert = NSAlert()
        alert.messageText = tr("Autorise l'enregistrement de l'écran", "Allow screen recording")
        alert.informativeText = tr(
            "Pour partager des zones, Panorama doit filmer l'écran. "
                + "Active Panorama dans Réglages Système > Confidentialité et sécurité > Enregistrement de l'écran, puis relance Panorama.",
            "To share zones, Panorama needs to record the screen. "
                + "Turn on Panorama in System Settings > Privacy & Security > Screen Recording, then relaunch Panorama.")
        alert.addButton(withTitle: tr("Ouvrir les Réglages", "Open Settings"))
        alert.addButton(withTitle: tr("Plus tard", "Later"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
