#!/bin/bash
# Décision « profil iOS neuf ou non » et rotation des profils, sans macOS (Git Bash suffit).
# Les dates et versions sont simulées ; security, PlistBuddy et plutil sont remplacés.
set -euo pipefail

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
[[ -d "$project_dir/build" ]] || mkdir "$project_dir/build"
fixture=$(mktemp -d "$project_dir/build/test profil ios.XXXXXX")
trap 'rm -rf -- "$fixture"' EXIT
export HOME="$fixture/Maison de test"

echec() {
    printf 'Échec : %s\n' "$*" >&2
    exit 1
}

# Un profil simulé est un texte : « application-identifier=… » et « ExpirationDate=epoch:<secondes> ».
security() {
    [[ "$1 $2 $3 $5" == 'cms -D -i -o' && -f "$4" ]] || return 1
    cp -- "$4" "$6"
}
PlistBuddy() {
    [[ "$1 $2" == '-c Print :Entitlements:application-identifier' ]] || return 1
    grep -q '^application-identifier=' "$3" || return 1
    sed -n 's/^application-identifier=//p' "$3"
}
plutil() {
    [[ "$1 $2" == '-extract ExpirationDate' ]] || return 1
    grep -q '^ExpirationDate=' "${!#}" || return 1
    sed -n 's/^ExpirationDate=//p' "${!#}"
}
date() {
    if [[ "$1" == -j ]]; then
        [[ "$5" == epoch:* ]] || return 1
        printf '%s\n' "${5#epoch:}"
    elif [[ "$1" == '+%Y%m%d-%H%M%S' ]]; then
        printf '%s\n' "${HORODATAGE:?}"
    else
        command date "$@"
    fi
}

source "$project_dir/tools/macos/profil-ios.sh"
source "$project_dir/tools/version.sh"

attendre() {
    local attendu=$1 version=$2 signee=$3 expiration=$4 maintenant=$5 dernier=${6:-} motif statut=0
    motif=$(ios_profile_needed "$version" "$signee" "$expiration" "$maintenant" "$dernier") || statut=$?
    [[ "$motif" == "$attendu" ]] ||
        echec "motif « $motif » au lieu de « $attendu » (version $version, signée $signee, expiration $expiration, maintenant $maintenant, dernier passage ${dernier:-inconnu})"
    if [[ "$attendu" == aucun ]]; then
        (( statut == 1 )) || echec "aucun profil neuf ne doit être demandé ($attendu)"
    else
        (( statut == 0 )) || echec "un profil neuf doit être demandé ($attendu)"
    fi
}

jour=86400
# Le 2026-12-03 à 16 h 31 UTC : profil créé le 2 à 08 h 47, qui expire le 9 à 08 h 47 UTC.
deploiement=1796315460
cree_le_2=1796201220
expire_le_9=1796806020

# Incident du 2026-12-03 : même version, profil réutilisé qui expire avant le passage du 9 à 16 h 31.
attendre expiration 0.10.0 0.10.0 "$expire_le_9" "$deploiement"
# Nouvelle release : profil neuf même si l’ancien est encore valable longtemps.
attendre version 0.10.0 0.9.0 $((deploiement + 7 * jour - 600)) "$deploiement"
# Premier passage après cette évolution : aucune version signée mémorisée.
attendre version 0.10.0 '' $((deploiement + 7 * jour - 600)) "$deploiement"
# Aucun profil pour le bundle.
attendre absent 0.10.0 0.10.0 '' "$deploiement"
attendre absent 0.10.0 0.10.0 0 "$deploiement"
# Un nouveau build de la même version réutilise un profil neuf (la décision ne voit que config/version).
attendre aucun 0.10.0 0.10.0 $((deploiement + 7 * jour - 600)) $((deploiement + 3600))
# Réessai 10 h après la signature : le profil de 7 jours couvre encore le passage suivant.
attendre aucun 0.10.0 0.10.0 $((deploiement + 7 * jour)) $((deploiement + 10 * 3600))
# Bornes : le profil doit dépasser strictement le prochain passage (6 jours) + 12 h.
limite=$(ios_profile_deadline "$deploiement")
(( limite == deploiement + 6 * jour + 12 * 3600 )) || echec "date limite $limite"
attendre expiration 0.10.0 0.10.0 "$limite" "$deploiement"
attendre aucun 0.10.0 0.10.0 $((limite + 1)) "$deploiement"

# Calendrier réel du LaunchAgent : le prochain passage suit le dernier passage automatique réussi.
passage_auto=$((deploiement + 2 * 3600))
(( $(ios_profile_next_pass "$deploiement") == deploiement + 6 * jour )) || echec "sans calendrier : maintenant + 6 jours"
(( $(ios_profile_next_pass $((passage_auto + jour)) "$passage_auto") == passage_auto + 6 * jour )) ||
    echec "un déploiement manuel ne doit pas décaler le passage automatique"
(( $(ios_profile_next_pass $((passage_auto + 13 * jour)) "$passage_auto") == passage_auto + 18 * jour )) ||
    echec "les passages manqués (Mac éteint) doivent être sautés"
(( $(ios_profile_next_pass $((passage_auto + 6 * jour)) "$passage_auto") == passage_auto + 12 * jour )) ||
    echec "à l’heure exacte du passage, le suivant est 6 jours plus tard"
(( $(ios_profile_next_pass $((passage_auto + jour)) "$passage_auto" 172800) == passage_auto + 2 * jour )) ||
    echec "l’intervalle du plist doit être utilisé"
(( $(ios_profile_next_pass $((passage_auto + jour)) "$passage_auto" 'illisible') == passage_auto + 6 * jour )) ||
    echec "un intervalle illisible vaut 6 jours"
(( $(ios_profile_next_pass "$deploiement" $((deploiement + jour))) == deploiement + 6 * jour )) ||
    echec "une date de passage dans le futur doit être ignorée"
(( $(ios_profile_next_pass "$deploiement" 'abc') == deploiement + 6 * jour )) ||
    echec "une date de passage illisible doit être ignorée"
# Seul le lancement prévu du LaunchAgent (1 h de tolérance) est un passage automatique.
ios_profile_is_scheduled_pass "$deploiement" '' || echec "sans calendrier, le LaunchAgent fait le passage automatique"
ios_profile_is_scheduled_pass $((passage_auto + 6 * jour - 600)) "$passage_auto" ||
    echec "le lancement prévu est un passage automatique"
ios_profile_is_scheduled_pass $((passage_auto + 9 * jour)) "$passage_auto" ||
    echec "un passage en retard (Mac éteint) reste automatique"
if ios_profile_is_scheduled_pass $((passage_auto + jour)) "$passage_auto"; then
    echec "un kickstart à la main ne doit pas décaler le calendrier"
fi

# Incident du 2026-12-04 : déploiement manuel 1 jour après le passage automatique, même version.
# Le profil du passage automatique (7 jours) couvre le passage suivant + 12 h : il est conservé.
profil_auto=$((passage_auto + 7 * jour - 600))
attendre aucun 0.10.0 0.10.0 "$profil_auto" $((passage_auto + jour)) "$passage_auto"
# L’ancienne règle (maintenant + 6 jours) aurait exigé un profil neuf.
attendre expiration 0.10.0 0.10.0 "$profil_auto" $((passage_auto + jour))
# Même chose 5 jours après le passage automatique : le profil couvre encore le passage suivant.
attendre aucun 0.10.0 0.10.0 "$profil_auto" $((passage_auto + 5 * jour)) "$passage_auto"
# Au passage automatique suivant, le profil expire avant le passage d’après : profil neuf.
attendre expiration 0.10.0 0.10.0 "$profil_auto" $((passage_auto + 6 * jour)) $((passage_auto + 6 * jour))
# La règle « profil neuf à chaque nouvelle version » reste valable avec le calendrier.
attendre version 0.11.0 0.10.0 "$profil_auto" $((passage_auto + jour)) "$passage_auto"

# Repli : le profil actuel doit rester valable au moins 24 h.
ios_profile_fallback_ok $((deploiement + jour)) "$deploiement" || echec "24 h pile suffisent au repli"
ios_profile_fallback_ok "$profil_auto" $((passage_auto + jour)) || echec "un profil valable 6 jours sert de repli"
for invalide in $((deploiement + jour - 1)) 0 '' illisible; do
    if ios_profile_fallback_ok "$invalide" "$deploiement"; then echec "repli refusé attendu ($invalide)"; fi
done

# Cycle de passages automatiques tous les 6 jours, sans nouvelle version : chaque passage
# trouve le profil de la veille sur le point d’expirer, en demande un neuf, qui couvre le suivant.
# Le lendemain de chaque passage, un déploiement manuel garde ce profil et ne décale pas le calendrier.
signee=0.10.0
expiration=$((cree_le_2 + 7 * jour))
for passage in 0 1 2 3; do
    maintenant=$((deploiement + passage * 6 * jour))
    # Le passage automatique prévu repart de son propre lancement.
    if motif=$(ios_profile_needed 0.10.0 "$signee" "$expiration" "$maintenant" "$maintenant"); then
        expiration=$((maintenant + 7 * jour - 600))
    fi
    (( expiration > $(ios_profile_deadline "$maintenant" "$maintenant") )) ||
        echec "le profil du passage $passage n’atteint pas le passage suivant"
    (( expiration > maintenant + 6 * jour )) || echec "trou de signature au passage $passage"
    if motif=$(ios_profile_needed 0.10.0 "$signee" "$expiration" $((maintenant + jour)) "$maintenant"); then
        echec "le déploiement manuel du lendemain du passage $passage demande un profil neuf ($motif)"
    fi
done

[[ $(read_marketing_version "$project_dir") =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
    echec "config/version illisible dans project.godot"
printf 'Décision du profil iOS : tests réussis.\n'

# Rotation : seuls les profils du bundle et de l’équipe sont déplacés, puis remis en place.
profils="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
anciens="$HOME/Library/MobileDevice/Provisioning Profiles"
mkdir -p "$profils" "$anciens"
ecrire_profil() {
    printf 'application-identifier=%s\nExpirationDate=epoch:%s\n' "$2" "$3" > "$1"
}
ecrire_profil "$profils/AAAA-ancien.mobileprovision" AB12CDE345.com.exemple.pandagart "$expire_le_9"
ecrire_profil "$anciens/BBBB-legacy.mobileprovision" AB12CDE345.com.exemple.pandagart 1796000000
ecrire_profil "$profils/CCCC-autre-app.mobileprovision" AB12CDE345.com.exemple.autre 1799999999
ecrire_profil "$profils/DDDD-autre-equipe.mobileprovision" ZZ99ZZZZZZ.com.exemple.pandagart 1799999999
printf 'illisible\n' > "$profils/EEEE-illisible.mobileprovision"

liste="$fixture/liste"
ios_profiles_for_bundle AB12CDE345 com.exemple.pandagart "$fixture/decode.plist" > "$liste"
[[ $(wc -l < "$liste") -eq 2 ]] || echec "deux profils du bundle attendus : $(cat "$liste")"
grep -Fq "$(printf '%s\t%s\t%s' "$expire_le_9" "epoch:$expire_le_9" "$profils/AAAA-ancien.mobileprovision")" "$liste" ||
    echec "profil récent mal lu : $(cat "$liste")"
grep -Fq "$anciens/BBBB-legacy.mobileprovision" "$liste" || echec "ancien dossier de profils ignoré"

deplaces="$fixture/deplaces"
HORODATAGE=20261203-173100 ios_profiles_archive "$liste" "$deplaces"
[[ ! -e "$profils/AAAA-ancien.mobileprovision" && ! -e "$anciens/BBBB-legacy.mobileprovision" ]] ||
    echec "les profils du bundle doivent quitter les dossiers de Xcode"
[[ -f "$ios_profile_archive/20261203-173100-AAAA-ancien.mobileprovision" &&
   -f "$ios_profile_archive/20261203-173100-BBBB-legacy.mobileprovision" ]] || echec "profils non archivés"
[[ -f "$profils/CCCC-autre-app.mobileprovision" && -f "$profils/DDDD-autre-equipe.mobileprovision" &&
   -f "$profils/EEEE-illisible.mobileprovision" ]] || echec "un profil d’une autre app a été déplacé"

ios_profiles_restore "$deplaces"
[[ -f "$profils/AAAA-ancien.mobileprovision" && -f "$anciens/BBBB-legacy.mobileprovision" ]] ||
    echec "les profils doivent revenir à leur place"
[[ -z $(ls -A "$ios_profile_archive") ]] || echec "l’archive doit être vide après la remise en place"

# Une remise en place ne remplace jamais un profil revenu entre-temps.
: > "$deplaces"
HORODATAGE=20261203-173200 ios_profiles_archive "$liste" "$deplaces"
cp "$ios_profile_archive/20261203-173200-AAAA-ancien.mobileprovision" "$profils/AAAA-ancien.mobileprovision"
if ios_profiles_restore "$deplaces"; then echec "un conflit de remise en place doit être signalé"; fi
[[ -f "$ios_profile_archive/20261203-173200-AAAA-ancien.mobileprovision" &&
   -f "$anciens/BBBB-legacy.mobileprovision" ]] || echec "remise en place partielle incorrecte"

# L’archive garde les 5 profils datés les plus récents et ne touche pas aux fichiers déposés à la main.
for jour_archive in 01 02 03 04 05 06; do
    printf 'x\n' > "$ios_profile_archive/202611${jour_archive}-090000-FFFF.mobileprovision"
done
printf 'x\n' > "$ios_profile_archive/1234-5678-manuel.mobileprovision"
printf 'x\n' > "$ios_profile_archive/notes.txt"
ios_profiles_prune_archive
restants=$(ls -1 "$ios_profile_archive" | LC_ALL=C sort | tr '\n' ' ')
[[ "$restants" == '1234-5678-manuel.mobileprovision 20261103-090000-FFFF.mobileprovision 20261104-090000-FFFF.mobileprovision 20261105-090000-FFFF.mobileprovision 20261106-090000-FFFF.mobileprovision 20261203-173200-AAAA-ancien.mobileprovision notes.txt ' ]] ||
    echec "archive mal élaguée : $restants"
printf 'Rotation des profils iOS : tests réussis.\n'

# Signature avec repli : si Xcode ne peut pas créer le profil neuf (compte Apple inaccessible),
# les profils reviennent et l’app est signée avec le profil actuel s’il reste valable 24 h.
rm -f -- "$ios_profile_archive"/*
signatures="$fixture/signatures"
signer() {
    printf '%s\n' "$1" >> "$signatures"
    case "${XCODE:-ok}" in
        ok) return 0 ;;
        sans-compte) (( $1 == 0 )) ;;   # « No Accounts » : seul le profil local fonctionne.
        *) return 65 ;;
    esac
}
preparer_signature() {
    : > "$signatures"
    : > "$deplaces"
    ios_profiles_for_bundle AB12CDE345 com.exemple.pandagart "$fixture/decode.plist" > "$liste"
    HORODATAGE=$1 ios_profiles_archive "$liste" "$deplaces"
    [[ ! -e "$profils/AAAA-ancien.mobileprovision" ]] || echec "le profil actuel doit être déplacé"
}
signer_et_verifier() {
    local attendu=$1 appels=$2 expiration=$3 statut=0
    XCODE=$4 ios_profile_sign signer "$deplaces" "$expiration" "$deploiement" || statut=$?
    [[ "$ios_sign_outcome" == "$attendu" ]] || echec "signature « $ios_sign_outcome » au lieu de « $attendu »"
    [[ $(tr '\n' ' ' < "$signatures") == "$appels" ]] ||
        echec "appels de signature « $(tr '\n' ' ' < "$signatures") » au lieu de « $appels » ($attendu)"
    if [[ "$attendu" == signe ]]; then
        [[ -s "$deplaces" ]] || echec "avec un profil neuf, les anciens profils restent archivés"
    else
        [[ ! -s "$deplaces" ]] || echec "les déplacements doivent être soldés ($attendu)"
    fi
    case "$attendu" in
        signe|repli) (( statut == 0 )) || echec "la signature doit réussir ($attendu)" ;;
        *) (( statut != 0 )) || echec "la signature doit échouer ($attendu)" ;;
    esac
}

# Profil neuf en échec, profil actuel valable 6 jours : installation avec l’ancien profil.
preparer_signature 20261204-090000
signer_et_verifier repli '1 0 ' $((deploiement + 6 * jour)) sans-compte
[[ -f "$profils/AAAA-ancien.mobileprovision" && -f "$anciens/BBBB-legacy.mobileprovision" ]] ||
    echec "le profil actuel doit revenir à sa place pour le repli"

# Aucun profil valable au moins 24 h : échec, sans nouvel essai, profils remis en place.
preparer_signature 20261204-090100
signer_et_verifier sans-profil-valable '1 ' $((deploiement + jour - 1)) sans-compte
[[ -f "$profils/AAAA-ancien.mobileprovision" ]] || echec "le profil actuel doit revenir à sa place après l’échec"

# Le repli lui-même échoue (trousseau verrouillé, par exemple) : échec.
preparer_signature 20261204-090200
signer_et_verifier repli-echec '1 0 ' $((deploiement + 6 * jour)) echec

# Le profil neuf est créé : pas de repli. Sans profil déplacé, un échec n’a pas de repli.
preparer_signature 20261204-090300
signer_et_verifier signe '1 ' $((deploiement + 6 * jour)) ok
[[ ! -e "$profils/AAAA-ancien.mobileprovision" ]] || echec "avec un profil neuf, l’ancien reste dans l’archive"
ios_profiles_restore "$deplaces" || echec "remise en place après le profil neuf"
: > "$deplaces"
: > "$signatures"
signer_et_verifier echec '1 ' $((deploiement + 6 * jour)) echec

# Une remise en place impossible interdit le repli.
preparer_signature 20261204-090400
cp "$ios_profile_archive/20261204-090400-AAAA-ancien.mobileprovision" "$profils/AAAA-ancien.mobileprovision"
signer_et_verifier remise-impossible '1 ' $((deploiement + 6 * jour)) sans-compte
printf 'Signature iOS avec repli sur le profil actuel : tests réussis.\n'
