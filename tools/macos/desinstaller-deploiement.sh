#!/bin/bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/deploiement-commun.sh"
require_session
prepare_deploy_dirs
lock_deployment "$script_dir/desinstaller-deploiement.sh" "$@"
require_deployment_idle

for service in "$retry_service" "$deploy_service"; do
    if launchctl print "$service" >/dev/null 2>&1; then
        launchctl bootout "$service" || fail "Impossible de décharger $service."
    fi
done
rm -f -- "$deploy_plist" "$retry_plist" "$retry_file" "$deploy_auto_pass"
printf 'Déploiement automatique désinstallé. Le journal et le dernier résumé sont toujours disponibles.\n'
