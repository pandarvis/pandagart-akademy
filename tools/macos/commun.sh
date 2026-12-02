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

show_address() {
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
