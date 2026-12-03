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
if [[ "$4" == --export-debug ]]; then
    grep -Fxq 'application/app_store_team_id="AB12CDE345"' "$3/export_presets.cfg"
    grep -Fxq 'application/bundle_identifier="com.exemple.pandagart"' "$3/export_presets.cfg"
    grep -Fxq 'application/short_version="0.10.0"' "$3/export_presets.cfg"
    grep -Fxq 'application/version="412"' "$3/export_presets.cfg"
    grep -Fq 'include_filter="assets/*-OFL.txt,version_build.json"' "$3/export_presets.cfg"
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
        ls-files) printf 'project.godot\0export_presets.cfg\0' ;;
        diff) [[ "$*" == 'diff --cached --quiet -- export_presets.cfg' ]] ;;
        status)
            if ! cmp -s "$fixture_project/presets-base" "$fixture_project/export_presets.cfg"; then
                printf ' M export_presets.cfg\n'
            fi ;;
        show) cat "$fixture_project/presets-base" ;;
        restore) cp "$fixture_project/presets-base" "$fixture_project/export_presets.cfg" ;;
        pull)
            [[ "$*" == 'pull --ff-only' ]] || return 1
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
                printf 'vallée prête\n' >> "$HOME/Library/Logs/Pandagart/vallee.log"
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
        ExpirationDate) printf '2099-12-31T12:00:00Z' ;;
        *) return 1 ;;
    esac
}

xcodebuild() {
    [[ " $* " == *' -destination generic/platform=iOS '* &&
       " $* " == *' -allowProvisioningUpdates DEVELOPMENT_TEAM=AB12CDE345 CODE_SIGN_STYLE=Automatic '* ]] ||
        return 1
    while [[ "$1" != -derivedDataPath ]]; do shift; done
    local product="$2/Build/Products/Debug-iphoneos/Pandagart.app"
    mkdir -p "$product"
    touch "$product/Info.plist"
    printf 'Sortie Xcode pour AB12CDE345\n'
}

security() { :; }

date() {
    local now=${MAINTENANT:-}
    if [[ "${EXPIRER_PENDANT_VERIF:-0}" == 1 ]] && grep -q '^info processes verrouille$' "$trace"; then
        now=1700007300
    fi
    if [[ "$1" == -j ]]; then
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
        *) return 1 ;;
    esac
}
export -f git launchctl sleep plutil xcodebuild security date xcrun

deployer="$fixture_project/tools/macos/deployer.sh"
launcher="$fixture_project/tools/macos/lancer-deploiement.sh"
logs="$HOME/Library/Logs/Pandagart"
state="$logs/deploiement-dernier.txt"
log="$logs/deploiement.log"
export retry="$HOME/Library/Application Support/Pandagart/deploiement/reessai-ios"
export MAINTENANT=1700000000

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
[[ ! -e "$retry" ]]
commandes=$(cat "$trace")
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
if PULL_FAIL=1 bash "$deployer" --sans-ios --sans-serveur; then
    printf 'Un échec de git pull doit rester visible.\n' >&2
    exit 1
fi
cmp "$fixture_project/presets-attendus" "$fixture_project/export_presets.cfg"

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
sortie=$(TOUS_DISPONIBLES=1 bash "$deployer" --sans-serveur --sans-git --lancer-ios)
verifier "$sortie" 'iPhone mis à jour : 6. Non joignables : 0. Reportés : 0. Erreurs : 0.'
verifier "$(cat "$trace")" 'process launch wifi'
[[ ! -e "$retry" ]]

: > "$trace"
if IOS_PLIST_BUILD=1 bash "$deployer" --sans-serveur --sans-git; then
    printf 'Un build iOS signé avec un numéro incorrect doit être refusé.\n' >&2
    exit 1
fi
verifier "$(cat "$log")" 'L’app iOS signée ne porte pas la version 0.10.0 (build 412).'
[[ $(cat "$trace") != *'install app'* ]]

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
[[ ! -e "$agent" && ! -e "$retry_agent" && ! -e "$retry" && -f "$state" &&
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
