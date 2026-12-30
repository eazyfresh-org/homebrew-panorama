import AppKit

// MARK: - Espaces de travail, marge et apps jamais partagées

extension AppDelegate {
    var gap: CGFloat { CGFloat(store.integer(forKey: "gap")) }

    var excludedApps: Set<String> {
        get { Set(store.stringArray(forKey: "excludedApps") ?? []) }
        set { store.set(newValue.sorted(), forKey: "excludedApps") }
    }

    func workspacesMenu() -> NSMenu {
        let menu = NSMenu()
        for (i, workspace) in workspaces.all.enumerated() {
            let item = ActionItem(workspace.name) { [self] in restoreWorkspace(i) }
            if i < 9 {
                item.keyEquivalent = String(i + 1)
                item.keyEquivalentModifierMask = [.control, .option, .command]
            }
            menu.addItem(item)
        }
        if workspaces.all.isEmpty {
            let empty = NSMenuItem(title: tr("Aucun espace enregistré", "No saved workspace"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem(tr("Enregistrer la place des fenêtres…", "Save window positions…")) { [self] in saveWorkspace() })
        if !workspaces.all.isEmpty {
            let remove = NSMenu()
            for workspace in workspaces.all {
                remove.addItem(ActionItem(workspace.name) { [self] in workspaces.remove(workspace.name) })
            }
            let removeItem = NSMenuItem(title: tr("Supprimer", "Delete"), action: nil, keyEquivalent: "")
            removeItem.submenu = remove
            menu.addItem(removeItem)
        }
        return menu
    }

    func saveWorkspace() {
        guard Windows.trusted() else { accessibilityAlert(); return }
        let alert = NSAlert()
        alert.messageText = tr("Enregistrer un espace de travail", "Save a workspace")
        alert.informativeText = tr(
            "Panorama retient la zone de chaque fenêtre ouverte. ⌃⌥⌘ + le numéro de l'espace remet tout en place.",
            "Panorama remembers the zone of each open window. ⌃⌥⌘ + the workspace number puts everything back.")
        let field = NSTextField(string: tr("Espace \(workspaces.all.count + 1)", "Workspace \(workspaces.all.count + 1)"))
        field.frame = CGRect(x: 0, y: 0, width: 280, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: tr("Enregistrer", "Save"))
        alert.addButton(withTitle: tr("Annuler", "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        let name = field.stringValue.trimmingCharacters(in: .whitespaces)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let chosen = field.stringValue.trimmingCharacters(in: .whitespaces)
        let workspace = workspaces.capture(name: chosen.isEmpty ? name : chosen, layout: layoutSpec, zones: zones())
        if workspace.apps.isEmpty { NSSound.beep() }
    }

    func restoreWorkspace(_ index: Int) {
        guard workspaces.all.indices.contains(index) else { NSSound.beep(); return }
        guard Windows.trusted() else { accessibilityAlert(); return }
        let workspace = workspaces.all[index]
        if workspace.layout != layoutSpec, Layout(workspace.layout) != nil { layoutSpec = workspace.layout }
        if Workspaces.restore(workspace, zones: placementZones()) == 0 { NSSound.beep() }
    }

    func gapMenu() -> NSMenu {
        let menu = NSMenu()
        for (points, fr, en) in [(0, "Aucune", "None"), (8, "Petite (8 points)", "Small (8 points)"), (16, "Grande (16 points)", "Large (16 points)")] {
            menu.addItem(ActionItem(tr(fr, en), checked: Int(gap) == points) { store.set(points, forKey: "gap") })
        }
        return menu
    }

    func excludedAppsMenu() -> NSMenu {
        let menu = NSMenu()
        let info = NSMenuItem(title: tr("Cochées : jamais visibles dans le partage", "Checked: never visible in the share"), action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)
        var names: [String: String] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular
            && app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            if let id = app.bundleIdentifier { names[id] = app.localizedName ?? id }
        }
        for id in excludedApps where names[id] == nil { names[id] = id }
        for (id, name) in names.sorted(by: { $0.value.localizedCaseInsensitiveCompare($1.value) == .orderedAscending }) {
            menu.addItem(ActionItem(name, checked: excludedApps.contains(id)) { [self] in
                if excludedApps.contains(id) { excludedApps.remove(id) } else { excludedApps.insert(id) }
                if sharing.isOpen { sharing.restart() }
            })
        }
        return menu
    }
}
