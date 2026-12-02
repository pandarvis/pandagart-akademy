#!/bin/bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/deploiement-commun.sh"
require_session
[[ -r "$deploy_config" ]] || fail "Crée le fichier $deploy_config comme indiqué dans docs/ios.md."
[[ -r "$script_dir/deployer.sh" ]] || fail "Le script deployer.sh est introuvable."
prepare_deploy_dirs
lock_deployment "$script_dir/installer-deploiement.sh" "$@"
require_deployment_idle
mkdir -p "$agents_dir"

staged_plist=$(mktemp "$agents_dir/.$deploy_label.XXXXXX")
trap 'rm -f -- "$staged_plist"' EXIT
SCRIPT="$script_dir/deployer.sh" LOG="$deploy_log" \
    render_plist "$script_dir/$deploy_label.plist" > "$staged_plist"
plutil -lint "$staged_plist" >/dev/null 2>&1 || fail "Le fichier LaunchAgent généré est invalide."

launchctl enable "$deploy_service" || fail "Impossible d’activer le déploiement."
if launchctl print "$deploy_service" >/dev/null 2>&1; then
    launchctl bootout "$deploy_service" || fail "Impossible de décharger l’ancien LaunchAgent."
fi
mv -f -- "$staged_plist" "$deploy_plist"
launchctl bootstrap "$launch_domain" "$deploy_plist" || fail "Impossible de charger le LaunchAgent de déploiement."
printf 'Déploiement installé. Réinstallation iOS prévue tous les 6 jours.\nJournal : %s\n' "$deploy_log"
