import AppKit
import ApplicationServices

// MARK: - Espaces de travail

/// Une disposition enregistrée : pour chaque app, la zone de chacune de ses fenêtres, de gauche à droite.
struct Workspace: Codable, Equatable {
    var name: String
    var layout: String
    var apps: [String: [Int]]
}

extension Windows {
    /// Les fenêtres normales d'une app, sans les fenêtres réduites dans le Dock ni les panneaux.
    static func standardWindows(of pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let list = value as? [AXUIElement] else { return [] }
        return list.filter { window in
            var subrole: CFTypeRef?, minimized: CFTypeRef?
            AXUIElementCopyAttributeValue(window, kAXSubroleAttribute as CFString, &subrole)
            AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimized)
            return (subrole as? String) == kAXStandardWindowSubrole as String && (minimized as? Bool) != true
        }
    }
}

/// Zone de chaque fenêtre (cadres en coordonnées d'AppKit), triée de gauche à droite ; nil si la fenêtre n'est dans aucune zone.
func zonesOf(_ frames: [CGRect], in zones: [CGRect]) -> [Int] {
    frames.sorted { $0.minX < $1.minX }.compactMap { zoneIndex(at: CGPoint(x: $0.midX, y: $0.midY), in: zones) }
}

final class Workspaces {
    private(set) var all: [Workspace]
    private let key = "workspaces"

    init() {
        all = (store.data(forKey: key)).flatMap { try? JSONDecoder().decode([Workspace].self, from: $0) } ?? []
    }

    private func save() {
        if let data = try? JSONEncoder().encode(all) { store.set(data, forKey: key) }
    }

    /// Relève où sont les fenêtres de chaque app ouverte. Un nom déjà pris remplace l'espace existant.
    func capture(name: String, layout: String, zones: [CGRect]) -> Workspace {
        let primary = NSScreen.screens.first?.frame.height ?? 0
        var apps: [String: [Int]] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular
            && app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            guard let id = app.bundleIdentifier else { continue }
            let frames = Windows.standardWindows(of: app.processIdentifier).compactMap(Windows.frame(of:))
                .map { flipped($0, primaryHeight: primary) }
            let placed = zonesOf(frames, in: zones)
            if !placed.isEmpty { apps[id] = placed }
        }
        let workspace = Workspace(name: name, layout: layout, apps: apps)
        if let i = all.firstIndex(where: { $0.name == name }) { all[i] = workspace } else { all.append(workspace) }
        save()
        return workspace
    }

    func remove(_ name: String) {
        all.removeAll { $0.name == name }
        save()
    }

    /// Remet chaque fenêtre des apps ouvertes dans sa zone. Les apps fermées sont ignorées.
    /// Une app qui a plus de fenêtres qu'au moment de l'enregistrement : les fenêtres en trop gardent leur place.
    static func restore(_ workspace: Workspace, zones: [CGRect]) -> Int {
        var moved = 0
        for app in NSWorkspace.shared.runningApplications {
            guard let id = app.bundleIdentifier, let wanted = workspace.apps[id] else { continue }
            let primary = NSScreen.screens.first?.frame.height ?? 0
            let windows = Windows.standardWindows(of: app.processIdentifier)
                .compactMap { w in Windows.frame(of: w).map { (w, flipped($0, primaryHeight: primary)) } }
                .sorted { $0.1.minX < $1.1.minX }
            for ((window, _), zone) in zip(windows, wanted) where zones.indices.contains(zone) {
                if Windows.move(window, to: zones[zone]) { moved += 1 }
            }
        }
        return moved
    }
}
