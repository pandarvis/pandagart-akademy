#!/bin/bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/deploiement-commun.sh"
(( $# == 0 )) || fail "Utilisation : bash tools/macos/lancer-deploiement.sh"
require_session
launchctl print "$deploy_service" >/dev/null 2>&1 ||
    fail "Installe d’abord le LaunchAgent avec installer-deploiement.sh."
prepare_deploy_dirs

request=$(mktemp "$deploy_dir/demande.XXXXXX")
token=${request##*.}
receipt="$deploy_dir/resultat.$token"
offset=$(wc -c < "$deploy_log")
deadline=$(( $(date +%s) + 3600 ))
if ! deployment_request deposer "$token" "$deadline"; then
    rm -f -- "$request"
    fail "Impossible d’envoyer la demande. Un déploiement est peut-être déjà en attente."
fi
rm -f -- "$request"

# Sans -k, une exécution déjà en cours continue. La demande attend son tour.
launchctl kickstart "$deploy_service" ||
    printf 'Le lancement immédiat a échoué. Nouvel essai lorsque l’agent sera libre.\n' >&2
printf 'Demande de déploiement envoyée. Suivi du journal…\n'

follow_log() {
    local size
    size=$(wc -c < "$deploy_log")
    if (( size < offset )); then offset=0; fi
    if (( size > offset )); then
        # Limiter la lecture à la taille mesurée pour ne pas afficher deux fois une ligne.
        tail -c "+$((offset + 1))" "$deploy_log" | head -c "$((size - offset))" || true
        offset=$size
    fi
}

while (( $(date +%s) < deadline )) && [[ ! -f "$receipt" ]]; do
    sleep 2
    follow_log
    if [[ -f "$deploy_pending" && ! -f "$receipt" ]] && ! deployment_running; then
        launchctl kickstart "$deploy_service" >/dev/null 2>&1 || true
    fi
done
follow_log

[[ -f "$receipt" ]] || fail "Aucun résultat après une heure. Consulte le journal $deploy_log."
printf '\n'
cat "$receipt"
status=$(sed -n 's/^Code de sortie : //p' "$receipt")
rm -f -- "$receipt"
[[ "$status" == 0 ]]
