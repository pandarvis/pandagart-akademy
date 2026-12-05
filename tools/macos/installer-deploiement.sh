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
staged_retry=
trap 'rm -f -- "$staged_plist" "${staged_retry:-}"' EXIT
staged_retry=$(mktemp "$agents_dir/.$retry_label.XXXXXX")

render_deployment_agent() {
    local label=$1 mode=$2 interval=$3 staged=$4
    LABEL="$label" MODE="$mode" INTERVAL="$interval" SCRIPT="$script_dir/deployer.sh" LOG="$deploy_log" \
        render_plist "$script_dir/$deploy_label.plist" > "$staged"
    plutil -lint "$staged" >/dev/null 2>&1 || fail "Le fichier LaunchAgent généré est invalide : $label."
}

install_deployment_agent() {
    local service=$1 staged=$2 plist=$3
    launchctl enable "$service" || fail "Impossible d’activer $service."
    unload_agent "$service"
    mv -f -- "$staged" "$plist"
    bootstrap_agent "$plist" || fail "Impossible de charger $service."
}

render_deployment_agent "$deploy_label" --agent 518400 "$staged_plist"
render_deployment_agent "$retry_label" --reessai-ios 60 "$staged_retry"
install_deployment_agent "$deploy_service" "$staged_plist" "$deploy_plist"
install_deployment_agent "$retry_service" "$staged_retry" "$retry_plist"
# launchd compte les 6 jours à partir du chargement : c’est le départ du calendrier des profils iOS.
write_auto_pass "$(date +%s)" ||
    printf 'Impossible de mémoriser le départ du calendrier iOS : le prochain déploiement le comptera depuis son lancement.\n' >&2
printf 'Déploiement installé. Réinstallation iOS tous les 6 jours et réessais après 2 h.\nJournal : %s\n' "$deploy_log"
