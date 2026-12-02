#!/bin/bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/deploiement-commun.sh"
require_session
prepare_deploy_dirs
lock_deployment "$script_dir/desinstaller-deploiement.sh" "$@"
require_deployment_idle

if launchctl print "$deploy_service" >/dev/null 2>&1; then
    launchctl bootout "$deploy_service" || fail "Impossible de décharger le LaunchAgent de déploiement."
fi
rm -f -- "$deploy_plist"
printf 'Déploiement automatique désinstallé. Le journal et le dernier résumé sont toujours disponibles.\n'
