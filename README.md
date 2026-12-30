# Panorama

[English](README.en.md)

Pour les écrans ultra-larges (49 pouces, 32:9) sur Mac : range les fenêtres dans des zones, et partage dans Teams **seulement** les zones que tu choisis, au lieu d'une bande illisible de 5120 pixels.

## Pourquoi

Teams sur Mac partage un écran entier ou une seule fenêtre : ni une partie de l'écran, ni plusieurs fenêtres à la fois. Panorama filme les zones choisies (ScreenCaptureKit) et les montre côte à côte dans sa fenêtre « Panorama — partage ». Dans Teams, tu partages cette fenêtre. Tu changes de zones quand tu veux, sans relancer le partage.

## Utiliser

| Raccourci | Action |
| --- | --- |
| ⌃⌥1 … ⌃⌥9 | Met la fenêtre active dans la zone 1 à 9 |
| ⌃⌥1 puis ⌃⌥2 (en moins de 1,5 s) | Étale la fenêtre sur les zones 1 à 2 |
| ⇧ en glissant une fenêtre | Affiche les zones ; relâche pour placer la fenêtre |
| ⌃⌥⇧1 … ⌃⌥⇧9 | Ajoute ou retire une zone du partage |
| ⌃⌥0 | Ouvre ou ferme la fenêtre de partage |

Tout est aussi dans le menu de l'icône, dans la barre des menus : disposition, zones, partage, options.

**Dispositions** : centre large (25/50/25), trois ou quatre colonnes, deux moitiés, centre moyen, côtés coupés en deux, ou personnalisée. Une disposition s'écrit en largeurs de colonnes en % : `20,60,20`. `:2` coupe une colonne en deux lignes : `25:2,50,25:2` donne 5 zones, numérotées de gauche à droite puis de haut en bas.

**Partage** : la fenêtre de partage prend les proportions des zones choisies. Pose-la sur une zone que tu ne partages pas, ou derrière tes autres fenêtres. Un cadre orange entoure les zones partagées (désactivable dans Options). Panorama ne se filme pas lui-même : ni la fenêtre de partage, ni les cadres n'apparaissent dans l'image.

Les zones sont celles de l'écran le plus large, s'il y en a plusieurs.

## Installer

```bash
brew install eazyfresh-org/panorama/panorama
panorama
```

Prérequis : macOS 13 ou plus.

macOS demande deux autorisations, dans Réglages Système > Confidentialité et sécurité :

- **Accessibilité**, pour déplacer les fenêtres ;
- **Enregistrement de l'écran**, pour partager des zones.

L'app n'est pas signée par un compte développeur Apple : après chaque mise à jour, macOS la voit comme une nouvelle app et redemande ces autorisations (retire Panorama de la liste, puis ajoute-le à nouveau).

Mettre à jour : `brew upgrade panorama && panorama`. Désinstaller : `panorama --uninstall`, puis `brew uninstall panorama`.

## Développer

```bash
scripts/build.sh                 # compile build/Panorama.app et lance les tests
open build/Panorama.app
```

Le code est en Swift, sans Xcode ni SwiftUI (Homebrew compile avec les Command Line Tools) :

- `Zones.swift` : dispositions, géométrie des zones, conversions de coordonnées, image partagée ;
- `Fenetres.swift` : déplacer les fenêtres (API d'accessibilité) et glisser avec ⇧ ;
- `Raccourcis.swift` : raccourcis globaux ;
- `Partage.swift` : capture des zones et fenêtre de partage ;
- `Calques.swift` : aperçu des zones et cadres ;
- `Panorama.swift` : menu et démarrage ; `Tests.swift` : `--selftest`.

**Publier** : ajoute une section `## x.y.z` en tête de `CHANGELOG.md` et fusionne dans main. La CI crée le tag, la release (app universelle jointe) et la formule `Formula/panorama.rb`. Avant la première publication, lance une fois `scripts/setup-release.sh` (clé de publication et protections de main).

## Licence

MIT
