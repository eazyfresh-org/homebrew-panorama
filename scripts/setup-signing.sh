#!/bin/bash
# À lancer une seule fois, après scripts/setup-release.sh : met le certificat Developer ID dans l'environnement release,
# pour que la CI signe Panorama avec ton compte Apple. Avec cette signature, macOS garde les autorisations
# (Accessibilité, Enregistrement de l'écran) d'une version à l'autre.
#
# Avant : dans Trousseaux d'accès, exporte le certificat « Developer ID Application: … » avec sa clé privée
# (clic droit > Exporter, format .p12, avec un mot de passe). Puis : scripts/setup-signing.sh ~/Desktop/developer-id.p12
set -euo pipefail
REPO=eazyfresh-org/homebrew-panorama
P12="${1:-}"
[ -f "$P12" ] || { echo "Usage : scripts/setup-signing.sh chemin/vers/certificat.p12"; exit 1; }
read -r -s -p "Mot de passe du fichier .p12 : " PASSWORD; echo
base64 -i "$P12" | gh secret set DEVELOPER_ID_P12 --repo "$REPO" --env release
printf '%s' "$PASSWORD" | gh secret set DEVELOPER_ID_P12_PASSWORD --repo "$REPO" --env release
echo "C'est prêt : la prochaine version publiée sera signée. Tu peux supprimer $P12."
