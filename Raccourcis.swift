import Carbon
import Foundation

// MARK: - Raccourcis globaux

/// ⌃⌥1…9 place la fenêtre active dans une zone, ⌃⌥⇧1…9 ajoute ou retire la zone du partage,
/// ⌃⌥0 ouvre ou ferme le partage, ⌃⌥⌘1…9 remet un espace de travail. Carbon : aucune autorisation n'est nécessaire.
final class HotKeys {
    static let shared = HotKeys()
    /// Codes des touches 1 à 9 puis 0 sur un clavier Mac (les mêmes en AZERTY : ce sont des positions).
    static let digitKeys: [UInt32] = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29]

    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    var place: (Int) -> Void = { _ in }
    var toggleShare: (Int) -> Void = { _ in }
    var toggleWindow: () -> Void = {}
    var restore: (Int) -> Void = { _ in }

    func register() {
        unregister()
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            DispatchQueue.main.async { HotKeys.shared.fire(id.id) }
            return noErr
        }, 1, &spec, nil, &handler)
        let base = UInt32(controlKey | optionKey)
        for (i, key) in HotKeys.digitKeys.prefix(9).enumerated() {
            add(key, base, id: UInt32(i + 1))
            add(key, base | UInt32(shiftKey), id: UInt32(101 + i))
            add(key, base | UInt32(cmdKey), id: UInt32(301 + i))
        }
        add(HotKeys.digitKeys[9], base, id: 200)
    }

    func unregister() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    private func add(_ key: UInt32, _ modifiers: UInt32, id: UInt32) {
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(key, modifiers, EventHotKeyID(signature: OSType(0x504E524D), id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref { refs.append(ref) }
    }

    func fire(_ id: UInt32) {
        switch id {
        case 1...9: place(Int(id) - 1)
        case 101...109: toggleShare(Int(id) - 101)
        case 200: toggleWindow()
        case 301...309: restore(Int(id) - 301)
        default: break
        }
    }
}
