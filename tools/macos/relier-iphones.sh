#!/bin/bash
set -euo pipefail

# Relier les iPhone à leur cité sans réinstaller l’app : dépose le fichier de liaison (adresse du
# Mac, port, siège, code) dans les documents de l’app de chaque iPhone listé dans la configuration
# locale (SIEGE_<UDID>=1|2 dans ~/.config/pandagart/deploiement.conf). Le déploiement fait la même
# chose après chaque installation (deployer.sh). À lancer dans Terminal, sur le Mac mini, quand
# l’app est déjà installée sur les iPhone.

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/commun.sh"
source "$script_dir/appareils-ios.sh"
source "$script_dir/liaison-ios.sh"

case "${1:-}" in
    '') ;;
    --aide|-h|--help)
        printf 'Utilisation : bash tools/macos/relier-iphones.sh\n'
        exit 0 ;;
    *) fail "Option inconnue : $1" ;;
esac
command -v xcrun >/dev/null || fail "Cette commande s’utilise sur le Mac mini, avec Xcode."
read_local_config
[[ -n "$conf_seats" ]] ||
    fail "Aucun iPhone relié : ajoute une ligne SIEGE_<UDID>=1 ou 2 par iPhone dans $deploy_config (voir docs/ios.md)."
[[ -r "$agent_plist" ]] || fail "Installe d’abord le serveur avec installer-serveur.sh : la liaison donne le code de chaque cité."
bundle=${conf_bundle_id:-com.pandagart.akademy}

umask 077
work=$(mktemp -d "${TMPDIR:-/tmp}/pandagart-liaison.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
xcrun devicectl list devices --timeout 30 --json-output "$work/appareils.json" >/dev/null ||
    fail "Impossible d’obtenir la liste des appareils de Xcode."
coredevice_json liste "$work/appareils.json" > "$work/iphones" ||
    fail "Impossible de lire la liste des appareils de Xcode."

status=0
seen=" "
while IFS=$'\t' read -r id reachability name udid; do
    [[ -n "$(seat_for_udid "$udid")" ]] || continue
    seen="$seen$udid "
    if [[ "$reachability" == non-associe ]]; then
        printf 'Non joignable — %s (%s) — associez l’iPhone dans Xcode\n' "$name" "$udid"
        status=1
        continue
    fi
    if result=$(ios_link_device "$id" "$udid" "$bundle" "$work"); then
        printf 'Relié — %s (%s) — %s\n' "$name" "$udid" "$result"
    else
        printf 'Échec — %s (%s) — %s\n' "$name" "$udid" "$result"
        status=1
    fi
done < "$work/iphones"
while read -r udid seat; do
    [[ -n "$udid" && "$seen" != *" $udid "* ]] || continue
    printf 'Introuvable — iPhone %s (Cité %s) — branchez-le ou vérifiez qu’il est sur le Wi-Fi du Mac\n' "$udid" "$seat"
    status=1
done <<< "$conf_seats"
if (( status == 0 )); then
    printf 'Chaque iPhone configuré est relié à sa cité. Ouvrez le jeu : il rejoint directement la vallée.\n'
fi
exit "$status"
