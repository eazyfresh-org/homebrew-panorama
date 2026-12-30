import AppKit

// MARK: - Zones de l'écran

/// Textes de l'interface : français si c'est la première langue du Mac, anglais sinon.
var french = Locale.preferredLanguages.first?.hasPrefix("fr") ?? false
func tr(_ fr: String, _ en: String) -> String { french ? fr : en }

/// Une disposition, écrite comme une liste de colonnes en pourcentage de la largeur.
/// « 25,50,25 » : trois colonnes. « 25:2,50,25:2 » : les colonnes de côté coupées en deux lignes.
/// Les zones sont numérotées de gauche à droite, puis de haut en bas dans chaque colonne.
struct Layout: Equatable {
    struct Column: Equatable {
        var share: Double
        var rows: Int
    }
    var columns: [Column]

    static let maxZones = 9

    init?(_ spec: String) {
        var columns: [Column] = []
        for part in spec.split(separator: ",") {
            let bits = part.trimmingCharacters(in: .whitespaces).split(separator: ":")
            guard (1...2).contains(bits.count), let share = Double(bits[0].trimmingCharacters(in: .whitespaces)), share > 0 else { return nil }
            var rows = 1
            if bits.count == 2 {
                guard let r = Int(bits[1].trimmingCharacters(in: .whitespaces)), (1...4).contains(r) else { return nil }
                rows = r
            }
            columns.append(Column(share: share, rows: rows))
        }
        let count = columns.reduce(0) { $0 + $1.rows }
        guard !columns.isEmpty, count <= Layout.maxZones else { return nil }
        self.columns = columns
    }

    var zoneCount: Int { columns.reduce(0) { $0 + $1.rows } }

    /// Les zones dans un rectangle aux coordonnées d'AppKit (origine en bas à gauche, y vers le haut).
    /// Les bords sont arrondis au point près, sans trou ni chevauchement entre deux zones voisines.
    func zones(in area: CGRect, gap: CGFloat = 0) -> [CGRect] {
        let total = columns.reduce(0) { $0 + $1.share }
        var result: [CGRect] = []
        var acc = 0.0
        for column in columns {
            let left = (area.minX + area.width * CGFloat(acc / total)).rounded()
            acc += column.share
            let right = (area.minX + area.width * CGFloat(acc / total)).rounded()
            for row in 0..<column.rows {
                // Ligne 0 en haut : en coordonnées AppKit, c'est la plus grande valeur de y.
                let top = (area.maxY - area.height * CGFloat(row) / CGFloat(column.rows)).rounded()
                let bottom = (area.maxY - area.height * CGFloat(row + 1) / CGFloat(column.rows)).rounded()
                result.append(CGRect(x: left, y: bottom, width: right - left, height: top - bottom).insetBy(dx: gap / 2, dy: gap / 2))
            }
        }
        return result
    }
}

/// Dispositions proposées dans le menu. La dernière choisie est gardée, comme une disposition personnalisée.
struct Preset {
    let spec: String
    let fr: String
    let en: String
}

let presetLayouts: [Preset] = [
    Preset(spec: "25,50,25", fr: "Centre large", en: "Wide center"),
    Preset(spec: "33.3,33.4,33.3", fr: "Trois colonnes", en: "Three columns"),
    Preset(spec: "25,25,25,25", fr: "Quatre colonnes", en: "Four columns"),
    Preset(spec: "50,50", fr: "Deux moitiés", en: "Two halves"),
    Preset(spec: "25:2,50,25:2", fr: "Centre large, côtés en deux", en: "Wide center, split sides"),
    Preset(spec: "30,40,30", fr: "Centre moyen", en: "Medium center")
]

/// Le rectangle qui contient tous ceux donnés (pour une fenêtre étalée sur plusieurs zones).
func union(_ rects: [CGRect]) -> CGRect {
    rects.dropFirst().reduce(rects.first ?? .zero) { $0.union($1) }
}

/// L'indice de la zone qui contient le point, s'il y en a une.
func zoneIndex(at point: CGPoint, in zones: [CGRect]) -> Int? {
    zones.firstIndex { $0.contains(point) }
}

// MARK: - Conversions de coordonnées

/// AppKit compte y depuis le bas de l'écran principal ; l'API d'accessibilité et Quartz depuis le haut.
func flipped(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
    CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
}

/// Une zone vue par ScreenCaptureKit : en points, relative au coin en haut à gauche de son écran.
func captureRect(_ zone: CGRect, screenFrame: CGRect) -> CGRect {
    CGRect(x: zone.minX - screenFrame.minX, y: screenFrame.maxY - zone.maxY, width: zone.width, height: zone.height)
}

// MARK: - Image partagée

/// Place les zones partagées côte à côte, à la même hauteur, sans les déformer.
/// Renvoie la taille de l'ensemble et le cadre de chaque zone, origine en haut à gauche.
func composition(of sizes: [CGSize]) -> (size: CGSize, frames: [CGRect]) {
    let height = sizes.map(\.height).max() ?? 0
    guard height > 0 else { return (.zero, []) }
    var x: CGFloat = 0
    var frames: [CGRect] = []
    for size in sizes {
        let width = size.height > 0 ? size.width * height / size.height : 0
        frames.append(CGRect(x: x, y: 0, width: width, height: height))
        x += width
    }
    return (CGSize(width: x, height: height), frames)
}

/// La plus grande taille aux proportions de size qui tient dans box.
func fitted(_ size: CGSize, in box: CGSize) -> CGSize {
    guard size.width > 0, size.height > 0 else { return box }
    let scale = min(box.width / size.width, box.height / size.height)
    return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
}

/// Liste lisible de zones : « 1 », « 1 + 3 ».
func zoneList(_ zones: [Int]) -> String {
    zones.sorted().map { String($0 + 1) }.joined(separator: " + ")
}

/// Nouvelle taille de la fenêtre de partage : mêmes proportions que l'image, même surface qu'avant (au moins 640 × 360).
func keepingArea(_ current: CGSize, aspect: CGSize) -> CGSize {
    guard aspect.width > 0, aspect.height > 0 else { return current }
    let area = max(current.width * current.height, 640 * 360)
    let ratio = aspect.width / aspect.height
    let height = (area / ratio).squareRoot()
    return CGSize(width: (height * ratio).rounded(), height: height.rounded())
}
