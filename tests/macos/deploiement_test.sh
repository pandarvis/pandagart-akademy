#!/bin/bash
set -euo pipefail

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
tools="$project_dir/tools/macos"
[[ -d "$project_dir/build" ]] || mkdir "$project_dir/build"
fixture=$(mktemp -d "$project_dir/build/test deploiement.XXXXXX")
trap 'rm -rf -- "$fixture"' EXIT
export HOME="$fixture/Maison de test"

verifier() {
    if [[ "$1" != *"$2"* ]]; then
        printf 'Sortie attendue absente : %s\n%s\n' "$2" "$1" >&2
        if [[ -f "${log:-}" ]]; then cat "$log" >&2; fi
        exit 1
    fi
}

sortie=$(bash "$tools/deployer.sh" --simulation)
verifier "$sortie" 'git pull --ff-only'
verifier "$sortie" 'vallée prête'
verifier "$sortie" 'Pandagart.xcodeproj'
verifier "$sortie" 'Installer l’app'
verifier "$sortie" 'Dernière version signée : aucune.'
verifier "$sortie" 'Profil de signature : neuf, car la version a changé.'
verifier "$sortie" 'profils-ios-anciens (5 gardés)'
[[ ! -e "$HOME" ]]

sortie=$(bash "$tools/deployer.sh" --simulation --sans-ios)
verifier "$sortie" 'vallée prête'
[[ "$sortie" != *xcodebuild* ]]

sortie=$(bash "$tools/deployer.sh" --simulation --sans-serveur --sans-git)
verifier "$sortie" 'Installer l’app'
[[ "$sortie" != *'git pull'* && "$sortie" != *'vallée prête'* ]]

sortie=$(bash "$tools/deployer.sh" --simulation --agent)
verifier "$sortie" 'Installer l’app'
[[ "$sortie" != *'git pull'* && "$sortie" != *'vallée prête'* ]]

if bash "$tools/deployer.sh" --simulation --inconnue; then
    printf 'Une option inconnue doit échouer.\n' >&2
    exit 1
fi
[[ ! -e "$HOME" ]]
printf 'Tests de simulation réussis.\n'

# Simuler les outils macOS tout en exécutant les vrais scripts et la fusion Git.
export fixture_project="$fixture/Projet de test"
mkdir "$fixture_project"
mkdir "$fixture_project/tools"
cp -R "$tools" "$fixture_project/tools/macos"
cp "$project_dir/tools/version.sh" "$fixture_project/tools/"
cp "$project_dir/project.godot" "$project_dir/export_presets.cfg" "$fixture_project/"
cp "$fixture_project/export_presets.cfg" "$fixture_project/presets-base"
export trace="$fixture/commandes.txt"
mkdir "$fixture_project/assets"
touch "$fixture_project/assets/arrivee.png"
printf '[remap]\n[deps]\nsource_file="res://assets/arrivee.png"\n' > "$fixture_project/assets/arrivee.png.import"
touch "$fixture_project/assets/script arrive.gd"
printf 'uid://exemplentrant\n' > "$fixture_project/assets/script arrive.gd.uid"
printf 'uid://exemple\n' > "$fixture_project/assets/locale.gd.uid"
export launch_state="$fixture/launchctl"
mkdir "$launch_state"
printf 'loaded\n' > "$launch_state/com.pandagart.vallee"
printf 'loaded\n' > "$launch_state/com.pandagart.deploiement"
cd "$fixture"
export HOME="./Maison de test"
trap 'cd "$project_dir"; rm -rf -- "$fixture"' EXIT

mkdir -p "$HOME/.config/pandagart" "$HOME/Library/LaunchAgents" "$HOME/Applications/Godot.app/Contents/MacOS"
printf 'TEAM_ID=AB12CDE345\nBUNDLE_ID=com.exemple.pandagart\n' > "$HOME/.config/pandagart/deploiement.conf"
touch "$HOME/Library/LaunchAgents/com.pandagart.vallee.plist"
cat > "$HOME/Applications/Godot.app/Contents/MacOS/Godot" <<'GODOT'
#!/bin/bash
set -euo pipefail
if [[ "$4" == --import ]]; then
    [[ "$#" == 4 && "$1" == --headless && "$2" == --path && -f "$3/project.godot" ]]
    if [[ "$3" == */projet ]]; then
        private_music=assets/audio/musique-privee
        if [[ -f "$fixture_project/$private_music/theme.ogg" ]]; then
            cmp "$fixture_project/$private_music/theme.ogg" "$3/$private_music/theme.ogg"
            [[ ! -e "$3/$private_music/theme.ogg.import" && ! -e "$3/$private_music/notes.txt" ]]
        else
            [[ ! -e "$3/$private_music" ]]
        fi
    fi
    printf 'import Godot\n' >> "$trace"
    exit "${IMPORT_STATUS:-0}"
fi
if [[ "$4" == --export-debug ]]; then
    printf 'export Godot\n' >> "$trace"
    grep -Fxq 'application/app_store_team_id="AB12CDE345"' "$3/export_presets.cfg"
    grep -Fxq 'application/bundle_identifier="com.exemple.pandagart"' "$3/export_presets.cfg"
    grep -Fxq 'application/short_version="0.10.0"' "$3/export_presets.cfg"
    grep -Fxq 'application/version="412"' "$3/export_presets.cfg"
    grep -Fxq 'include_filter="assets/*-OFL.txt,version_build.json,assets/audio/musique-privee/theme.ogg"' "$3/export_presets.cfg"
    grep -Eq '^\{"build":412,"commit":"0123456","date":"[^"]+Z"\}$' "$3/version_build.json"
    mkdir "$6"
    touch "$6/project.pbxproj"
fi
GODOT
chmod +x "$HOME/Applications/Godot.app/Contents/MacOS/Godot"

git() {
    shift 2
    case "$1" in
        rev-parse)
            if [[ "$2" == --short ]]; then printf '0123456\n'; else printf '0123456789abcdef\n'; fi ;;
        rev-list)
            [[ "$*" == 'rev-list --count 0123456789abcdef' ]] || return 1
            printf '412\n' ;;
        ls-files)
            if [[ "$2" == -z ]]; then printf 'project.godot\0export_presets.cfg\0'; fi ;;
        diff)
            if [[ "$2" == --cached ]]; then
                [[ "$*" == 'diff --cached --quiet -- export_presets.cfg' ]]
            elif [[ "$2" == --quiet ]]; then
                [[ "$*" == 'diff --quiet HEAD 0123456789abcdef -- :(top,icase,literal)assets/audio/musique-privee' ]] || return 2
                [[ "${PULL_PRIVATE_COLLISION:-0}" == 0 ]]
            else
                printf 'assets/arrivee.png.import\0assets/script arrive.gd.uid\0'
                if [[ "${PULL_LOCAL_COLLISION:-0}" == 1 ]]; then printf 'assets/notes.txt\0'; fi
                if [[ "${PULL_PRIVATE_COLLISION:-0}" == 1 ]]; then printf 'assets/audio/musique-privee/theme.ogg.import\0'; fi
            fi ;;
        fetch) [[ "$*" == fetch ]] ;;
        config) [[ "$*" == 'config --type=bool --get core.ignorecase' ]] && printf 'true\n' ;;
        merge-base) [[ "$*" == 'merge-base --is-ancestor HEAD 0123456789abcdef' ]] ;;
        status)
            if ! cmp -s "$fixture_project/presets-base" "$fixture_project/export_presets.cfg"; then
                printf ' M export_presets.cfg\n'
            fi ;;
        show) cat "$fixture_project/presets-base" ;;
        restore) cp "$fixture_project/presets-base" "$fixture_project/export_presets.cfg" ;;
        pull)
            [[ "$*" == 'pull --ff-only . 0123456789abcdef' ]] || return 1
            [[ ! -e "$fixture_project/assets/arrivee.png.import" && ! -e "$fixture_project/assets/script arrive.gd.uid" &&
                -f "$fixture_project/assets/locale.gd.uid" ]] || return 1
            cmp -s "$fixture_project/presets-base" "$fixture_project/export_presets.cfg" || return 1
            printf 'pull\n' >> "$trace"
            [[ "${PULL_FAIL:-0}" == 0 ]] || return 1
            if [[ "${PULL_CONFLICT:-0}" == 1 ]]; then
                sed 's/export_filter="all_resources"/export_filter="selected_resources"/' \
                    "$fixture_project/presets-base" > "$fixture_project/export_presets.cfg"
            fi
            printf '\n# Nouvelle version\n' >> "$fixture_project/export_presets.cfg" ;;
        merge-file) command git "$@" ;;
        *) return 1 ;;
    esac
}

launchctl() {
    local target=${!#} label state code remaining
    label=${target##*/}
    label=${label%.plist}
    local service="$launch_state/$label"
    case "$1" in
        print)
            [[ "$2" == gui/*/* ]] || return 0
            [[ -f "$service" ]] || return 1
            read -r state < "$service"
            if [[ "$state" != loaded ]]; then
                if (( state == 0 )); then
                    rm -f -- "$service"
                    return 1
                fi
                printf '%d\n' "$((state - 1))" > "$service"
            fi
            if [[ "$label" == com.pandagart.vallee ]]; then
                printf 'state = running\npid = 123\n'
            fi ;;
        enable) ;;
        bootout)
            printf 'bootout %s\n' "$label" >> "$trace"
            printf '%s\n' "${BOOTOUT_POLLS:-3}" > "$service" ;;
        bootstrap)
            printf 'bootstrap %s\n' "$label" >> "$trace"
            [[ ! -e "$service" && -r "$3" ]] || return 5
            if [[ -s "$launch_state/codes" ]]; then
                read -r code remaining < "$launch_state/codes"
                printf '%s' "${remaining:+$remaining$'\n'}" > "$launch_state/codes"
                if (( code != 0 )); then return "$code"; fi
            fi
            printf 'loaded\n' > "$service"
            if [[ "$label" == com.pandagart.vallee ]]; then
                printf '%s\n' "${SERVER_LOG:-$'Godot Engine v4.7.2\nvallée prête'}" >> "$HOME/Library/Logs/Pandagart/vallee.log"
            fi ;;
        kickstart)
            [[ "$#" == 2 && "$2" == */com.pandagart.deploiement ]] || return 1
            bash "$fixture_project/tools/macos/deployer.sh" --agent >/dev/null || true ;;
        *) return 1 ;;
    esac
}

sleep() {
    case "$1" in
        0.5|1) printf 'sleep %s\n' "$1" >> "$trace" ;;
        *) command sleep "$@" ;;
    esac
}

plutil() {
    if [[ "$1" == -lint ]]; then return 0; fi
    case "$2" in
        EnvironmentVariables.PANDAGART_CITE_1) printf 'code<un&secret' ;;
        EnvironmentVariables.PANDAGART_CITE_2) printf 'code>deux-secret' ;;
        CFBundleIdentifier) printf 'com.exemple.pandagart' ;;
        CFBundleExecutable) printf 'Pandagart' ;;
        CFBundleShortVersionString) printf '0.10.0' ;;
        CFBundleVersion) printf '%s' "${IOS_PLIST_BUILD:-412}" ;;
        ExpirationDate)
            # Un profil simulé dans les dossiers de Xcode porte sa propre date d’expiration.
            if [[ -f "${!#}" ]] && grep -q '^ExpirationDate=' "${!#}"; then
                sed -n 's/^ExpirationDate=//p' "${!#}"
            else
                printf '2099-12-31T12:00:00Z'
            fi ;;
        *) return 1 ;;
    esac
}

xcodebuild() {
    local profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" now updates=0
    [[ " $* " == *' -destination generic/platform=iOS '* &&
       " $* " == *' DEVELOPMENT_TEAM=AB12CDE345 CODE_SIGN_STYLE=Automatic '* ]] ||
        return 1
    if [[ " $* " == *' -allowProvisioningUpdates DEVELOPMENT_TEAM='* ]]; then updates=1; fi
    if [[ "${XCODE_ECHEC:-0}" == 1 ]]; then
        printf 'error: No profiles for com.exemple.pandagart were found\n'
        return 65
    fi
    # Session sans compte Apple : Xcode ne peut rien demander à Apple, seuls les profils du Mac servent.
    if [[ "${XCODE_ECHEC:-0}" == sans-compte ]] && (( updates )); then
        printf 'error: No Accounts: Add a new account in Accounts settings.\n'
        return 65
    fi
    # Comme Xcode : réutiliser un profil du bundle s’il en reste un, sinon en créer un de 7 jours
    # (seulement avec -allowProvisioningUpdates).
    if ! grep -qsx 'application-identifier=AB12CDE345.com.exemple.pandagart' "$profiles"/*.mobileprovision; then
        if (( ! updates )); then
            printf 'error: No profiles for com.exemple.pandagart were found\n'
            return 65
        fi
        mkdir -p "$profiles"
        now=${MAINTENANT:-$(command date +%s)}
        printf 'application-identifier=AB12CDE345.com.exemple.pandagart\nExpirationDate=epoch:%s\n' \
            "$((now + 604800))" > "$profiles/neuf-$now-$RANDOM.mobileprovision"
        printf 'xcode profil neuf\n' >> "$trace"
    fi
    if (( ! updates )); then printf 'xcode repli sans compte\n' >> "$trace"; fi
    while [[ "$1" != -derivedDataPath ]]; do shift; done
    local product="$2/Build/Products/Debug-iphoneos/Pandagart.app"
    mkdir -p "$product"
    touch "$product/Info.plist"
    printf 'Sortie Xcode pour AB12CDE345\n'
}

security() {
    # Décoder un profil simulé : le fichier texte tient lieu de plist.
    if [[ "$1 $2 $3 $5" == 'cms -D -i -o' && -f "$4" ]]; then cp -- "$4" "$6"; fi
}

PlistBuddy() {
    [[ "$1 $2" == '-c Print :Entitlements:application-identifier' ]] || return 1
    grep -q '^application-identifier=' "$3" || return 1
    sed -n 's/^application-identifier=//p' "$3"
}

date() {
    local now=${MAINTENANT:-}
    if [[ "${EXPIRER_PENDANT_VERIF:-0}" == 1 ]] && grep -q '^info processes verrouille$' "$trace"; then
        now=1700007300
    fi
    if [[ "$1" == -j && "$5" == epoch:* ]]; then
        printf '%s\n' "${5#epoch:}"
    elif [[ "$1" == -j ]]; then
        if [[ "${PROFIL_COURT:-0}" == 1 ]]; then
            printf '%s\n' "${now:-$(command date +%s)}"
        else
            printf '%s\n' "${EXPIRATION:-4102444800}"
        fi
    elif [[ "$1" == +%s && -n "$now" ]]; then
        printf '%s\n' "$now"
    else
        command date "$@"
    fi
}

xcrun() {
    if [[ "$2 $3" == 'list devices' ]]; then
        local pairing=unpaired
        if [[ "${TOUS_DISPONIBLES:-0}" == 1 ]]; then pairing=paired; fi
        cat <<JSON > "${!#}"
{"info":{"outcome":"success"},"result":{"devices":[
  {"identifier":"jeu-ouvert","deviceProperties":{"name":"iPhone de Kévin"},"hardwareProperties":{"productType":"iPhone16,1","udid":"00008130-001C24A42E92801C"},"connectionProperties":{"pairingState":"paired","tunnelState":"connected"}},
  {"identifier":"hors-ligne","deviceProperties":{"name":"iPhone absent"},"hardwareProperties":{"productType":"iPhone16,2","udid":"00008130-001C24A42E92802C"},"connectionProperties":{"pairingState":"paired","tunnelState":"unavailable"}},
  {"identifier":"wifi","deviceProperties":{"name":"iPhone salon"},"hardwareProperties":{"productType":"iPhone15,1","udid":"00008130-001C24A42E92803C"},"connectionProperties":{"pairingState":"paired","transportType":"localNetwork","tunnelState":"disconnected"}},
  {"identifier":"verrouille","deviceProperties":{"name":"iPhone verrouillé"},"hardwareProperties":{"productType":"iPhone16,3","udid":"00008130-001C24A42E92805C"},"connectionProperties":{"pairingState":"paired","tunnelState":"connected"}},
  {"identifier":"redemarre","deviceProperties":{"name":"iPhone redémarré"},"hardwareProperties":{"productType":"iPhone16,4","udid":"00008130-001C24A42E92806C"},"connectionProperties":{"pairingState":"paired","tunnelState":"connected"}},
  {"identifier":"non-associe","deviceProperties":{"name":"iPhone à associer"},"hardwareProperties":{"productType":"iPhone16,5","udid":"00008130-001C24A42E92807C"},"connectionProperties":{"pairingState":"$pairing"}},
  {"identifier":"simulateur","hardwareProperties":{"productType":"iPhone16,1","udid":"12345678-9123-4567-8912-345678912345"},"connectionProperties":{"pairingState":"paired"}},
  {"identifier":"tablette","hardwareProperties":{"productType":"iPad14,3","udid":"00008130-001C24A42E92804C"},"connectionProperties":{"pairingState":"paired"}}
]}}
JSON
        return
    fi
    printf '%s %s %s\n' "$3" "$4" "$6" >> "$trace"
    case "$3 $4" in
        'info lockState')
            local locked=false since_boot=true
            if [[ "${TOUS_DISPONIBLES:-0}" == 0 ]]; then
                case "$6" in
                    hors-ligne) return 1 ;;
                    verrouille) locked=true ;;
                    redemarre) since_boot=false ;;
                esac
            fi
            printf '{"info":{"outcome":"success"},"result":{"passcodeRequired":%s,"unlockedSinceBoot":%s}}\n' "$locked" "$since_boot" > "${!#}" ;;
        'info processes')
            local executable='file:///usr/libexec/some-process'
            if [[ "$6" == jeu-ouvert && "${JEU_FERME:-0}" == 0 ]]; then
                executable='file:///private/Containers/Pandagart.app/Pandagart'
            fi
            if [[ ( "$6" == verrouille && "${TOUS_DISPONIBLES:-0}" == 0 ) ||
                  ( "$6" == wifi && "${PROCESSUS_WIFI_ILLISIBLE:-0}" == 1 ) ]]; then return 1; fi
            printf '{"info":{"outcome":"success"},"result":{"runningProcesses":[{"processIdentifier":961},{"executable":"%s"}]}}\n' "$executable" > "${!#}" ;;
        'install app')
            if [[ "$6" == verrouille ]]; then
                if [[ "${MAINTENANT:-}" == 1700036000 ]]; then
                    if [[ ! -e "$retry" ]]; then printf 'Dernière tentative déjà consommée\n' >> "$trace"; fi
                fi
                case "${INSTALL_VERROUILLE:-ok}" in
                    verrou) printf 'The operation failed because the device was still locked. (com.apple.dt.CoreDeviceError error 10003)\n' >&2; return 1 ;;
                    signature) printf 'The provisioning profile is invalid.\n' >&2; return 1 ;;
                esac
            fi
            [[ "$6" != jeu-ouvert || "${TOUS_DISPONIBLES:-0}" == 1 ]] ;;
        'process launch') : ;;
        'copy to')
            # Liaison : le fichier déposé dans les documents de l’app est gardé pour vérification.
            [[ " $* " == *' --domain-type appDataContainer --domain-identifier com.exemple.pandagart '* &&
               " $* " == *' --destination Documents/liaison-vallee.cfg'* ]] || return 1
            local device=$6
            while [[ "$1" != --source ]]; do shift; done
            [[ -d "$fixture_project/depots" ]] || mkdir "$fixture_project/depots" || return 1
            cp -- "$2" "$fixture_project/depots/$device.cfg" ;;
        *) return 1 ;;
    esac
}
export -f git launchctl sleep plutil xcodebuild security PlistBuddy date xcrun

deployer="$fixture_project/tools/macos/deployer.sh"
launcher="$fixture_project/tools/macos/lancer-deploiement.sh"
logs="$HOME/Library/Logs/Pandagart"
state="$logs/deploiement-dernier.txt"
log="$logs/deploiement.log"
export retry="$HOME/Library/Application Support/Pandagart/deploiement/reessai-ios"
export MAINTENANT=1700000000

installer_serveur="$fixture_project/tools/macos/installer-serveur.sh"
export PANDAGART_CITE_1=code-cite-1 PANDAGART_CITE_2=code-cite-2
mkdir -p "$logs"
printf 'Godot Engine v4.7.1\nSCRIPT ERROR: Ancien démarrage\nvallée prête\n' > "$logs/vallee.log"
: > "$trace"
if sortie=$(IMPORT_STATUS=7 bash "$installer_serveur" 2>&1); then
    printf 'Un import Godot en échec doit arrêter l’installation du serveur.\n' >&2
    exit 1
fi
verifier "$sortie" 'Impossible d’importer les ressources du projet avec Godot.'
[[ $(cat "$trace") == 'import Godot' && $(cat "$launch_state/com.pandagart.vallee") == loaded ]]
[[ ! -s "$HOME/Library/LaunchAgents/com.pandagart.vallee.plist" ]]

: > "$trace"
sortie=$(SERVER_LOG=$'Godot Engine v4.7.2\nSCRIPT ERROR: Première tentative\nGodot Engine v4.7.2\nvallée prête' \
    bash "$installer_serveur" 2>&1)
verifier "$sortie" 'Serveur de la vallée prêt.'
verifier "$(cat "$trace")" $'import Godot\nbootout com.pandagart.vallee'
[[ "$sortie" != *'SCRIPT ERROR'* ]]

for erreur in 'SCRIPT ERROR: Compilation failed' 'ERROR: Failed to load script game.gd' \
    'ERROR: Failed loading resource diplomatie.svg'; do
    if sortie=$(SERVER_LOG=$(printf 'Godot Engine v4.7.2\n%s\nvallée prête' "$erreur") \
        bash "$installer_serveur" 2>&1); then
        printf 'Une erreur au dernier démarrage doit faire échouer l’installation.\n' >&2
        exit 1
    fi
    verifier "$sortie" "$erreur"
    [[ "$sortie" != *'Serveur de la vallée prêt.'* && "$sortie" != *'Ancien démarrage'* &&
       "$sortie" != *'Première tentative'* ]]
done
unset PANDAGART_CITE_1 PANDAGART_CITE_2
printf 'Tests du démarrage du serveur réussis.\n'

: > "$trace"
if PROFIL_COURT=1 bash "$deployer" --agent; then
    printf 'Le déploiement avec des iPhone ignorés doit être signalé comme incomplet.\n' >&2
    exit 1
fi
rapport=$(cat "$state")
verifier "$rapport" 'Reporté — iPhone de Kévin (jeu-ouvert) — jeu ouvert'
verifier "$rapport" 'Non joignable — iPhone absent (hors-ligne)'
verifier "$rapport" 'Non joignable — iPhone à associer (non-associe)'
verifier "$rapport" 'Verrouillé depuis le démarrage — iPhone redémarré (redemarre)'
verifier "$rapport" "Déverrouillez l'iPhone une fois depuis son redémarrage"
verifier "$rapport" 'Mis à jour — iPhone verrouillé (verrouille)'
verifier "$rapport" 'Mis à jour — iPhone salon (wifi)'
verifier "$rapport" 'expire avant le prochain passage'
verifier "$rapport" 'Profil iOS neuf demandé : aucun profil existant pour com.exemple.pandagart.'
[[ $(cat "$logs/version-ios-signee.txt") == 0.10.0 ]]
[[ ! -e "$retry" ]]
commandes=$(cat "$trace")
verifier "$commandes" $'import Godot\nexport Godot'
[[ "$commandes" != *pull* && "$commandes" != *bootout* && "$commandes" != *'install app jeu-ouvert'* ]]
[[ "$commandes" != *tablette* && "$commandes" != *simulateur* ]]
[[ "$commandes" != *'install app redemarre'* && "$commandes" != *'info lockState non-associe'* ]]
verifier "$commandes" "$(printf '%s\n' 'info processes verrouille' 'install app verrouille')"

if INSTALL_VERROUILLE=signature PROCESSUS_WIFI_ILLISIBLE=1 bash "$deployer" --agent; then exit 1; fi
rapport=$(cat "$state")
verifier "$rapport" 'Installation échouée — iPhone verrouillé (verrouille)'
verifier "$rapport" 'Reporté — iPhone salon (wifi) — impossible de vérifier si le jeu tourne'
verifier "$(cat "$retry")" 'verrouille'

if INSTALL_VERROUILLE=verrou bash "$deployer" --agent; then exit 1; fi
rapport=$(cat "$state")
verifier "$rapport" 'Verrouillé — à réessayer'
verifier "$rapport" "Déverrouillez l'iPhone ou laissez-le en charge sur le Wi-Fi"
verifier "$rapport" 'tentative 2/6'
verifier "$(head -n 1 "$retry")" '1700007200 4102444800 2'

: > "$trace"
MAINTENANT=1700007199 bash "$deployer" --reessai-ios
[[ ! -s "$trace" && $(cat "$state") == "$rapport" ]]
for attempt in 2 3 4 5 6; do
    if MAINTENANT=$((1700000000 + (attempt - 1) * 7200)) INSTALL_VERROUILLE=verrou \
        bash "$deployer" --reessai-ios; then exit 1; fi
done
[[ ! -e "$retry" && $(grep -c '^install app verrouille$' "$trace") == 5 ]]
verifier "$(cat "$trace")" 'Dernière tentative déjà consommée'
[[ $(cat "$trace") != *'install app wifi'* && $(cat "$trace") != *pull* && $(cat "$trace") != *bootout* ]]
MAINTENANT=1700043200 bash "$deployer" --reessai-ios
[[ $(grep -c '^install app verrouille$' "$trace") == 5 ]]

if EXPIRATION=1700007200 INSTALL_VERROUILLE=verrou bash "$deployer" --agent; then exit 1; fi
[[ ! -e "$retry" ]]
if EXPIRATION=1700007300 INSTALL_VERROUILLE=verrou bash "$deployer" --agent; then exit 1; fi
[[ -s "$retry" ]]
: > "$trace"
MAINTENANT=1700007300 bash "$deployer" --reessai-ios
[[ ! -s "$trace" && ! -e "$retry" ]]

if EXPIRATION=1700007300 INSTALL_VERROUILLE=verrou bash "$deployer" --agent; then exit 1; fi
: > "$trace"
if MAINTENANT=1700007200 EXPIRER_PENDANT_VERIF=1 bash "$deployer" --reessai-ios; then exit 1; fi
verifier "$(cat "$state")" 'Réessai iOS arrêté : le profil a expiré.'
[[ $(cat "$trace") != *'install app verrouille'* && ! -e "$retry" ]]

if INSTALL_VERROUILLE=verrou bash "$deployer" --agent; then exit 1; fi
: > "$trace"
MAINTENANT=1700007200 TOUS_DISPONIBLES=1 JEU_FERME=1 bash "$deployer" --reessai-ios
verifier "$(cat "$state")" 'Mis à jour — iPhone verrouillé (verrouille)'
[[ $(cat "$trace") != *'lockState wifi'* && ! -e "$retry" ]]
unset MAINTENANT

sed 's/app_store_team_id=""/app_store_team_id="ZZ99ZZZZZZ"/; s/export_filter="all_resources"/export_filter="customized"/' \
    "$fixture_project/presets-base" > "$fixture_project/export_presets.cfg"
cp "$fixture_project/export_presets.cfg" "$fixture_project/presets-attendus"
printf '[remap]\n[deps]\nsource_file="res://assets/arrivee.png"\n' > "$fixture_project/assets/arrivee.png.import"
cp "$fixture_project/assets/arrivee.png.import" "$fixture_project/metadata-attendue"
if PULL_FAIL=1 bash "$deployer" --sans-ios --sans-serveur; then
    printf 'Un échec de git pull doit rester visible.\n' >&2
    exit 1
fi
cmp "$fixture_project/presets-attendus" "$fixture_project/export_presets.cfg"
cmp "$fixture_project/metadata-attendue" "$fixture_project/assets/arrivee.png.import"
printf 'Notes locales à conserver.\n' > "$fixture_project/assets/notes.txt"
: > "$trace"
if PULL_LOCAL_COLLISION=1 bash "$deployer" --sans-ios --sans-serveur; then
    printf 'Un fichier local ordinaire doit arrêter la mise à jour.\n' >&2
    exit 1
fi
cmp "$fixture_project/metadata-attendue" "$fixture_project/assets/arrivee.png.import"
grep -Fxq 'Notes locales à conserver.' "$fixture_project/assets/notes.txt"
! grep -Fxq pull "$trace"

# Le fichier privé reste en place, même si Git annonce un fichier dans ce dossier.
private_music="$fixture_project/assets/audio/musique-privee"
mkdir "$fixture_project/assets/audio" "$private_music"
printf 'Piste de test\n' > "$private_music/theme.ogg"
printf '[remap]\n[deps]\nsource_file="res://assets/audio/musique-privee/theme.ogg"\n' > "$private_music/theme.ogg.import"
printf 'Notes privées\n' > "$private_music/notes.txt"
cp "$private_music/theme.ogg.import" "$fixture/metadata-privee-attendue"
: > "$trace"
if PULL_PRIVATE_COLLISION=1 bash "$deployer" --sans-ios --sans-serveur; then
    printf 'Une modification Git du dossier de musique privée doit arrêter la mise à jour.\n' >&2
    exit 1
fi
verifier "$(tail -n 16 "$log")" 'dossier de musique privée'
grep -Fxq 'Piste de test' "$private_music/theme.ogg"
cmp "$fixture/metadata-privee-attendue" "$private_music/theme.ogg.import"
! grep -Fxq pull "$trace"

# Un seul monde : chaque iPhone est lié à sa cité par son UDID ; les capitales portent les noms choisis.
cat >> "$HOME/.config/pandagart/deploiement.conf" <<'CONF'
# iPhone de Kévin (absent de la liste simulée) et iPhone salon
SIEGE_00008130-001A1CE40891401C=1
siege_ignore=1
CONF
if bash -c 'source "$1/commun.sh"; read_local_config' _ "$tools" 2>/dev/null; then
    printf 'Une clé inconnue de deploiement.conf doit être refusée.\n' >&2
    exit 1
fi
verifier "$(bash -c 'source "$1/commun.sh"; read_local_config' _ "$tools" 2>&1 || true)" 'Clé inconnue'
sed -i.bak '/^siege_ignore=/d' "$HOME/.config/pandagart/deploiement.conf"
cat >> "$HOME/.config/pandagart/deploiement.conf" <<'CONF'
SIEGE_00008130-001c24a42e92803c="2"
VALLEE_ADRESSE=192.168.1.20
CAPITALE_1=Eresh
CAPITALE_2="Guira"
CONF
cp "$HOME/.config/pandagart/deploiement.conf" "$fixture/conf-valide"
printf 'SIEGE_00008130-001C24A42E92806C=2\n' >> "$HOME/.config/pandagart/deploiement.conf"
verifier "$(bash -c 'source "$1/commun.sh"; read_local_config' _ "$tools" 2>&1 || true)" 'Deux iPhone ne peuvent pas partager la Cité 2'
cp "$fixture/conf-valide" "$HOME/.config/pandagart/deploiement.conf"
sortie=$(bash "$tools/deployer.sh" --simulation)
verifier "$sortie" 'Relier chaque iPhone installé à sa cité d’après son UDID'
verifier "$sortie" 'Liaison prévue : iPhone 00008130-001A1CE40891401C → Cité 1.'
verifier "$sortie" 'Liaison prévue : iPhone 00008130-001C24A42E92803C → Cité 2.'

printf 'ancienneDemande 1000000000\n' > "$HOME/Library/Application Support/Pandagart/deploiement/demande"
printf '5 37 0\n' > "$launch_state/codes"
if sortie=$(bash "$launcher"); then
    printf 'Un échec sur un iPhone doit être signalé à la commande SSH.\n' >&2
    exit 1
fi
verifier "$sortie" 'Serveur de la vallée prêt.'
verifier "$(cat "$trace")" "$(printf '%s\n' \
    'bootout com.pandagart.vallee' 'sleep 0.5' 'sleep 0.5' 'sleep 0.5' \
    'bootstrap com.pandagart.vallee' 'sleep 1' \
    'bootstrap com.pandagart.vallee' 'sleep 1' \
    'bootstrap com.pandagart.vallee')"
verifier "$sortie" 'Installation échouée — iPhone de Kévin (jeu-ouvert)'
verifier "$sortie" 'Mis à jour — iPhone salon (wifi)'
verifier "$sortie" 'Commit : 0123456789abcdef'
verifier "$sortie" 'Version : 0.10.0 (build 412)'
verifier "$(cat "$fixture_project/version_build.json")" '"build":412,"commit":"0123456"'
verifier "$(cat "$HOME/Library/LaunchAgents/com.pandagart.vallee.plist")" 'code&lt;un&amp;secret'
verifier "$(cat "$HOME/Library/LaunchAgents/com.pandagart.vallee.plist")" 'code&gt;deux-secret'
[[ $(grep -A1 'PANDAGART_CAPITALE_1' "$HOME/Library/LaunchAgents/com.pandagart.vallee.plist") == *'<string>Eresh</string>'* &&
   $(grep -A1 'PANDAGART_CAPITALE_2' "$HOME/Library/LaunchAgents/com.pandagart.vallee.plist") == *'<string>Guira</string>'* ]] || {
    printf 'Les noms des capitales doivent passer de deploiement.conf au LaunchAgent de la vallée.\n' >&2
    exit 1
}
verifier "$(cat "$fixture_project/export_presets.cfg")" '# Nouvelle version'
verifier "$(cat "$fixture_project/export_presets.cfg")" 'export_filter="customized"'
if grep -Eq '^application/(short_version|version)=' "$fixture_project/export_presets.cfg"; then
    printf 'La version iOS doit rester dans la copie temporaire.\n' >&2
    exit 1
fi
if grep -Eq 'AB12CDE345|ZZ99ZZZZZZ|code<un|code>deux' "$log" "$state" "$fixture_project/export_presets.cfg"; then
    printf 'Un code local a été conservé dans le dépôt ou écrit dans le journal.\n' >&2
    exit 1
fi

if INSTALL_VERROUILLE=verrou bash "$deployer" --agent; then exit 1; fi
[[ -s "$retry" ]]
: > "$trace"
sortie=$(TOUS_DISPONIBLES=1 bash "$deployer" --sans-serveur --sans-git --lancer-ios)
verifier "$sortie" 'iPhone mis à jour : 6. Non joignables : 0. Reportés : 0. Erreurs : 0.'
verifier "$(cat "$trace")" 'process launch wifi'
[[ ! -e "$retry" ]]
# Liaison par UDID : l’iPhone salon reçoit le siège 2 avant son ouverture, les autres restent sans liaison.
verifier "$sortie" 'Liaison — iPhone salon (wifi) — relié à la Cité 2'
verifier "$sortie" 'Liaison — iPhone verrouillé (verrouille) — non relié — ajoutez SIEGE_00008130-001C24A42E92805C=1 ou 2'
verifier "$sortie" 'iPhone reliés à leur cité : 1.'
verifier "$(cat "$trace")" "$(printf '%s\n' 'copy to wifi' 'process launch wifi')"
[[ $(grep -c '^copy to ' "$trace") == 1 && ! -e "$fixture_project/depots/verrouille.cfg" ]]
liaison=$(cat "$fixture_project/depots/wifi.cfg")
verifier "$liaison" '[liaison]'
verifier "$liaison" 'address="192.168.1.20"'
verifier "$liaison" 'port=24422'
verifier "$liaison" 'seat=2'
verifier "$liaison" 'code="code>deux-secret"'
if grep -Eq 'code<un|code>deux' "$log" "$state"; then
    printf 'Le code d’une cité ne doit jamais apparaître dans le journal.\n' >&2
    exit 1
fi
# Sans code relisible dans le LaunchAgent, la liaison échoue et le déploiement le signale.
mv "$HOME/Library/LaunchAgents/com.pandagart.vallee.plist" "$fixture/vallee.plist"
if sortie=$(TOUS_DISPONIBLES=1 bash "$deployer" --sans-serveur --sans-git); then
    printf 'Une liaison impossible doit être signalée.\n' >&2
    exit 1
fi
verifier "$sortie" 'Liaison — iPhone salon (wifi) — liaison impossible'
mv "$fixture/vallee.plist" "$HOME/Library/LaunchAgents/com.pandagart.vallee.plist"
# Relier sans réinstaller : l’iPhone configuré absent de Xcode est signalé.
rm -rf -- "$fixture_project/depots"
if sortie=$(TOUS_DISPONIBLES=1 bash "$fixture_project/tools/macos/relier-iphones.sh"); then
    printf 'Un iPhone configuré introuvable doit être signalé.\n' >&2
    exit 1
fi
verifier "$sortie" 'Relié — iPhone salon (00008130-001C24A42E92803C) — relié à la Cité 2'
verifier "$sortie" 'Introuvable — iPhone 00008130-001A1CE40891401C (Cité 1)'
verifier "$(cat "$fixture_project/depots/wifi.cfg")" 'seat=2'
printf 'Tests de la liaison des iPhone réussis.\n'

: > "$trace"
if IOS_PLIST_BUILD=1 bash "$deployer" --sans-serveur --sans-git; then
    printf 'Un build iOS signé avec un numéro incorrect doit être refusé.\n' >&2
    exit 1
fi
verifier "$(cat "$log")" 'L’app iOS signée ne porte pas la version 0.10.0 (build 412).'
[[ $(cat "$trace") != *'install app'* ]]

# Profil neuf à chaque release et avant expiration. Rejouer l’incident du 2026-12-03 :
# déploiement à 16 h 31 UTC, profil du 2 décembre réutilisable qui expire le 9 à 08 h 47 UTC.
xcode_profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
profile_archive="$HOME/Jeux/profils-ios-anciens"
signed_version="$logs/version-ios-signee.txt"
auto_pass="$HOME/Library/Application Support/Pandagart/deploiement/passage-automatique-ios"
rm -rf -- "$xcode_profiles" "$profile_archive"
# Sans passage automatique connu, le prochain passage est compté depuis maintenant.
rm -f -- "$auto_pass"
mkdir -p "$xcode_profiles" "$profile_archive"
printf 'application-identifier=AB12CDE345.com.exemple.pandagart\nExpirationDate=epoch:1796806020\n' \
    > "$xcode_profiles/6F0C-du-2-decembre.mobileprovision"
printf 'application-identifier=AB12CDE345.com.exemple.autre\nExpirationDate=epoch:1796806020\n' \
    > "$xcode_profiles/autre-app.mobileprovision"
for jour_archive in 1 2 3 4 5 6; do
    printf 'x\n' > "$profile_archive/2026110$jour_archive-090000-vieux.mobileprovision"
done
printf 'x\n' > "$profile_archive/deplace-a-la-main.mobileprovision"
printf '0.10.0\n' > "$signed_version"
: > "$trace"
MAINTENANT=1796315460 TOUS_DISPONIBLES=1 bash "$deployer" --sans-serveur --sans-git
rapport=$(cat "$state")
verifier "$rapport" 'Calendrier iOS : prochain passage automatique du 2026-12-09T16:31:00Z (UTC), 6 jours après maintenant, faute de dernier passage automatique connu.'
verifier "$rapport" 'Profil iOS neuf demandé : le profil actuel expire le epoch:1796806020 (UTC), avant le prochain passage automatique du 2026-12-09T16:31:00Z (UTC) + 12 h.'
verifier "$rapport" "Ancien profil iOS déplacé dans $profile_archive (1 fichier(s))."
verifier "$rapport" 'Expiration du profil iOS :'
[[ "$rapport" != *'expire avant le prochain passage'* && "$rapport" != *AB12CDE345* ]]
verifier "$(cat "$trace")" 'xcode profil neuf'
[[ ! -e "$xcode_profiles/6F0C-du-2-decembre.mobileprovision" && -f "$xcode_profiles/autre-app.mobileprovision" ]]
archives=("$profile_archive"/*-6F0C-du-2-decembre.mobileprovision)
[[ -f "${archives[0]}" && -f "$profile_archive/deplace-a-la-main.mobileprovision" ]]
[[ $(ls "$profile_archive" | grep -Ec '^[0-9]{8}-[0-9]{6}-') == 5 &&
   ! -e "$profile_archive/20261101-090000-vieux.mobileprovision" &&
   ! -e "$profile_archive/20261102-090000-vieux.mobileprovision" ]]
[[ $(cat "$signed_version") == 0.10.0 ]]
# Un déploiement manuel ne fixe pas le calendrier des passages automatiques.
[[ ! -e "$auto_pass" ]]

# Un nouveau build de la même version, une heure plus tard, garde le profil neuf.
: > "$trace"
MAINTENANT=1796319060 TOUS_DISPONIBLES=1 bash "$deployer" --sans-serveur --sans-git
verifier "$(cat "$state")" 'Profil iOS conservé : version 0.10.0 déjà signée, profil valable jusqu’au epoch:1796920260 (UTC)'
[[ $(cat "$trace") != *'xcode profil neuf'* ]]

# Le passage automatique de 6 jours applique la même règle, couvre le passage suivant
# et mémorise sa date : elle fixe le calendrier des passages suivants.
: > "$trace"
MAINTENANT=1796833860 TOUS_DISPONIBLES=1 JEU_FERME=1 bash "$deployer" --agent
verifier "$(cat "$state")" 'Profil iOS neuf demandé : le profil actuel expire le epoch:1796920260 (UTC)'
verifier "$(cat "$state")" '6 jours après ce passage automatique.'
verifier "$(cat "$trace")" 'xcode profil neuf'
profil_courant=("$xcode_profiles"/neuf-*.mobileprovision)
[[ ${#profil_courant[@]} == 1 ]]
verifier "$(cat "${profil_courant[0]}")" "ExpirationDate=epoch:$((1796833860 + 604800))"
[[ $(cat "$auto_pass") == 1796833860 ]]

# Incident du 2026-12-04 : déploiement manuel 1 jour après le passage automatique, même version.
# Le prochain passage reste celui du calendrier (6 jours après le passage automatique) :
# le profil du passage automatique le couvre, il est conservé.
: > "$trace"
MAINTENANT=$((1796833860 + 86400)) TOUS_DISPONIBLES=1 bash "$deployer" --sans-serveur --sans-git
rapport=$(cat "$state")
verifier "$rapport" "Calendrier iOS : prochain passage automatique du 2026-12-15T16:31:00Z (UTC), calendrier de 6 jours depuis le dernier passage automatique réussi du 2026-12-09T16:31:00Z (UTC)."
verifier "$rapport" "Profil iOS conservé : version 0.10.0 déjà signée, profil valable jusqu’au epoch:$((1796833860 + 604800)) (UTC), après le prochain passage automatique du 2026-12-15T16:31:00Z (UTC) + 12 h."
verifier "$rapport" 'Déploiement terminé.'
[[ $(cat "$trace") != *'xcode profil neuf'* && $(cat "$auto_pass") == 1796833860 ]]
# Un kickstart à la main du LaunchAgent, le même jour, ne décale pas non plus le calendrier.
: > "$trace"
MAINTENANT=$((1796833860 + 90000)) TOUS_DISPONIBLES=1 JEU_FERME=1 bash "$deployer" --agent
verifier "$(cat "$state")" 'Profil iOS conservé : version 0.10.0 déjà signée'
[[ $(cat "$trace") != *'xcode profil neuf'* && $(cat "$auto_pass") == 1796833860 ]]

# Nouvelle release, compte Apple inaccessible (« No Accounts ») : Xcode ne peut pas créer
# le profil neuf. Le profil actuel, valable encore 6 jours, revient et sert à signer : les iPhone
# reçoivent la version. La version n’est pas mémorisée, le profil neuf sera redemandé.
printf '0.9.0\n' > "$signed_version"
: > "$trace"
MAINTENANT=1796920300 XCODE_ECHEC=sans-compte TOUS_DISPONIBLES=1 bash "$deployer" --sans-serveur --sans-git
rapport=$(cat "$state")
verifier "$rapport" 'Profil iOS neuf demandé : nouvelle version 0.10.0 (dernière signée : 0.9.0).'
verifier "$rapport" 'Ancien profil iOS remis en place.'
verifier "$rapport" "Profil neuf impossible (compte Apple inaccessible : ouvrez Xcode sur le Mac). Profil actuel utilisé jusqu’au epoch:$((1796833860 + 604800)) (UTC)."
verifier "$rapport" 'Version 0.10.0 non mémorisée comme signée : le prochain déploiement redemandera un profil neuf.'
verifier "$rapport" 'iPhone mis à jour : 6.'
verifier "$rapport" 'Déploiement terminé.'
[[ "$rapport" != *'Aucun iPhone n’a été mis à jour'* ]]
verifier "$(cat "$trace")" 'xcode repli sans compte'
[[ $(cat "$trace") != *'xcode profil neuf'* ]]
[[ -f "${profil_courant[0]}" && $(cat "$signed_version") == 0.9.0 && $(cat "$auto_pass") == 1796833860 ]]

# Le repli échoue aussi : rien n’est installé.
: > "$trace"
if MAINTENANT=1796920300 XCODE_ECHEC=1 bash "$deployer" --sans-serveur --sans-git; then
    printf 'Un échec de signature avec le profil neuf et le profil actuel doit être signalé.\n' >&2
    exit 1
fi
rapport=$(cat "$state")
verifier "$rapport" 'Échec de la signature iOS avec un profil neuf, puis avec le profil actuel. Aucun iPhone n’a été mis à jour.'
verifier "$rapport" 'Ancien profil iOS remis en place.'
verifier "$rapport" 'Déploiement incomplet. Étape : signature iOS.'
[[ -f "${profil_courant[0]}" && $(cat "$trace") != *'install app'* ]]

# Aucun profil valable au moins 24 h : pas de repli, l’ancien profil revient, rien n’est installé.
: > "$trace"
if MAINTENANT=$((1796833860 + 604800 - 86399)) XCODE_ECHEC=sans-compte bash "$deployer" --sans-serveur --sans-git; then
    printf 'Sans profil valable 24 h, un profil neuf impossible doit faire échouer la signature.\n' >&2
    exit 1
fi
rapport=$(cat "$state")
verifier "$rapport" 'Ancien profil iOS remis en place.'
verifier "$rapport" 'Échec de la signature iOS avec un profil neuf, et aucun profil actuel valable au moins 24 h (compte Apple inaccessible : ouvrez Xcode sur le Mac). Aucun iPhone n’a été mis à jour.'
verifier "$rapport" 'Déploiement incomplet. Étape : signature iOS.'
verifier "$(cat "$log")" 'Xcode n’a pas pu compiler ou signer l’app iOS.'
[[ -f "${profil_courant[0]}" && $(cat "$signed_version") == 0.9.0 ]]
[[ $(cat "$trace") != *'install app'* && $(cat "$trace") != *'xcode repli'* ]]

# La même release signée avec succès : profil neuf et version mémorisée.
: > "$trace"
MAINTENANT=1796920300 TOUS_DISPONIBLES=1 bash "$deployer" --sans-serveur --sans-git
verifier "$(cat "$state")" 'Profil iOS neuf demandé : nouvelle version 0.10.0 (dernière signée : 0.9.0).'
verifier "$(cat "$trace")" 'xcode profil neuf'
[[ ! -e "${profil_courant[0]}" && $(cat "$signed_version") == 0.10.0 ]]
sortie=$(bash "$tools/deployer.sh" --simulation --agent)
verifier "$sortie" 'Dernière version signée : 0.10.0.'
verifier "$sortie" 'Profil de signature : neuf seulement si le profil actuel manque ou expire avant le prochain passage automatique + 12 h.'
verifier "$sortie" 'Prochain passage automatique : '
verifier "$sortie" 'signer avec le profil actuel s’il reste valable au moins 24 h'
printf 'Tests du profil iOS neuf à chaque release réussis.\n'

if sortie=$(perl -MFcntl=:flock -e '
    open my $lock, ">>", shift @ARGV or die $!;
    flock($lock, LOCK_EX) or die $!;
    system("bash", @ARGV);
    exit($? >> 8);
' "$HOME/Library/Application Support/Pandagart/deploiement/verrou" "$deployer" --sans-ios --sans-git 2>&1); then
    printf 'Deux déploiements ne doivent pas tourner en même temps.\n' >&2
    exit 1
fi
verifier "$sortie" 'Un autre déploiement est en cours.'

installer="$fixture_project/tools/macos/installer-deploiement.sh"
: > "$trace"
printf '37 0\n' > "$launch_state/codes"
bash "$installer"
verifier "$(cat "$trace")" "$(printf '%s\n' \
    'bootout com.pandagart.deploiement' 'sleep 0.5' 'sleep 0.5' 'sleep 0.5' \
    'bootstrap com.pandagart.deploiement' 'sleep 1' 'bootstrap com.pandagart.deploiement')"
agent="$HOME/Library/LaunchAgents/com.pandagart.deploiement.plist"
retry_agent="$HOME/Library/LaunchAgents/com.pandagart.deploiement.reessai-ios.plist"
verifier "$(cat "$agent")" '<integer>518400</integer>'
verifier "$(cat "$agent")" "$deployer"
verifier "$(cat "$retry_agent")" '<string>--reessai-ios</string>'
verifier "$(cat "$retry_agent")" '<integer>60</integer>'
verifier "$(cat "$trace")" 'bootstrap com.pandagart.deploiement.reessai-ios'
# Le chargement du LaunchAgent fixe le départ du calendrier des passages automatiques.
[[ $(cat "$HOME/Library/Application Support/Pandagart/deploiement/passage-automatique-ios") =~ ^[1-9][0-9]+$ ]]

: > "$trace"
if sortie=$(BOOTOUT_POLLS=31 bash "$installer" 2>&1); then
    printf 'Un LaunchAgent encore chargé après 15 secondes doit bloquer son remplacement.\n' >&2
    exit 1
fi
verifier "$sortie" 'toujours chargé après 15 secondes'
[[ $(grep -c '^sleep 0\.5$' "$trace") == 30 ]]
[[ $(cat "$trace") != *bootstrap* ]]
printf 'loaded\n' > "$launch_state/com.pandagart.deploiement"

bash "$fixture_project/tools/macos/desinstaller-deploiement.sh"
[[ ! -e "$agent" && ! -e "$retry_agent" && ! -e "$retry" && -f "$state" && ! -e "$auto_pass" &&
   -f "$HOME/Library/LaunchAgents/com.pandagart.vallee.plist" ]]

: > "$trace"
printf '5 37 5 37 5 0\n' > "$launch_state/codes"
if sortie=$(bash "$deployer" --sans-ios --sans-git); then
    printf 'Un rechargement de secours doit laisser le déploiement en échec.\n' >&2
    exit 1
fi
verifier "$sortie" 'Déploiement incomplet. Étape : redémarrage de la vallée.'
verifier "$sortie" 'LaunchAgent de la vallée rechargé en secours.'
[[ $(grep -c '^bootstrap com.pandagart.vallee$' "$trace") == 6 ]]
[[ $(grep -c '^sleep 1$' "$trace") == 4 ]]
[[ $(cat "$launch_state/com.pandagart.vallee") == loaded ]]

: > "$trace"
printf '2 5 0\n' > "$launch_state/codes"
if sortie=$(bash "$deployer" --sans-ios --sans-git); then
    printf 'Un échec du rechargement de secours doit être signalé.\n' >&2
    exit 1
fi
verifier "$sortie" 'Impossible de recharger le LaunchAgent de la vallée en secours.'
[[ $(grep -c '^bootstrap com.pandagart.vallee$' "$trace") == 2 ]]
[[ $(cat "$trace") != *'sleep 1'* ]]

cp "$fixture_project/presets-attendus" "$fixture_project/export_presets.cfg"
if PULL_CONFLICT=1 bash "$deployer" --sans-ios --sans-serveur; then
    printf 'Un conflit de fusion doit arrêter le déploiement.\n' >&2
    exit 1
fi
if sortie=$(bash "$deployer" --sans-serveur --sans-git); then
    printf 'Un déploiement suivant doit attendre la reprise des réglages locaux.\n' >&2
    exit 1
fi
verifier "$sortie" 'Réglages d’export locaux conservés'
printf 'Tests du déploiement simulé sur Mac réussis.\n'
