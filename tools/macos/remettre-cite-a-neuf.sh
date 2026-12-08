#!/bin/bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/deploiement-commun.sh"
project_dir=$(cd -- "$script_dir/../.." && pwd -P)

if (( $# < 1 || $# > 2 )) || [[ "$1" != 1 && "$1" != 2 ]] || [[ $# == 2 && "$2" != --oui ]]; then
    fail "Usage : bash tools/macos/remettre-cite-a-neuf.sh <1|2> [--oui]"
fi
seat=$1
require_session
[[ -r "$agent_plist" ]] || fail "Installe d’abord le serveur avec installer-serveur.sh."
prepare_deploy_dirs
lock_deployment "$script_dir/remettre-cite-a-neuf.sh" "$@"
launchctl print "$launch_service" >/dev/null 2>&1 || fail "Le LaunchAgent de la vallée doit être chargé."

agent_project=$(plutil -extract WorkingDirectory raw -o - "$agent_plist")
[[ "$(cd -- "$agent_project" && pwd -P)" == "$project_dir" ]] ||
    fail "Lance cette commande depuis le dépôt utilisé par le LaunchAgent de la vallée."
godot=$(plutil -extract ProgramArguments.0 raw -o - "$agent_plist")
[[ -x "$godot" ]] || fail "Le Godot installé dans le LaunchAgent est introuvable."
valley_dir=$(plutil -extract EnvironmentVariables.PANDAGART_VALLEY_DIR raw -o - "$agent_plist" 2>/dev/null) || valley_dir=
valley_dir=${valley_dir:-"$HOME/Library/Application Support/Godot/app_userdata/Pandagart Akademy/vallee"}
if [[ "$valley_dir" != /* ]]; then valley_dir="$project_dir/$valley_dir"; fi
valley_dir=$(cd -- "$valley_dir" && pwd -P) || fail "Le dossier de sauvegarde de la vallée est introuvable."
save="$valley_dir/carte-vallee.json"
[[ -f "$save" && ! -L "$save" ]] || fail "Sauvegarde principale introuvable : $save"
if [[ "${2:-}" != --oui ]]; then
    printf 'Effacer la progression de la Cité %s et annuler ses activités communes ? Saisis oui pour confirmer.\n' "$seat"
    if ! IFS= read -r answer || [[ "$answer" != oui ]]; then
        printf 'Remise à neuf annulée.\n'
        exit 0
    fi
fi

backup_root="$HOME/Jeux/sauvegardes-vallee"
mkdir -p -- "$backup_root" "$(dirname -- "$log_file")"
backup_root=$(cd -- "$backup_root" && pwd -P)
[[ "$backup_root/" != "${valley_dir%/}/"* ]] || fail "Le dossier de copie doit être hors de la sauvegarde de la vallée."
backup=$(mktemp -d "$backup_root/avant-remise-cite-$seat-$(date '+%Y%m%d-%H%M%S').XXXXXX")
touch "$log_file"
restart_needed=1
finish_reset() {
    local status=$?
    if (( restart_needed )) && ! launchctl print "$launch_service" >/dev/null 2>&1; then
        if bootstrap_agent "$agent_plist" && wait_for_valley "$log_size"; then
            printf 'Le serveur de la vallée a redémarré.\n'
        else
            printf 'Impossible de confirmer le redémarrage. Journal : %s\n' "$log_file" >&2
            status=1
        fi
    fi
    if (( status != 0 )); then
        printf 'Remise à neuf interrompue. Dossier de sauvegarde : %s\n' "$backup" >&2
    fi
    return "$status"
}
log_size=$(wc -c < "$log_file")
trap finish_reset EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
unload_agent
# Le serveur est arrêté : la copie contient un seul état cohérent de la vallée.
ditto "$valley_dir" "$backup" || fail "Impossible de sauvegarder la vallée avant la remise à neuf."
printf 'Vallée sauvegardée dans %s\n' "$backup"

"$godot" --headless --path "$project_dir" --script res://tools/reset_seat.gd -- "$seat" "$save" ||
    fail "Impossible de remettre la Cité $seat à neuf."
log_size=$(wc -c < "$log_file")
bootstrap_agent "$agent_plist" || fail "Impossible de charger le serveur de la vallée."
restart_needed=0
wait_for_valley "$log_size" || fail "La sauvegarde a été modifiée. Vérifie le journal avant de relancer la vallée."
printf 'Cité %s remise à neuf. La vallée est prête. Le tutoriel reprendra à la prochaine connexion de son iPhone à jour.\n' "$seat"
printf 'Sauvegarde complète : %s\n' "$backup"
