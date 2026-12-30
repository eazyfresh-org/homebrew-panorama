# Versions

Les numéros suivent [SemVer](https://semver.org/lang/fr/). Chaque version est décrite en français, puis en anglais.
Version numbers follow [SemVer](https://semver.org/). Each version is described in French, then in English.

## 0.3.0

- **Mises à jour** : comme Jauge Conso, Panorama regarde une fois par jour s'il existe une nouvelle version et te prévient par une notification. Un clic sur la notification, ou « Mettre à jour vers la x.y.z… » en haut du menu, l'installe avec Homebrew, puis Panorama se rouvre. Désactivable dans Options.

*English*

- **Updates**: like Jauge Conso, Panorama checks once a day for a new version and tells you with a notification. Clicking it, or "Update to x.y.z…" at the top of the menu, installs it with Homebrew, then Panorama reopens. Can be turned off in Options.

## 0.2.0

- **Espaces de travail** : « Enregistrer la place des fenêtres… » retient la zone de chaque fenêtre ouverte (par exemple « Réunion » : Teams à gauche, le navigateur au centre). ⌃⌥⌘1…9, ou le menu Espaces de travail, remet tout en place, disposition comprise.
- **Apps jamais partagées** : dans Options, coche les apps à ne jamais montrer (Messages, un gestionnaire de mots de passe…). Elles n'apparaissent pas dans le partage, même dans une zone partagée.
- **Marge entre les fenêtres** : aucune, 8 ou 16 points, dans Options.
- **Icône** de l'app.
- **Signature Apple possible** : avec un certificat Developer ID (`scripts/setup-signing.sh`), la CI signe l'app et macOS garde ses autorisations d'une version à l'autre.

*English*

- **Workspaces**: "Save window positions…" remembers the zone of each open window (for example "Meeting": Teams on the left, the browser in the middle). ⌃⌥⌘1…9, or the Workspaces menu, puts everything back, layout included.
- **Never shared apps**: in Options, check the apps that must never show (Messages, a password manager…). They don't appear in the share, even in a shared zone.
- **Gap between windows**: none, 8 or 16 points, in Options.
- App **icon**.
- **Apple signature available**: with a Developer ID certificate (`scripts/setup-signing.sh`), CI signs the app and macOS keeps its permissions from one version to the next.

## 0.1.0

- **Zones de fenêtres** pour écran ultra-large : six dispositions (centre large 25/50/25, trois ou quatre colonnes, côtés coupés en deux…) ou une disposition personnalisée (« 20,60,20 », « 25:2,50,25:2 »).
- **Placer une fenêtre** : ⌃⌥1…9 met la fenêtre active dans une zone ; deux zones de suite l'étalent sur les deux. En glissant une fenêtre avec ⇧, les zones s'affichent et la fenêtre prend celle sous le pointeur.
- **Partager une ou plusieurs zones dans Teams** : ⌃⌥⇧1…9 choisit les zones, la fenêtre « Panorama — partage » les montre côte à côte, et c'est elle que tu partages. Un cadre orange entoure ce que les autres voient. Changer de zones ne coupe pas le partage.

*English*

- **Window zones** for ultrawide displays: six layouts (wide center 25/50/25, three or four columns, split sides…) or a custom layout ("20,60,20", "25:2,50,25:2").
- **Move a window**: ⌃⌥1…9 moves the active window to a zone; two zones in a row make it span both. Drag a window with ⇧ held: zones show up and the window snaps to the one under the pointer.
- **Share one or more zones in Teams**: ⌃⌥⇧1…9 picks the zones, the "Panorama — share" window shows them side by side, and that's the window you share. An orange border marks what others see. Changing zones doesn't stop the share.
