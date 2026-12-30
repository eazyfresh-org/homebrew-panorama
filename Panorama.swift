import AppKit
import ServiceManagement

// MARK: - App

let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
let store = UserDefaults.standard

/// L'écran découpé en zones : le plus large (l'ultra-large), sinon l'écran principal.
func panoramaScreen() -> NSScreen? {
    NSScreen.screens.max { $0.frame.width / $0.frame.height < $1.frame.width / $1.frame.height } ?? NSScreen.main
}

/// Un élément de menu qui appelle une fonction : plus simple qu'un sélecteur par action.
final class ActionItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, key: String = "", modifiers: NSEvent.ModifierFlags = [], checked: Bool = false, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
        keyEquivalentModifierMask = modifiers
        state = checked ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("init(coder:) n'est pas utilisé") }

    @objc private func fire() { run() }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let overlays = Overlays()
    let placer = Placer()
    let snapper = DragSnapper()
    let workspaces = Workspaces()
    let updater = Updater()
    lazy var sharing = Sharing(selected: Set(store.array(forKey: "sharedZones") as? [Int] ?? [1]))

    var layoutSpec: String {
        get { store.string(forKey: "layout") ?? presetLayouts[0].spec }
        set { store.set(newValue, forKey: "layout"); layoutChanged() }
    }
    var layout: Layout { Layout(layoutSpec) ?? Layout(presetLayouts[0].spec)! }

    func zones() -> [CGRect] {
        guard let screen = panoramaScreen() else { return [] }
        return layout.zones(in: screen.visibleFrame)
    }

    /// Les zones où vont les fenêtres : celles de la disposition, moins la marge choisie entre deux fenêtres.
    func placementZones() -> [CGRect] {
        guard let screen = panoramaScreen() else { return [] }
        return layout.zones(in: screen.visibleFrame.insetBy(dx: gap / 2, dy: gap / 2), gap: gap)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        store.register(defaults: ["borders": true, "dragSnap": true, "checkUpdates": true])
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: "Panorama")
            button.toolTip = "Panorama"
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        placer.zones = { [self] in placementZones() }
        placer.onMissingPermission = { [self] in accessibilityAlert() }
        snapper.zones = { [self] in zones() }
        snapper.highlight = { [self] index in
            if let index { overlays.showZones(zones(), highlight: index) } else { overlays.hideZones() }
        }
        snapper.drop = { [self] window, index in placer.place(window, inZone: index) }
        snapper.start(store.bool(forKey: "dragSnap"))

        sharing.screen = { panoramaScreen() }
        sharing.zones = { [self] in zones() }
        sharing.changed = { [self] in sharingChanged() }
        sharing.excludedApps = { [self] in excludedApps }
        // Une app jamais partagée qui s'ouvre pendant le partage : la capture repart pour l'exclure aussi.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil,
                                                          queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let self, sharing.isOpen, let id = app?.bundleIdentifier, excludedApps.contains(id) else { return }
            sharing.restart()
        }

        HotKeys.shared.place = { [self] index in
            placer.place(inZone: index)
            overlays.showZones(zones(), highlight: index, duration: 0.6)
        }
        HotKeys.shared.toggleShare = { [self] index in
            guard index < zones().count else { NSSound.beep(); return }
            sharing.toggle(index)
        }
        HotKeys.shared.toggleWindow = { [self] in sharing.toggleWindow() }
        HotKeys.shared.restore = { [self] index in restoreWorkspace(index) }
        HotKeys.shared.register()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.layoutChanged() }
        updater.start()
        // Utilisé par la CI pour vérifier que l'app sait se remplacer elle-même.
        if CommandLine.arguments.contains("--relaunch") { try? relaunch() }
        if !store.bool(forKey: "welcomed") {
            store.set(true, forKey: "welcomed")
            welcome()
        }
    }

    func layoutChanged() {
        overlays.showZones(zones(), duration: 1.2)
        if sharing.isOpen { sharing.restart() }
        sharingChanged()
    }

    func sharingChanged() {
        store.set(Array(sharing.selected).sorted(), forKey: "sharedZones")
        let all = zones()
        overlays.showBorders(sharing.isOpen && store.bool(forKey: "borders") ? sharing.activeZones.map { all[$0] } : [])
        statusItem.button?.image = NSImage(systemSymbolName: sharing.isOpen ? "rectangle.inset.filled.and.person.filled" : "rectangle.split.3x1",
                                           accessibilityDescription: "Panorama")
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let count = layout.zoneCount
        if let item = updateItem() {
            menu.addItem(item)
            menu.addItem(.separator())
        }
        let digits = (1...9).map(String.init)

        let layoutItem = NSMenuItem(title: tr("Disposition", "Layout"), action: nil, keyEquivalent: "")
        layoutItem.submenu = layoutsMenu()
        menu.addItem(layoutItem)
        menu.addItem(ActionItem(tr("Afficher les zones", "Show zones")) { [self] in overlays.showZones(zones(), duration: 2) })
        let workspacesItem = NSMenuItem(title: tr("Espaces de travail", "Workspaces"), action: nil, keyEquivalent: "")
        workspacesItem.submenu = workspacesMenu()
        menu.addItem(workspacesItem)

        menu.addItem(.separator())
        menu.addItem(header(tr("Placer la fenêtre active", "Move the active window")))
        for i in 0..<count {
            menu.addItem(ActionItem(tr("Zone \(i + 1)", "Zone \(i + 1)"), key: digits[i], modifiers: [.control, .option]) { [self] in
                placer.place(inZone: i)
            })
        }

        menu.addItem(.separator())
        menu.addItem(header(tr("Partager dans Teams", "Share in Teams")))
        for i in 0..<count {
            menu.addItem(ActionItem(tr("Zone \(i + 1)", "Zone \(i + 1)"), key: digits[i], modifiers: [.control, .option, .shift],
                                    checked: sharing.selected.contains(i)) { [self] in sharing.toggle(i) })
        }
        let active = sharing.activeZones
        menu.addItem(ActionItem(sharing.isOpen ? tr("Arrêter le partage", "Stop sharing")
                                               : tr("Ouvrir la fenêtre de partage", "Open the share window"),
                                key: "0", modifiers: [.control, .option]) { [self] in sharing.toggleWindow() })
        if sharing.isOpen {
            let shown = active.isEmpty ? tr("aucune zone", "no zone") : tr("zones ", "zones ") + zoneList(active)
            let info = NSMenuItem(title: tr("Dans Teams, partage la fenêtre « \(Sharing.windowTitle) » (\(shown))",
                                            "In Teams, share the “\(Sharing.windowTitle)” window (\(shown))"),
                                  action: nil, keyEquivalent: "")
            info.isEnabled = false
            menu.addItem(info)
        }

        menu.addItem(.separator())
        let optionsItem = NSMenuItem(title: tr("Options", "Options"), action: nil, keyEquivalent: "")
        optionsItem.submenu = optionsMenu()
        menu.addItem(optionsItem)
        menu.addItem(ActionItem(tr("Quitter Panorama", "Quit Panorama") + "  (\(appVersion))", key: "q", modifiers: .command) {
            NSApp.terminate(nil)
        })
    }

    /// En haut du menu : la mise à jour disponible, ou en cours.
    private func updateItem() -> NSMenuItem? {
        if updater.updating {
            let item = NSMenuItem(title: tr("Mise à jour en cours…", "Updating…"), action: nil, keyEquivalent: "")
            item.isEnabled = false
            return item
        }
        guard let version = updater.available else { return nil }
        return ActionItem(tr("Mettre à jour vers la \(version)…", "Update to \(version)…")) { [self] in updater.showUpdate() }
    }

    private func layoutsMenu() -> NSMenu {
        let layouts = NSMenu()
        for preset in presetLayouts {
            layouts.addItem(ActionItem(tr(preset.fr, preset.en) + "  (\(preset.spec))", checked: layoutSpec == preset.spec) { [self] in
                layoutSpec = preset.spec
            })
        }
        layouts.addItem(.separator())
        let custom = !presetLayouts.contains { $0.spec == layoutSpec }
        layouts.addItem(ActionItem(custom ? tr("Personnalisée (\(layoutSpec))…", "Custom (\(layoutSpec))…") : tr("Personnalisée…", "Custom…"),
                                   checked: custom) { [self] in askCustomLayout() })
        return layouts
    }

    private func optionsMenu() -> NSMenu {
        let options = NSMenu()
        options.addItem(ActionItem(tr("Cadre autour des zones partagées", "Border around shared zones"),
                                   checked: store.bool(forKey: "borders")) { [self] in
            store.set(!store.bool(forKey: "borders"), forKey: "borders")
            sharingChanged()
        })
        options.addItem(ActionItem(tr("Glisser une fenêtre avec ⇧ pour la mettre dans une zone", "Drag a window with ⇧ to snap it to a zone"),
                                   checked: store.bool(forKey: "dragSnap")) { [self] in
            store.set(!store.bool(forKey: "dragSnap"), forKey: "dragSnap")
            snapper.start(store.bool(forKey: "dragSnap"))
        })
        let gapItem = NSMenuItem(title: tr("Marge entre les fenêtres", "Gap between windows"), action: nil, keyEquivalent: "")
        gapItem.submenu = gapMenu()
        options.addItem(gapItem)
        let hiddenItem = NSMenuItem(title: tr("Apps jamais partagées", "Never shared apps"), action: nil, keyEquivalent: "")
        hiddenItem.submenu = excludedAppsMenu()
        options.addItem(hiddenItem)
        options.addItem(ActionItem(tr("Ouvrir au démarrage du Mac", "Open at login"), checked: SMAppService.mainApp.status == .enabled) {
            do {
                if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
            } catch {
                SMAppService.openSystemSettingsLoginItems()
            }
        })
        options.addItem(ActionItem(tr("Vérifier les mises à jour chaque jour", "Check for updates daily"), checked: updater.enabled) { [self] in
            updater.enabled.toggle()
        })
        options.addItem(.separator())
        options.addItem(ActionItem(tr("Autorisations…", "Permissions…")) { [self] in permissionsAlert() })
        options.addItem(ActionItem(tr("Aide et raccourcis…", "Help and shortcuts…")) { [self] in welcome() })
        return options
    }

    private func header(_ title: String) -> NSMenuItem {
        if #available(macOS 14.0, *) { return NSMenuItem.sectionHeader(title: title) }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    // MARK: Fenêtres de dialogue

    private func askCustomLayout() {
        let alert = NSAlert()
        alert.messageText = tr("Disposition personnalisée", "Custom layout")
        alert.informativeText = tr(
            "Largeur de chaque colonne en %, de gauche à droite. « :2 » coupe une colonne en deux lignes.\n"
                + "Exemples : 20,60,20 · 25:2,50,25:2 · 40,30,30 (9 zones au plus).",
            "Width of each column in %, left to right. “:2” splits a column into two rows.\n"
                + "Examples: 20,60,20 · 25:2,50,25:2 · 40,30,30 (9 zones at most).")
        let field = NSTextField(string: layoutSpec)
        field.frame = CGRect(x: 0, y: 0, width: 280, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: tr("Annuler", "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let spec = field.stringValue.replacingOccurrences(of: " ", with: "")
        if Layout(spec) != nil { layoutSpec = spec } else { NSSound.beep(); askCustomLayout() }
    }

    func accessibilityAlert() {
        let alert = NSAlert()
        alert.messageText = tr("Autorise Panorama à déplacer les fenêtres", "Allow Panorama to move windows")
        alert.informativeText = tr(
            "Active Panorama dans Réglages Système > Confidentialité et sécurité > Accessibilité. "
                + "Après une mise à jour, retire Panorama de la liste puis ajoute-le à nouveau.",
            "Turn on Panorama in System Settings > Privacy & Security > Accessibility. After an update, remove Panorama from the list and add it again.")
        alert.addButton(withTitle: tr("Ouvrir les Réglages", "Open Settings"))
        alert.addButton(withTitle: tr("Plus tard", "Later"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { _ = Windows.trusted(ask: true) }
    }

    private func permissionsAlert() {
        let ax = Windows.trusted(), screen = CGPreflightScreenCaptureAccess()
        let alert = NSAlert()
        alert.messageText = tr("Autorisations", "Permissions")
        let yes = tr("oui", "yes"), no = tr("non", "no")
        alert.informativeText = tr(
            "Accessibilité (placer les fenêtres) : \(ax ? yes : no)\nEnregistrement de l'écran (partager des zones) : \(screen ? yes : no)\n\n"
                + "À régler dans Réglages Système > Confidentialité et sécurité. macOS les redemande après chaque mise à jour de Panorama.",
            "Accessibility (move windows): \(ax ? yes : no)\nScreen Recording (share zones): \(screen ? yes : no)\n\n"
                + "Set them in System Settings > Privacy & Security. macOS asks again after each Panorama update.")
        alert.addButton(withTitle: "OK")
        if !ax { alert.addButton(withTitle: tr("Demander l'accessibilité", "Ask for Accessibility")) }
        if !screen { alert.addButton(withTitle: tr("Demander l'enregistrement", "Ask for Screen Recording")) }
        NSApp.activate(ignoringOtherApps: true)
        let answer = alert.runModal()
        let second = NSApplication.ModalResponse.alertSecondButtonReturn, third = NSApplication.ModalResponse.alertThirdButtonReturn
        if answer == second, !ax { _ = Windows.trusted(ask: true) }
        if (answer == second && ax) || answer == third { CGRequestScreenCaptureAccess() }
    }

    private func welcome() {
        let alert = NSAlert()
        alert.messageText = tr("Panorama est dans la barre des menus", "Panorama is in the menu bar")
        alert.informativeText = tr("""
            ⌃⌥1…9 : met la fenêtre active dans la zone 1 à 9. Deux zones de suite : la fenêtre s'étale sur les deux.
            ⇧ en glissant une fenêtre : les zones s'affichent, relâche pour la placer.
            ⌃⌥⇧1…9 : ajoute ou retire une zone du partage.
            ⌃⌥0 : ouvre ou ferme la fenêtre de partage.
            ⌃⌥⌘1…9 : remet un espace de travail (menu Espaces de travail).

            Dans Teams, partage la fenêtre « \(Sharing.windowTitle) » : elle montre seulement les zones choisies, côte à côte. \
            Tu peux changer de zones sans relancer le partage.
            """, """
            ⌃⌥1…9: moves the active window to zone 1 to 9. Two zones in a row: the window spans both.
            ⇧ while dragging a window: zones show up, release to snap it.
            ⌃⌥⇧1…9: adds or removes a zone from the share.
            ⌃⌥0: opens or closes the share window.
            ⌃⌥⌘1…9: restores a workspace (Workspaces menu).

            In Teams, share the “\(Sharing.windowTitle)” window: it shows only the chosen zones, side by side. \
            You can change zones without restarting the share.
            """)
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        overlays.showZones(zones(), duration: 2)
    }
}

@main
enum Main {
    @MainActor static func main() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--lang"), i + 1 < args.count { french = args[i + 1] == "fr" }
        if args.contains("--version") { print(appVersion); exit(0) }
        if args.contains("--selftest") { exit(selfTest() ? 0 : 1) }
        if args.contains("--unregister") { try? SMAppService.mainApp.unregister(); exit(0) }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
