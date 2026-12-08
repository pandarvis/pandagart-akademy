#!/bin/bash

agent_label=com.pandagart.vallee
agents_dir="$HOME/Library/LaunchAgents"
agent_plist="$agents_dir/$agent_label.plist"
log_file="$HOME/Library/Logs/Pandagart/vallee.log"
launch_domain="gui/$(id -u)"
launch_service="$launch_domain/$agent_label"
port=24422

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

require_session() {
    command -v launchctl >/dev/null || fail "Cette commande s’utilise sur le Mac mini."
    launchctl print "$launch_domain" >/dev/null 2>&1 ||
        fail "Ouvre ta session sur le Mac mini et lance cette commande dans Terminal, sans sudo."
}

find_godot() {
    local candidate
    for candidate in "/Applications/Godot.app/Contents/MacOS/Godot" "$HOME/Applications/Godot.app/Contents/MacOS/Godot" \
        /Applications/Godot*.app/Contents/MacOS/Godot "$HOME"/Applications/Godot*.app/Contents/MacOS/Godot; do
        if [[ -f "$candidate" && -x "$candidate" ]]; then
            printf '%s\n' "$candidate"
            return
        fi
    done
    fail "Installe l’application Godot 4 dans Applications, puis relance ce script."
}

# Remplacer un jeton par ligne en protégeant les caractères XML.
render_plist() {
    awk '
        match($0, /@[A-Z0-9_]+@/) {
            value = ENVIRON[substr($0, RSTART + 1, RLENGTH - 2)]
            gsub(/&/, "\\&amp;", value)
            gsub(/</, "\\&lt;", value)
            gsub(/>/, "\\&gt;", value)
            printf "%s%s%s\n", substr($0, 1, RSTART - 1), value, substr($0, RSTART + RLENGTH)
            next
        }
        { print }
    ' "$1"
}

unload_agent() {
    local service=${1:-$launch_service} waits=0
    if ! launchctl print "$service" >/dev/null 2>&1; then
        return 0
    fi
    launchctl bootout "$service" || fail "Impossible de décharger le LaunchAgent $service."
    # bootout peut rendre la main avant que launchd ait déchargé le service.
    while launchctl print "$service" >/dev/null 2>&1; do
        (( waits < 30 )) || fail "Le LaunchAgent $service est toujours chargé après 15 secondes."
        sleep 0.5
        waits=$((waits + 1))
    done
}

bootstrap_agent() {
    local plist=$1 remaining=${2:-5} status
    while :; do
        if launchctl bootstrap "$launch_domain" "$plist"; then
            return 0
        else
            status=$?
        fi
        remaining=$((remaining - 1))
        if (( remaining <= 0 || (status != 5 && status != 37) )); then
            return "$status"
        fi
        sleep 1
    done
}

server_pid() {
    launchctl print "$launch_service" 2>/dev/null | awk '
        $1 == "state" && $2 == "=" && $3 == "running" { running = 1 }
        $1 == "pid" && $2 == "=" && $3 ~ /^[1-9][0-9]*$/ { pid = $3 }
        END { if (running && pid) print pid; else exit 1 }
    '
}

wait_for_valley() {
    local log_size=$1 timeout=60 elapsed startup_log startup_errors
    printf 'En attente du démarrage de la vallée…\n'
    for ((elapsed = 0; elapsed <= timeout; elapsed++)); do
        startup_log=$(tail -c "+$((log_size + 1))" "$log_file" | awk '
            /^Godot Engine v/ { started = 1; count = 0 }
            started { lines[++count] = $0 }
            END { for (i = 1; i <= count; i++) print lines[i] }
        ')
        if startup_errors=$(grep -E 'SCRIPT ERROR|ERROR: Failed (to load script|loading resource)|Pandagart · démarrage impossible' <<< "$startup_log"); then
            printf 'Erreurs au démarrage du serveur de la vallée :\n%s\n' "$startup_errors" >&2
            return 1
        fi
        if grep -Fq 'vallée prête' <<< "$startup_log" && server_pid >/dev/null; then
            return 0
        fi
        if (( elapsed < timeout )); then sleep 1; fi
    done
    printf 'Le serveur n’a pas confirmé son démarrage après %s secondes.\n' "$timeout" >&2
    show_log >&2
    return 1
}

# Configuration locale du Mac (jamais dans le dépôt) : signature iOS, liaison des iPhone et noms des
# capitales. Une clé par ligne, KEY=valeur, valeur éventuellement entre guillemets.
#   TEAM_ID=XXXXXXXXXX            équipe Apple (déploiement iOS)
#   BUNDLE_ID=com.exemple.app     identifiant de bundle, s’il diffère du préréglage
#   SIEGE_<UDID>=1|2              un iPhone, lié à sa cité jusqu’à la fin
#   VALLEE_ADRESSE=192.168.1.20   adresse du Mac donnée aux iPhone (sinon l’adresse IP locale)
#   CAPITALE_1=Eresh              nom de la capitale de la Cité 1 à la création de la vallée
#   CAPITALE_2=Guira              nom de la capitale de la Cité 2 à la création de la vallée
deploy_config="$HOME/.config/pandagart/deploiement.conf"

# Lire la configuration locale ; $1 = fichier (défaut : $deploy_config). Remplit conf_team_id,
# conf_bundle_id, conf_address, conf_capital_1, conf_capital_2 et conf_seats (« UDID siège » par ligne,
# UDID en majuscules). Un fichier absent laisse tout vide.
read_local_config() {
    local file=${1:-$deploy_config} line key value udid
    conf_team_id=
    conf_bundle_id=
    conf_address=
    conf_capital_1=
    conf_capital_2=
    conf_seats=
    [[ -r "$file" ]] || return 0
    while IFS= read -r line || [[ -n "$line" ]]; do
        line=${line%$'\r'}
        [[ "$line" =~ ^[[:space:]]*(#.*)?$ ]] && continue
        [[ "$line" =~ ^[[:space:]]*([A-Za-z0-9_-]+)[[:space:]]*=[[:space:]]*(.*[^[:space:]])?[[:space:]]*$ ]] ||
            fail "Ligne illisible dans $file : chaque ligne doit avoir la forme CLE=valeur."
        key=${BASH_REMATCH[1]}
        value=${BASH_REMATCH[2]:-}
        case "$value" in
            \"*\"|\'*\') value=${value:1:${#value}-2} ;;
        esac
        [[ "$value" != *[[:cntrl:]]* ]] || fail "La valeur de $key contient un caractère de contrôle."
        case "$key" in
            TEAM_ID) conf_team_id=$value ;;
            BUNDLE_ID) conf_bundle_id=$value ;;
            VALLEE_ADRESSE)
                [[ "$value" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]] ||
                    fail "VALLEE_ADRESSE doit être une adresse IP ou un nom d’hôte, par exemple 192.168.1.20 ou mac-mini.local."
                conf_address=$value ;;
            CAPITALE_1) conf_capital_1=$value ;;
            CAPITALE_2) conf_capital_2=$value ;;
            SIEGE_*)
                udid=$(printf '%s' "${key#SIEGE_}" | tr '[:lower:]' '[:upper:]')
                [[ "$udid" =~ ^([0-9A-F]{8}-[0-9A-F]{16}|[0-9A-F]{40})$ ]] ||
                    fail "$key : l’UDID doit avoir la forme 00008130-001A1CE40891401C."
                [[ "$value" == 1 || "$value" == 2 ]] || fail "$key doit valoir 1 ou 2 (le siège de l’iPhone)."
                if printf '%s\n' "$conf_seats" | awk -v id="$udid" '$1 == id { found = 1 } END { exit !found }'; then
                    fail "L’iPhone $udid est relié deux fois dans $file."
                fi
                if printf '%s\n' "$conf_seats" | awk -v seat="$value" '$2 == seat { found = 1 } END { exit !found }'; then
                    fail "Deux iPhone ne peuvent pas partager la Cité $value : chaque iPhone a sa cité."
                fi
                conf_seats="$conf_seats$udid $value"$'\n' ;;
            *) fail "Clé inconnue dans $file : $key." ;;
        esac
    done < "$file"
}

# Siège configuré pour un UDID (1 ou 2), rien s’il n’est pas relié.
seat_for_udid() {
    local udid
    udid=$(printf '%s' "$1" | tr '[:lower:]' '[:upper:]')
    printf '%s' "$conf_seats" | awk -v id="$udid" '$1 == id { print $2; exit }'
}

# Code d’une cité ($1 = 1 ou 2), relu dans le LaunchAgent installé de la vallée.
read_server_code() {
    [[ -r "$agent_plist" ]] || return 1
    plutil -extract "EnvironmentVariables.PANDAGART_CITE_$1" raw -o - "$agent_plist" 2>/dev/null
}

# Adresse IP locale du Mac (interface de la route par défaut, sinon première interface en*), vide sinon.
local_address() {
    local interface address
    interface=$(route -n get default 2>/dev/null | awk '$1 == "interface:" { print $2 }') || interface=
    address=
    if [[ -n "$interface" ]]; then
        address=$(ipconfig getifaddr "$interface" 2>/dev/null) || address=
    fi
    if [[ -z "$address" ]]; then
        address=$(ifconfig -a 2>/dev/null | awk '
            /^[^[:space:]]/ { lan = $1 ~ /^en[0-9]+:/ }
            lan && $1 == "inet" && $2 !~ /^169[.]254[.]/ && !address { address = $2 }
            END { print address }
        ') || address=
    fi
    printf '%s' "$address"
}

show_address() {
    local address
    address=$(local_address)
    printf 'Adresse IP locale du Mac : %s\n' "${address:-indisponible (voir Réglages Système → Réseau)}"
    printf 'Port : UDP %s\n' "$port"
}

show_log() {
    printf 'Journal : %s\n' "$log_file"
    if [[ -f "$log_file" ]]; then
        tail -n 20 "$log_file"
    else
        printf 'Le journal n’a pas encore été créé.\n'
    fi
}
