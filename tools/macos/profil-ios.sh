#!/bin/bash
# Profil de provisionnement iOS d’une Personal Team (compte Apple gratuit).
# Xcode fournit un profil valable 7 jours et le réutilise tant qu’il n’a pas expiré.
# Avant la signature, deployer.sh décide s’il faut un profil neuf. Si oui, il déplace
# les profils du bundle dans une archive, puis Xcode en crée un neuf.
# La décision (ios_profile_needed) se teste sans macOS : tests/macos/profil_ios_test.sh.

# Écart entre deux passages automatiques (LaunchAgent) et marge de sécurité.
ios_profile_cycle=518400
ios_profile_margin=43200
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

# Date limite qu’un profil doit dépasser : prochain passage de 6 jours + 12 h.
ios_profile_deadline() {
    printf '%s\n' "$(( $1 + ios_profile_cycle + ios_profile_margin ))"
}

# Afficher le motif d’un profil neuf (absent, version ou expiration), sinon « aucun ».
# Code de retour : 0 s’il faut un profil neuf, 1 si le profil existant convient.
#   $1 version du jeu   $2 dernière version signée (vide si inconnue)
#   $3 expiration du profil existant (secondes, vide ou 0 s’il n’y en a pas)   $4 maintenant
ios_profile_needed() {
    local current=$1 signed=$2 expiry=${3:-0} now=$4
    [[ "$expiry" =~ ^[0-9]+$ ]] || expiry=0
    if (( expiry == 0 )); then
        printf 'absent\n'
    elif [[ "$current" != "$signed" ]]; then
        printf 'version\n'
    elif (( expiry <= $(ios_profile_deadline "$now") )); then
        printf 'expiration\n'
    else
        printf 'aucun\n'
        return 1
    fi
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
