import AppKit
import UserNotifications

// MARK: - Mises à jour (comme Jauge Conso)

let repository = "eazyfresh-org/homebrew-panorama"
let updateCommand = "brew update && brew install eazyfresh-org/panorama/panorama && panorama"

/// "v1.10.0" donne "1.10.0". Tout ce qui n'est pas une version simple est refusé.
func cleanVersion(_ tag: String) -> String? {
    let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
    let parts = version.split(separator: ".", omittingEmptySubsequences: false)
    guard (1...3).contains(parts.count), parts.allSatisfy({ (1...4).contains($0.count) && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) })
    else { return nil }
    return version
}

/// "1.10.0" est plus récent que "1.9".
func isNewer(_ candidate: String, than current: String) -> Bool {
    func parts(_ v: String) -> [Int] {
        let p = v.components(separatedBy: ".").map { Int($0) ?? 0 }
        return p + Array(repeating: 0, count: max(0, 3 - p.count))
    }
    return parts(current).lexicographicallyPrecedes(parts(candidate))
}

/// Lit la dernière version publiée sur GitHub. Rien d'autre n'est envoyé.
func fetchLatestVersion(_ completion: @escaping @Sendable (String?) -> Void) {
    guard let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else { return completion(nil) }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    URLSession.shared.dataTask(with: request) { data, response, _ in
        guard (response as? HTTPURLResponse)?.statusCode == 200, let data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else { return completion(nil) }
        completion(cleanVersion(tag))
    }.resume()
}

private let brewPath = #"""
BREW=""
for p in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$p" ] && BREW="$p" && break; done
[ -n "$BREW" ] || { echo "Homebrew: not found"; exit 1; }
export PATH="$(dirname "$BREW"):/usr/bin:/bin:/usr/sbin:/sbin" NONINTERACTIVE=1 HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_INSTALL_CLEANUP=1

"""#

/// Lance une commande shell et rend sa sortie (stdout et stderr), en l'arrêtant au bout de seconds.
func runShell(_ command: String, timeout seconds: Double) throws -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", command]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    process.standardInput = FileHandle.nullDevice
    try process.run()
    let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: timeout)
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    timeout.cancel()
    return String(bytes: data, encoding: .utf8) ?? ""
}

/// Installe la dernière version avec Homebrew. Rend nil si elle est prête, sinon la fin de la sortie.
func installUpdate() -> String? {
    let script = brewPath + #"""
    "$BREW" update && "$BREW" install eazyfresh-org/panorama/panorama && echo "INSTALLED $(panorama --version)"
    """#
    let output: String
    do { output = try runShell(script, timeout: 900) } catch { return error.localizedDescription }
    let installed = output.components(separatedBy: "\n").last { $0.hasPrefix("INSTALLED ") }?.dropFirst(10)
    if let version = installed.flatMap({ cleanVersion(String($0)) }), isNewer(version, than: appVersion) { return nil }
    return String(output.trimmingCharacters(in: .whitespacesAndNewlines).suffix(300))
}

/// Remplace l'app ouverte par celle que Homebrew a installée : la commande panorama ferme l'app, la copie et la rouvre.
/// Le fork la détache : sinon elle s'arrêterait avec l'app, et pkill ignore les processus dont il descend.
func relaunch() throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", brewPath + "exec /usr/bin/perl -MPOSIX -e 'exit if fork; setsid(); exec @ARGV' panorama"]
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
}

/// Montre les notifications même quand Panorama est au premier plan, et signale un clic.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    var onOpen: ((String) -> Void)?

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.identifier
        DispatchQueue.main.async { [weak self] in self?.onOpen?(id) }
        completionHandler()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

/// Vérifie une fois par jour s'il y a une nouvelle version, prévient par une notification, et installe en un clic.
/// Ses réponses réseau reviennent toujours sur le fil principal avant de toucher à son état.
final class Updater: @unchecked Sendable {
    private let presenter = NotificationPresenter()
    private var timer: Timer?
    private(set) var updating = false
    var changed: () -> Void = {}

    var enabled: Bool {
        get { store.bool(forKey: "checkUpdates") }
        set { store.set(newValue, forKey: "checkUpdates"); if newValue { check(force: true) } else { changed() } }
    }

    /// La version à installer, s'il y en a une plus récente que celle-ci.
    var available: String? {
        guard enabled, let v = store.string(forKey: "latestVersion"), isNewer(v, than: appVersion) else { return nil }
        return v
    }

    func start() {
        let center = UNUserNotificationCenter.current()
        center.delegate = presenter
        presenter.onOpen = { [weak self] id in if id.hasPrefix("update-") { self?.showUpdate() } }
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        check()
        // Le Mac reste souvent allumé des jours : on revérifie toutes les 6 h (au plus une lecture par jour).
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in self?.check() }
    }

    func check(force: Bool = false) {
        guard enabled else { return }
        if !force, let last = store.object(forKey: "lastUpdateCheck") as? Date, abs(Date().timeIntervalSince(last)) < 86400 { return }
        store.set(Date(), forKey: "lastUpdateCheck")
        fetchLatestVersion { [weak self] version in
            DispatchQueue.main.async { self?.found(version) }
        }
    }

    private func found(_ version: String?) {
        guard let version else { return }
        store.set(version, forKey: "latestVersion")
        if isNewer(version, than: appVersion), store.string(forKey: "notifiedVersion") != version {
            store.set(version, forKey: "notifiedVersion")
            let content = UNMutableNotificationContent()
            content.title = tr("Panorama \(version) est disponible", "Panorama \(version) is available")
            content.body = tr("Clique ici, ou passe par le menu de Panorama, pour l'installer.", "Click here, or use the Panorama menu, to install it.")
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "update-" + version, content: content, trigger: nil))
        }
        changed()
    }

    func showUpdate() {
        guard let version = available else { return }
        let box = NSAlert()
        box.messageText = tr("Panorama \(version) est disponible", "Panorama \(version) is available")
        box.informativeText = tr(
            "Tu utilises la version \(appVersion). Homebrew installe la nouvelle en quelques secondes, puis Panorama se rouvre.",
            "You have version \(appVersion). Homebrew installs the new one in a few seconds, then Panorama reopens.")
        box.addButton(withTitle: tr("Mettre à jour", "Update"))
        box.addButton(withTitle: tr("Voir les nouveautés", "See what's new"))
        box.addButton(withTitle: tr("Plus tard", "Later"))
        NSApp.activate(ignoringOtherApps: true)
        switch box.runModal() {
        case .alertFirstButtonReturn:
            install()
        case .alertSecondButtonReturn:
            if let url = URL(string: "https://github.com/\(repository)/releases/tag/v\(version)") { NSWorkspace.shared.open(url) }
        default:
            break
        }
    }

    private func install() {
        guard !updating else { return }
        updating = true
        changed()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var problem = installUpdate()
            if problem == nil {
                do { try relaunch() } catch { problem = error.localizedDescription }
            }
            let result = problem
            DispatchQueue.main.async { if let result { self?.failed(result) } }
        }
    }

    private func failed(_ detail: String) {
        updating = false
        changed()
        let box = NSAlert()
        box.alertStyle = .warning
        box.messageText = tr("La mise à jour n'a pas marché", "The update didn't work")
        box.informativeText = tr("Essaie dans le Terminal avec cette commande :", "Try in Terminal with this command:")
            + "\n\n" + updateCommand + "\n\n" + detail
        box.addButton(withTitle: tr("Copier la commande", "Copy command"))
        box.addButton(withTitle: tr("Fermer", "Close"))
        NSApp.activate(ignoringOtherApps: true)
        if box.runModal() == .alertFirstButtonReturn {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(updateCommand, forType: .string)
        }
    }
}
