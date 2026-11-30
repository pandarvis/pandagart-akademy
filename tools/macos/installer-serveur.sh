#!/bin/bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/commun.sh"
project_dir=$(cd -- "$script_dir/../.." && pwd -P)
[[ -f "$project_dir/project.godot" ]] || fail "Impossible de trouver project.godot."
require_session

godot=
for candidate in "/Applications/Godot.app/Contents/MacOS/Godot" "$HOME/Applications/Godot.app/Contents/MacOS/Godot" \
    /Applications/Godot*.app/Contents/MacOS/Godot "$HOME"/Applications/Godot*.app/Contents/MacOS/Godot; do
    if [[ -f "$candidate" && -x "$candidate" ]]; then
        godot=$candidate
        break
    fi
done
[[ -n "$godot" ]] || fail "Installe l’application Godot 4 dans Applications, puis relance ce script."

code1=${PANDAGART_CITE_1:-}
code2=${PANDAGART_CITE_2:-}
unset PANDAGART_CITE_1 PANDAGART_CITE_2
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
GODOT="$godot" PROJECT="$project_dir" LOG="$log_file" CITE_1="$code1" CITE_2="$code2" awk '
    match($0, /@[A-Z0-9_]+@/) {
        value = ENVIRON[substr($0, RSTART + 1, RLENGTH - 2)]
        gsub(/&/, "\\&amp;", value)
        gsub(/</, "\\&lt;", value)
        gsub(/>/, "\\&gt;", value)
        printf "%s%s%s\n", substr($0, 1, RSTART - 1), value, substr($0, RSTART + RLENGTH)
        next
    }
    { print }
' "$script_dir/$agent_label.plist" > "$staged_plist"
plutil -lint "$staged_plist" >/dev/null 2>&1 || fail "Le fichier LaunchAgent généré est invalide."

launchctl enable "$launch_service" || fail "Impossible d’activer le serveur de la vallée."
unload_agent
# Conserver le journal et ignorer les messages des démarrages précédents.
log_size=$(wc -c < "$log_file")
mv -f -- "$staged_plist" "$agent_plist"
launchctl bootstrap "$launch_domain" "$agent_plist" ||
    fail "Impossible de charger le serveur de la vallée. Vérifie le journal et relance l’installation."

printf 'En attente du démarrage de la vallée…\n'
timeout=60
for ((elapsed = 0; elapsed <= timeout; elapsed++)); do
    if tail -c "+$((log_size + 1))" "$log_file" | grep -F 'vallée prête' >/dev/null &&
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
