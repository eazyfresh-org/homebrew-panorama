<img src="assets/icone.png" width="96" alt="Icône de Panorama" align="right">

# Panorama

[English](README.en.md) · Site : **[panorama.ilyanalouani.com](https://panorama.ilyanalouani.com)**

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
| ⌃⌥⌘1 … ⌃⌥⌘9 | Remet un espace de travail |

Tout est aussi dans le menu de l'icône, dans la barre des menus : disposition, zones, partage, options.

**Dispositions** : centre large (25/50/25), trois ou quatre colonnes, deux moitiés, centre moyen, côtés coupés en deux, ou personnalisée. Une disposition s'écrit en largeurs de colonnes en % : `20,60,20`. `:2` coupe une colonne en deux lignes : `25:2,50,25:2` donne 5 zones, numérotées de gauche à droite puis de haut en bas.

**Partage** : la fenêtre de partage prend les proportions des zones choisies. Pose-la sur une zone que tu ne partages pas, ou derrière tes autres fenêtres. Un cadre orange entoure les zones partagées (désactivable dans Options). Panorama ne se filme pas lui-même : ni la fenêtre de partage, ni les cadres n'apparaissent dans l'image.

Les zones sont celles de l'écran le plus large, s'il y en a plusieurs.

**Espaces de travail** : menu Espaces de travail > « Enregistrer la place des fenêtres… ». Panorama retient la zone de chaque fenêtre ouverte et la disposition. ⌃⌥⌘ + le numéro de l'espace remet tout en place (les apps fermées sont ignorées).

**Options** : apps jamais partagées (cochées, elles n'apparaissent jamais dans le partage, même dans une zone partagée), marge entre les fenêtres (0, 8 ou 16 points), cadre autour des zones partagées, glisser avec ⇧, ouverture au démarrage.

## Installer

```bash
brew install eazyfresh-org/panorama/panorama
panorama
```

Prérequis : macOS 13 ou plus.

macOS demande deux autorisations, dans Réglages Système > Confidentialité et sécurité :

- **Accessibilité**, pour déplacer les fenêtres ;
- **Enregistrement de l'écran**, pour partager des zones.

Sans signature Apple, macOS voit chaque mise à jour comme une nouvelle app et redemande ces autorisations (retire Panorama de la liste, puis ajoute-le à nouveau). Une fois le certificat Developer ID installé (voir *Publier*), les versions publiées sont signées et les autorisations restent.

Mettre à jour : Panorama vérifie chaque jour s'il y a une nouvelle version, te prévient par une notification et l'installe en un clic (menu, « Mettre à jour vers… »). À la main : `brew upgrade panorama && panorama`. Désinstaller : `panorama --uninstall`, puis `brew uninstall panorama`.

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
- `Espaces.swift` et `Options.swift` : espaces de travail, marge, apps jamais partagées ;
- `MisesAJour.swift` : vérification et installation des mises à jour ;
- `Panorama.swift` : menu et démarrage ; `Tests.swift` : `--selftest`.

**Publier** : ajoute une section `## x.y.z` en tête de `CHANGELOG.md` et fusionne dans main. La CI crée le tag, la release (app universelle jointe) et la formule `Formula/panorama.rb`. Avant la première publication, lance une fois `scripts/setup-release.sh` (clé de publication et protections de main).

**Signer avec ton compte Apple** (une fois) : crée un certificat « Developer ID Application » sur developer.apple.com (rôle Account Holder), exporte-le depuis Trousseaux d'accès en `.p12` avec un mot de passe, puis lance `scripts/setup-signing.sh chemin/du/certificat.p12`. La CI signe alors chaque version publiée ; sans certificat, elle signe ad hoc comme avant.

## Licence

MIT
