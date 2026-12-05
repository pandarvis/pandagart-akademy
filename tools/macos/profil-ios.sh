#!/bin/bash
# Profil de provisionnement iOS d’une Personal Team (compte Apple gratuit).
# Xcode fournit un profil valable 7 jours et le réutilise tant qu’il n’a pas expiré.
# Avant la signature, deployer.sh décide s’il faut un profil neuf. Si oui, il déplace
# les profils du bundle dans une archive, puis Xcode en crée un neuf. Si Xcode n’y arrive pas,
# les profils reviennent et l’app est signée avec le profil actuel s’il reste valable 24 h.
# La décision, le calendrier et le repli se testent sans macOS : tests/macos/profil_ios_test.sh.

# Écart par défaut entre deux passages automatiques (LaunchAgent), marge de sécurité, et
# validité minimale du profil actuel pour signer avec lui quand un profil neuf est impossible.
ios_profile_cycle=518400
ios_profile_margin=43200
ios_profile_fallback_min=86400
ios_profile_archive_keep=5
ios_profile_archive="$HOME/Jeux/profils-ios-anciens"
ios_profile_dirs=(
    "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
    "$HOME/Library/MobileDevice/Provisioning Profiles"
)

# Une fonction PlistBuddy déjà définie (par les tests) remplace l’outil de macOS.
if ! declare -F PlistBuddy >/dev/null; then
    PlistBuddy() { /usr/libexec/PlistBuddy "$@"; }
fi

# Date UTC (même forme que l’expiration lue dans un profil) d’un nombre de secondes.
ios_utc_date() {
    perl -MPOSIX=strftime -e 'print strftime("%Y-%m-%dT%H:%M:%SZ", gmtime($ARGV[0])), "\n"' "$1"
}

# Intervalle du LaunchAgent en secondes, ou 6 jours s’il est absent ou illisible.
ios_profile_interval() {
    if [[ "${1:-}" =~ ^[1-9][0-9]{0,8}$ ]]; then
        printf '%s\n' "$1"
    else
        printf '%s\n' "$ios_profile_cycle"
    fi
}

# Date du prochain passage automatique du LaunchAgent.
#   $1 maintenant   $2 dernier passage automatique réussi (vide si inconnu)   $3 intervalle (vide : 6 jours)
# Le calendrier part du dernier passage automatique, pas de maintenant : un déploiement manuel
# ne le décale pas. Les passages manqués (Mac éteint) sont sautés. Sans date connue, ou avec
# une date dans le futur, le prochain passage est compté à partir de maintenant.
ios_profile_next_pass() {
    local now=$1 last=${2:-} cycle
    cycle=$(ios_profile_interval "${3:-}")
    if [[ ! "$last" =~ ^[1-9][0-9]{0,11}$ ]] || (( last > now )); then
        last=$now
    fi
    printf '%s\n' "$(( last + ((now - last) / cycle + 1) * cycle ))"
}

# Ce lancement du LaunchAgent est-il le passage automatique prévu ? Un kickstart à la main
# avant l’échéance (1 h de tolérance) ne compte pas et ne décale donc pas le calendrier.
#   $1 maintenant   $2 dernier passage automatique réussi (vide si inconnu)   $3 intervalle
ios_profile_is_scheduled_pass() {
    local now=$1 last=${2:-} cycle
    cycle=$(ios_profile_interval "${3:-}")
    if [[ ! "$last" =~ ^[1-9][0-9]{0,11}$ ]] || (( last > now )); then
        return 0
    fi
    (( now >= last + cycle - 3600 ))
}

# Date limite qu’un profil doit dépasser : prochain passage automatique + 12 h.
#   $1 maintenant   $2 dernier passage automatique réussi   $3 intervalle (voir ios_profile_next_pass)
ios_profile_deadline() {
    printf '%s\n' "$(( $(ios_profile_next_pass "$1" "${2:-}" "${3:-}") + ios_profile_margin ))"
}

# Afficher le motif d’un profil neuf (absent, version ou expiration), sinon « aucun ».
# Code de retour : 0 s’il faut un profil neuf, 1 si le profil existant convient.
#   $1 version du jeu   $2 dernière version signée (vide si inconnue)
#   $3 expiration du profil existant (secondes, vide ou 0 s’il n’y en a pas)   $4 maintenant
#   $5 dernier passage automatique réussi (vide si inconnu)   $6 intervalle du LaunchAgent
ios_profile_needed() {
    local current=$1 signed=$2 expiry=${3:-0} now=$4
    [[ "$expiry" =~ ^[0-9]+$ ]] || expiry=0
    if (( expiry == 0 )); then
        printf 'absent\n'
    elif [[ "$current" != "$signed" ]]; then
        printf 'version\n'
    elif (( expiry <= $(ios_profile_deadline "$now" "${5:-}" "${6:-}") )); then
        printf 'expiration\n'
    else
        printf 'aucun\n'
        return 1
    fi
}

# Le profil actuel peut-il servir de repli ? Il doit rester valable au moins 24 h.
#   $1 expiration du profil actuel (secondes, 0 s’il n’y en a pas)   $2 maintenant
ios_profile_fallback_ok() {
    [[ "${1:-}" =~ ^[0-9]+$ ]] && (( $1 > 0 && $1 >= $2 + ios_profile_fallback_min ))
}

# Signer l’app, avec repli sur le profil actuel si le profil neuf ne peut pas être créé
# (par exemple « No Accounts » quand le trousseau de la session est inaccessible).
#   $1 commande de signature, appelée avec 1 (Xcode peut créer un profil neuf),
#      puis avec 0 pour le repli (profils locaux seulement, sans le compte Apple)
#   $2 profils déplacés par ios_profiles_archive (vide si aucun profil n’a été déplacé)
#   $3 expiration du profil actuel (secondes)   $4 maintenant
# Résultat dans ios_sign_outcome : signe, repli, echec (aucun profil n’avait été déplacé),
# remise-impossible, sans-profil-valable (profil actuel valable moins de 24 h) ou repli-echec.
ios_profile_sign() {
    local sign=$1 moves=$2 expiry=$3 now=$4
    ios_sign_outcome=signe
    if "$sign" 1; then return 0; fi
    if [[ ! -s "$moves" ]]; then
        ios_sign_outcome=echec
        return 1
    fi
    if ! ios_profiles_restore "$moves"; then
        : > "$moves"
        ios_sign_outcome=remise-impossible
        return 1
    fi
    : > "$moves"
    if ! ios_profile_fallback_ok "$expiry" "$now"; then
        ios_sign_outcome=sans-profil-valable
        return 1
    fi
    ios_sign_outcome=repli
    if "$sign" 0; then return 0; fi
    ios_sign_outcome=repli-echec
    return 1
}

# Lire la date d’expiration d’un profil décodé : « <secondes> <date ISO UTC> ».
ios_profile_expiry() {
    local plist=$1 expires epoch
    expires=$(plutil -extract ExpirationDate raw -o - "$plist" 2>/dev/null) || return 1
    epoch=$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$expires" '+%s' 2>/dev/null) || return 1
    [[ "$epoch" =~ ^[0-9]+$ ]] || return 1
    printf '%s %s\n' "$epoch" "$expires"
}

# Lister les profils du bundle pour l’équipe : « <secondes>\t<date ISO>\t<chemin> ».
# Les profils illisibles ou d’une autre app sont ignorés.
ios_profiles_for_bundle() {
    local team=$1 bundle=$2 scratch=$3 dir file identifier expiry
    for dir in "${ios_profile_dirs[@]}"; do
        [[ -d "$dir" ]] || continue
        for file in "$dir"/*.mobileprovision; do
            [[ -f "$file" ]] || continue
            rm -f -- "$scratch"
            security cms -D -i "$file" -o "$scratch" >/dev/null 2>&1 || continue
            identifier=$(PlistBuddy -c 'Print :Entitlements:application-identifier' "$scratch" 2>/dev/null) || continue
            [[ "$identifier" == "$team.$bundle" ]] || continue
            expiry=$(ios_profile_expiry "$scratch") || expiry='0 inconnue'
            printf '%s\t%s\t%s\n' "${expiry%% *}" "${expiry#* }" "$file"
        done
    done
    rm -f -- "$scratch"
}

# Déplacer les profils listés dans l’archive, sans jamais les supprimer.
# Chaque déplacement est noté « <archive>\t<origine> » pour pouvoir le défaire.
ios_profiles_archive() {
    local profiles=$1 moves=$2 stamp _epoch _date file target
    mkdir -p "$ios_profile_archive" || return 1
    stamp=$(date '+%Y%m%d-%H%M%S') || return 1
    while IFS=$'\t' read -r _epoch _date file; do
        target="$ios_profile_archive/$stamp-${file##*/}"
        [[ ! -e "$target" ]] || return 1
        mv -- "$file" "$target" || return 1
        printf '%s\t%s\n' "$target" "$file" >> "$moves"
    done < "$profiles"
}

# Remettre les profils archivés à leur place d’origine.
ios_profiles_restore() {
    local moves=$1 archived original status=0
    [[ -s "$moves" ]] || return 0
    while IFS=$'\t' read -r archived original; do
        if [[ -e "$original" ]] || ! mv -- "$archived" "$original"; then
            status=1
        fi
    done < "$moves"
    return "$status"
}

# Garder seulement les profils archivés les plus récents (noms datés par ios_profiles_archive).
# Les autres fichiers de l’archive, déposés à la main par exemple, ne sont jamais touchés.
ios_profiles_prune_archive() {
    local file kept=0
    [[ -d "$ios_profile_archive" ]] || return 0
    while IFS= read -r file; do
        kept=$((kept + 1))
        if (( kept > ios_profile_archive_keep )); then
            rm -f -- "$ios_profile_archive/$file" || return 1
        fi
    done < <(ls -1 "$ios_profile_archive" | grep -E '^[0-9]{8}-[0-9]{6}-.+\.mobileprovision$' | LC_ALL=C sort -r)
}
