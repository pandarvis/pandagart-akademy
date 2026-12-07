#!/bin/bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/commun.sh"
project_dir=$(cd -- "$script_dir/../.." && pwd -P)
[[ -f "$project_dir/project.godot" ]] || fail "Impossible de trouver project.godot."
require_session

godot=$(find_godot)

code1=${PANDAGART_CITE_1:-}
code2=${PANDAGART_CITE_2:-}
unset PANDAGART_CITE_1 PANDAGART_CITE_2
# Noms des capitales à la création de la vallée : variables PANDAGART_CAPITALE_1/2, sinon CAPITALE_1/2
# de la configuration locale (~/.config/pandagart/deploiement.conf), sinon Pandagart et Lunargent.
read_local_config
capital1=${PANDAGART_CAPITALE_1:-$conf_capital_1}
capital2=${PANDAGART_CAPITALE_2:-$conf_capital_2}
unset PANDAGART_CAPITALE_1 PANDAGART_CAPITALE_2
if [[ -z "$code1" ]]; then
    IFS= read -r -s -p 'Code de la Cité 1 : ' code1 || fail "Code de la Cité 1 manquant."
    printf '\n'
fi
if [[ -z "$code2" ]]; then
    IFS= read -r -s -p 'Code de la Cité 2 : ' code2 || fail "Code de la Cité 2 manquant."
    printf '\n'
fi
for code in "$code1" "$code2"; do
    if (( ${#code} < 6 || ${#code} > 128 )) || [[ "$code" == *[[:cntrl:]]* ]]; then
        fail "Chaque code doit contenir de 6 à 128 caractères, sans caractère de contrôle."
    fi
done
[[ "$code1" != "$code2" ]] || fail "Les deux codes doivent être distincts."

# Le fichier installé contient les codes. Le rendre privé dès sa création.
umask 077
mkdir -p "$agents_dir" "$(dirname -- "$log_file")"
touch "$log_file"
staged_plist=$(mktemp "$agents_dir/.$agent_label.XXXXXX")
trap 'rm -f -- "$staged_plist"' EXIT

# Insérer les valeurs comme texte XML, sans les interpréter comme du code.
GODOT="$godot" PROJECT="$project_dir" LOG="$log_file" CITE_1="$code1" CITE_2="$code2" \
    CAPITALE_1="$capital1" CAPITALE_2="$capital2" \
    render_plist "$script_dir/$agent_label.plist" > "$staged_plist"
plutil -lint "$staged_plist" >/dev/null 2>&1 || fail "Le fichier LaunchAgent généré est invalide."

printf 'Import des ressources du projet dans Godot…\n'
"$godot" --headless --path "$project_dir" --import ||
    fail "Impossible d’importer les ressources du projet avec Godot."

launchctl enable "$launch_service" || fail "Impossible d’activer le serveur de la vallée."
unload_agent
# Conserver le journal et ignorer les messages des démarrages précédents.
log_size=$(wc -c < "$log_file")
mv -f -- "$staged_plist" "$agent_plist"
bootstrap_agent "$agent_plist" ||
    fail "Impossible de charger le serveur de la vallée. Vérifie le journal et relance l’installation."

printf 'En attente du démarrage de la vallée…\n'
timeout=60
for ((elapsed = 0; elapsed <= timeout; elapsed++)); do
    startup_log=$(tail -c "+$((log_size + 1))" "$log_file" | awk '
        /^Godot Engine v/ { started = 1; count = 0 }
        started { lines[++count] = $0 }
        END { for (i = 1; i <= count; i++) print lines[i] }
    ')
    if startup_errors=$(grep -E 'SCRIPT ERROR|ERROR: Failed (to load script|loading resource)' <<< "$startup_log"); then
        printf 'Erreurs au démarrage du serveur de la vallée :\n%s\n' "$startup_errors" >&2
        exit 1
    fi
    if grep -Fq 'vallée prête' <<< "$startup_log" &&
        server_pid >/dev/null; then
        printf 'Serveur de la vallée prêt.\n'
        show_address
        exit 0
    fi
    if (( elapsed < timeout )); then sleep 1; fi
done

printf 'Le serveur n’a pas confirmé son démarrage après %s secondes.\n' "$timeout" >&2
show_log >&2
exit 1
