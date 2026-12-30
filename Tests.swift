import CoreGraphics
import Foundation

// MARK: - Tests (panorama --selftest, lancés à chaque compilation)

func selfTest() -> Bool {
    var failures: [String] = []
    func check(_ ok: Bool, _ name: String) { if !ok { failures.append(name) } }

    // Un 49 pouces en 5120 × 1440, barre des menus de 25 points en haut.
    let area = CGRect(x: 0, y: 0, width: 5120, height: 1415)
    let wide = Layout("25,50,25")
    check(wide?.zoneCount == 3, "trois colonnes")
    check(wide?.zones(in: area) == [CGRect(x: 0, y: 0, width: 1280, height: 1415), CGRect(x: 1280, y: 0, width: 2560, height: 1415),
                                    CGRect(x: 3840, y: 0, width: 1280, height: 1415)], "géométrie des colonnes")
    let split = Layout("25:2, 50, 25:2")
    let zones = split?.zones(in: area) ?? []
    check(zones.count == 5, "colonnes coupées en lignes")
    check(zones.first == CGRect(x: 0, y: 708, width: 1280, height: 707), "zone 1 en haut à gauche")
    check(zones.dropFirst().first == CGRect(x: 0, y: 0, width: 1280, height: 708), "zone 2 en bas à gauche")
    check(Layout("33.3,33.4,33.3")?.zones(in: area).map(\.width).reduce(0, +) == 5120, "pas de trou entre les zones")
    check(Layout("") == nil && Layout("50,abc") == nil && Layout("0,100") == nil && Layout("50:5,50") == nil, "dispositions invalides")
    check(Layout("10,10,10,10,10,10,10,10,10,10") == nil && Layout("20:4,20:4,20") != nil, "9 zones au plus")
    check(presetLayouts.allSatisfy { Layout($0.spec) != nil }, "dispositions proposées valides")
    check(Layout("10,20")?.zones(in: area, gap: 10).first == CGRect(x: 5, y: 5, width: 1697, height: 1405), "marge entre les zones")

    // Écran secondaire au-dessus du principal : AppKit y vers le haut, accessibilité y vers le bas.
    check(flipped(CGRect(x: 100, y: 1000, width: 400, height: 300), primaryHeight: 1440) == CGRect(x: 100, y: 140, width: 400, height: 300),
          "conversion vers l'accessibilité")
    let screen = CGRect(x: -5120, y: 0, width: 5120, height: 1440)
    check(captureRect(CGRect(x: -3840, y: 0, width: 2560, height: 1415), screenFrame: screen) == CGRect(x: 1280, y: 25, width: 2560, height: 1415),
          "zone vue par ScreenCaptureKit")

    let middle = CGPoint(x: 2000, y: 700)
    check(zoneIndex(at: middle, in: wide?.zones(in: area) ?? []) == 1 && zoneIndex(at: CGPoint(x: 9000, y: 0), in: zones) == nil,
          "zone sous le pointeur")
    check(spanned(from: 2, to: 0, in: wide?.zones(in: area) ?? []) == area, "fenêtre étalée sur plusieurs zones")

    let (total, frames) = composition(of: [CGSize(width: 1280, height: 1415), CGSize(width: 1280, height: 707)])
    check(total.height == 1415 && frames.count == 2 && frames[1].minX == 1280 && abs(frames[1].width - 2561.8) < 0.1,
          "zones partagées côte à côte")
    check(composition(of: []).frames.isEmpty, "aucune zone partagée")
    check(fitted(CGSize(width: 3840, height: 1415), in: CGSize(width: 1280, height: 720)) == CGSize(width: 1280, height: 472), "taille de l'image")
    let kept = keepingArea(CGSize(width: 1280, height: 720), aspect: CGSize(width: 16, height: 9))
    check(kept == CGSize(width: 1280, height: 720), "fenêtre de partage, même surface")
    check(keepingArea(CGSize(width: 10, height: 10), aspect: CGSize(width: 16, height: 9)) == CGSize(width: 640, height: 360), "surface minimale")
    check(zoneList([2, 0]) == "1 + 3", "liste des zones")
    check(isNewer("1.10.0", than: "1.9") && isNewer("0.3.0", than: "0.2.0") && !isNewer("1.1", than: "1.1.0")
          && !isNewer("1.0.9", than: "1.1.0") && isNewer("0.1.0", than: "dev"), "comparaison de versions")
    check(cleanVersion("v1.2.0") == "1.2.0" && cleanVersion("0.3") == "0.3" && cleanVersion("v1.2; rm") == nil
          && cleanVersion("1..2") == nil && cleanVersion("v1.2.3.4") == nil, "lecture du numéro de version")
    let three = wide?.zones(in: area) ?? []
    let windowFrames = [CGRect(x: 3900, y: 100, width: 900, height: 900), CGRect(x: 100, y: 0, width: 1000, height: 1400),
                  CGRect(x: 9000, y: 0, width: 10, height: 10)]
    check(zonesOf(windowFrames, in: three) == [0, 2], "zones des fenêtres d'un espace de travail")
    let workspace = Workspace(name: "Réunion", layout: "25,50,25", apps: ["com.microsoft.teams2": [0], "com.apple.Safari": [1, 2]])
    let decoded = (try? JSONEncoder().encode([workspace])).flatMap { try? JSONDecoder().decode([Workspace].self, from: $0) }
    check(decoded == [workspace], "espace de travail enregistré")
    check(HotKeys.digitKeys.count == 10 && Set(HotKeys.digitKeys).count == 10, "touches des raccourcis")

    if failures.isEmpty {
        print("Tests OK")
        return true
    }
    for failure in failures { print("Échec du test : \(failure)") }
    return false
}
