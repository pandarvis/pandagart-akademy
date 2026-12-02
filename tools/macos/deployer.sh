#!/bin/bash
set -euo pipefail
set +x

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/deploiement-commun.sh"
source "$script_dir/appareils-ios.sh"
project_dir=$(cd -- "$script_dir/../.." && pwd -P)
source "$project_dir/tools/version.sh"

ios=1
server=1
pull=1
simulation=0
agent=0
retry_ios=0
launch_app=0
parse_options() {
    while (( $# )); do
        case "$1" in
            --sans-ios) ios=0 ;;
            --sans-serveur) server=0 ;;
            --sans-git) pull=0 ;;
            --simulation) simulation=1 ;;
            --agent) agent=1 ;;
            --reessai-ios) agent=1; retry_ios=1 ;;
            --lancer-ios) launch_app=1 ;;
            --aide|-h|--help)
                printf 'Utilisation : bash tools/macos/deployer.sh [--sans-ios] [--sans-serveur] [--sans-git] [--simulation] [--lancer-ios]\n'
                exit 0 ;;
            *) fail "Option inconnue : $1" ;;
        esac
        shift
    done
}
parse_options "$@"
if (( agent )); then
    # Un lancement du LaunchAgent sans demande SSH sert uniquement à renouveler iOS.
    ios=1
    server=0
    pull=0
    launch_app=0
fi

if (( simulation )); then
    printf 'Simulation du déploiement de %s\n' "$project_dir"
    if (( pull )); then
        printf 'Mettre de côté export_presets.cfg, lancer git pull --ff-only et réappliquer les réglages locaux.\n'
    fi
    printf 'Préparer le numéro de build et importer le projet avec Godot en mode headless.\n'
    if (( server )); then
        printf 'Réinstaller le serveur avec les codes existants et attendre « vallée prête ».\n'
    fi
    if (( ios )); then
        printf 'Lire la configuration Apple locale et préparer une copie pour l’export iOS.\n'
        printf 'Exporter build/ios/Pandagart.xcodeproj et signer l’app avec xcodebuild en Debug.\n'
        printf 'Installer l’app sur chaque iPhone physique joignable.\n'
        if (( agent )); then
            printf 'Préserver les parties ouvertes et réessayer les iPhone en attente après 2 h, avant l’expiration du profil.\n'
        fi
        if (( launch_app )); then printf 'Ouvrir l’app sur les iPhone mis à jour.\n'; fi
    fi
    printf 'Écrire le journal et le résumé du déploiement.\n'
    exit 0
fi

read_signing_config() {
    local line key value
    team_id=
    bundle_id=
    [[ -r "$deploy_config" ]] || fail "Crée le fichier $deploy_config comme indiqué dans docs/ios.md."
    while IFS= read -r line || [[ -n "$line" ]]; do
        line=${line%$'\r'}
        [[ "$line" =~ ^[[:space:]]*(#.*)?$ ]] && continue
        [[ "$line" =~ ^[[:space:]]*(TEAM_ID|BUNDLE_ID)[[:space:]]*=[[:space:]]*([^[:space:]]*)[[:space:]]*$ ]] ||
            fail "Le fichier de configuration doit contenir TEAM_ID et éventuellement BUNDLE_ID."
        key=${BASH_REMATCH[1]}
        value=${BASH_REMATCH[2]}
        case "$value" in
            \"*\"|\'*\') value=${value:1:${#value}-2} ;;
        esac
        case "$key" in
            TEAM_ID) team_id=$value ;;
            BUNDLE_ID) bundle_id=$value ;;
        esac
    done < "$deploy_config"
    [[ "$team_id" =~ ^[A-Z0-9]{10}$ ]] || fail "TEAM_ID doit contenir 10 lettres majuscules ou chiffres."
    [[ -z "$bundle_id" || "$bundle_id" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]] ||
        fail "BUNDLE_ID doit avoir la forme com.exemple.pandagart."
}

# Retrouver les options du preset iOS même si des presets sont ajoutés avant lui.
write_ios_settings() {
    IOS_TEAM="$2" IOS_BUNDLE="$3" IOS_RELEASE="$4" IOS_BUILD="$5" awk '
        { sub(/\r$/, "") }
        /^\[preset\.[0-9]+\]$/ { preset = $0; sub(/\]$/, "", preset) }
        /^platform="iOS"$/ { ios = preset ".options]" }
        /^\[/ { in_ios = (ios != "" && $0 == ios) }
        in_ios && ENVIRON["IOS_RELEASE"] != "" {
            if ($0 == ios) {
                print
                print "application/short_version=\"" ENVIRON["IOS_RELEASE"] "\""
                print "application/version=\"" ENVIRON["IOS_BUILD"] "\""
                next
            }
            if (/^application\/(short_version|version)=/) next
        }
        in_ios && /^application\/app_store_team_id=/ {
            $0 = "application/app_store_team_id=\"" ENVIRON["IOS_TEAM"] "\""
            team_found = 1
        }
        in_ios && /^application\/bundle_identifier=/ {
            if (ENVIRON["IOS_BUNDLE"] != "")
                $0 = "application/bundle_identifier=\"" ENVIRON["IOS_BUNDLE"] "\""
            bundle_found = 1
        }
        { print }
        END { if (!team_found || !bundle_found) exit 1 }
    ' "$1"
}

update_checkout() {
    local changes
    git -C "$project_dir" diff --cached --quiet -- export_presets.cfg ||
        fail "Retire export_presets.cfg de l’index Git avant le déploiement."
    changes=$(git -C "$project_dir" status --porcelain -- export_presets.cfg)
    if [[ -n "$changes" ]]; then
        git -C "$project_dir" show HEAD:export_presets.cfg |
            awk '{ sub(/\r$/, ""); print }' > "$work/presets-base"
        # La valeur de signature saisie dans Godot est remplacée par la configuration locale.
        write_ios_settings "$presets" '' '' '' '' > "$work/presets-locaux" ||
            fail "Impossible de lire le préréglage iOS local."
        presets_backup=$(mktemp "$deploy_dir/export_presets.XXXXXX")
        if ! cp -- "$presets" "$presets_backup"; then
            rm -f -- "$presets_backup"
            fail "Impossible de mettre de côté les réglages d’export locaux."
        fi
        restore_presets=1
        git -C "$project_dir" restore --worktree -- export_presets.cfg
    fi

    GIT_TERMINAL_PROMPT=0 git -C "$project_dir" pull --ff-only
    restore_presets=0
    if [[ -n "$presets_backup" ]]; then
        awk '{ sub(/\r$/, ""); print }' "$presets" > "$work/presets-distants"
        git -C "$project_dir" merge-file -p "$work/presets-distants" "$work/presets-base" "$work/presets-locaux" \
            > "$work/presets-fusion" || fail "Les réglages d’export locaux et ceux de la nouvelle version se recouvrent."
        cat "$work/presets-fusion" > "$presets"
        rm -f -- "$presets_backup"
        presets_backup=
    fi
}

reinstall_server() {
    local code1 code2
    [[ -r "$agent_plist" ]] || fail "Installe d’abord le serveur avec installer-serveur.sh."
    code1=$(plutil -extract EnvironmentVariables.PANDAGART_CITE_1 raw -o - "$agent_plist" 2>/dev/null) ||
        fail "Impossible de relire le code de la Cité 1 dans le LaunchAgent de la vallée."
    code2=$(plutil -extract EnvironmentVariables.PANDAGART_CITE_2 raw -o - "$agent_plist" 2>/dev/null) ||
        fail "Impossible de relire le code de la Cité 2 dans le LaunchAgent de la vallée."
    [[ -n "$code1" && -n "$code2" ]] || fail "Les deux codes doivent figurer dans le LaunchAgent de la vallée."
    PANDAGART_CITE_1="$code1" PANDAGART_CITE_2="$code2" bash "$script_dir/installer-serveur.sh"
}

run_ios() {
    "$@" 2>&1 | IOS_TEAM="$team_id" awk '{ gsub(ENVIRON["IOS_TEAM"], "[équipe Apple]"); print; fflush() }'
}

build_ios() {
    local ios_project="$work/projet" xcode_project products
    mkdir -p "$ios_project/build/ios"
    # Copier seulement les fichiers suivis, avec leur contenu local, dans un dossier hors Git.
    git -C "$project_dir" ls-files -z |
        tar -C "$project_dir" -cf - --null -T - | tar -C "$ios_project" -xf -
    write_ios_settings "$presets" "$team_id" "$bundle_id" "$version_marketing" "$version_build" \
        > "$ios_project/export_presets.cfg" ||
        fail "Impossible de préparer le préréglage iOS."
    write_version_build "$ios_project/version_build.json" || fail "Impossible d’écrire la version de l’app iOS."
    run_ios "$godot" --headless --path "$ios_project" --import
    xcode_project="$ios_project/build/ios/Pandagart.xcodeproj"
    run_ios "$godot" --headless --path "$ios_project" --export-debug iOS "$xcode_project"
    [[ -f "$xcode_project/project.pbxproj" ]] || fail "Godot n’a pas produit le projet Xcode iOS."

    step="signature iOS"
    printf 'Compilation et signature iOS avec Xcode…\n'
    products="$work/xcode"
    run_ios xcodebuild -quiet -project "$xcode_project" -scheme Pandagart -configuration Debug \
        -destination 'generic/platform=iOS' -derivedDataPath "$products" \
        -allowProvisioningUpdates "DEVELOPMENT_TEAM=$team_id" CODE_SIGN_STYLE=Automatic \
        PROVISIONING_PROFILE_SPECIFIER= PROVISIONING_PROFILE= build
    app="$products/Build/Products/Debug-iphoneos/Pandagart.app"
    [[ -d "$app" && -f "$app/Info.plist" ]] || fail "Xcode n’a pas produit l’app iOS."
    app_bundle=$(plutil -extract CFBundleIdentifier raw -o - "$app/Info.plist")
    app_executable=$(plutil -extract CFBundleExecutable raw -o - "$app/Info.plist")
    [[ -n "$app_bundle" && -n "$app_executable" ]] || fail "Impossible d’identifier l’app compilée."
    [[ $(plutil -extract CFBundleShortVersionString raw -o - "$app/Info.plist") == "$version_marketing" &&
       $(plutil -extract CFBundleVersion raw -o - "$app/Info.plist") == "$version_build" ]] ||
        fail "L’app iOS signée ne porte pas la version $version_marketing (build $version_build)."
}

record_device() {
    local result=$1 name=$2 identifier=$3 detail=$4
    printf '%s — %s (%s)%s\n' "$result" "$name" "$identifier" "$detail"
    printf '%s — %s (%s)%s\n' "$result" "$name" "$identifier" "$detail" >> "$summary"
}

retry_profile_expired() {
    (( retry_ios )) || return 1
    local now
    now=$(date +%s)
    if (( now >= retry_expiry || (profile_expiry > 0 && now >= profile_expiry) )); then
        printf 'Réessai iOS arrêté : le profil a expiré.\n' >> "$summary"
        return 0
    fi
    return 1
}

install_on_iphones() {
    local id reachability name lock_state process_state
    local updated=0 unreachable=0 deferred=0 failed=0 locked=0
    local details="$work/appareil.json" install_log="$work/installation.log"
    local devices="$work/iphones" remaining="$work/suivants"
    printf 'Recherche des iPhone dans Xcode…\n'
    run_ios xcrun devicectl list devices --timeout 30 --json-output "$work/appareils.json" ||
        fail "Impossible d’obtenir la liste des appareils de Xcode."
    coredevice_json liste "$work/appareils.json" > "$devices" ||
        fail "Impossible de lire la liste des appareils de Xcode."

    if (( retry_ios )); then
        # Un iPhone en attente peut avoir disparu de la liste depuis le dernier passage.
        awk -F '\t' 'BEGIN { OFS = FS }
            FILENAME == ARGV[1] { state[$1] = $2; name[$1] = $3; next }
            { print $1, ($1 in state ? state[$1] : "absent"), ($1 in name ? name[$1] : $2) }
        ' "$devices" "$work/a-reessayer" > "$work/iphones-en-attente"
        devices="$work/iphones-en-attente"
    fi
    : > "$remaining"
    while IFS=$'\t' read -r id reachability name; do
        if [[ "$reachability" == non-associe ]]; then
            record_device 'Non joignable' "$name" "$id" ' — associez l’iPhone dans Xcode'
            unreachable=$((unreachable + 1))
            continue
        fi
        rm -f -- "$details"
        if ! run_ios xcrun devicectl device info lockState --device "$id" --timeout 20 --json-output "$details" ||
            ! lock_state=$(coredevice_json verrou "$details"); then
            if [[ "$reachability" == absent ]]; then
                record_device 'Non joignable' "$name" "$id" ' — vérifiez la connexion USB ou Wi-Fi'
                unreachable=$((unreachable + 1))
            else
                record_device 'Reporté' "$name" "$id" ' — état de verrouillage indéterminé'
                deferred=$((deferred + 1))
            fi
            printf '%s\t%s\n' "$id" "$name" >> "$remaining"
            continue
        fi
        if [[ "$lock_state" == verrouille-depuis-demarrage ]]; then
            record_device 'Verrouillé depuis le démarrage' "$name" "$id" " — Déverrouillez l'iPhone une fois depuis son redémarrage"
            locked=$((locked + 1))
            printf '%s\t%s\n' "$id" "$name" >> "$remaining"
            continue
        fi

        if (( agent && ! explicit )); then
            rm -f -- "$details"
            if ! run_ios xcrun devicectl device info processes --device "$id" --timeout 20 --json-output "$details" ||
                ! process_state=$(coredevice_json processus "$details" "${app##*/}" "$app_executable"); then
                if [[ "$lock_state" != verrouille ]]; then
                    record_device 'Reporté' "$name" "$id" ' — impossible de vérifier si le jeu tourne'
                    deferred=$((deferred + 1))
                    printf '%s\t%s\n' "$id" "$name" >> "$remaining"
                    continue
                fi
                process_state=arrete
            fi
            if [[ "$process_state" != arrete ]]; then
                record_device 'Reporté' "$name" "$id" ' — jeu ouvert'
                deferred=$((deferred + 1))
                printf '%s\t%s\n' "$id" "$name" >> "$remaining"
                continue
            fi
        fi

        if retry_profile_expired; then return 1; fi
        printf 'Installation sur %s…\n' "$name"
        if run_ios xcrun devicectl device install app --device "$id" --timeout 120 "$app" | tee "$install_log"; then
            updated=$((updated + 1))
            printf '%s\n' "$id" >> "$work/mis-a-jour"
            if (( launch_app )) &&
                ! run_ios xcrun devicectl device process launch --device "$id" --timeout 30 "$app_bundle"; then
                record_device 'Mis à jour' "$name" "$id" ' — ouverture impossible'
                failed=$((failed + 1))
            else
                record_device 'Mis à jour' "$name" "$id" ''
            fi
        elif coredevice_lock_error "$install_log"; then
            record_device 'Verrouillé — à réessayer' "$name" "$id" " — Déverrouillez l'iPhone ou laissez-le en charge sur le Wi-Fi"
            locked=$((locked + 1))
            printf '%s\t%s\n' "$id" "$name" >> "$remaining"
        else
            record_device 'Installation échouée' "$name" "$id" ''
            failed=$((failed + 1))
            printf '%s\t%s\n' "$id" "$name" >> "$remaining"
        fi
    done < "$devices"

    mv -f -- "$remaining" "$work/a-reessayer" || fail "Impossible d’enregistrer les iPhone en attente."
    if [[ ! -s "$devices" ]]; then
        printf 'Aucun iPhone physique détecté.\n' >> "$summary"
    fi
    printf 'iPhone mis à jour : %d. Non joignables : %d. Reportés : %d. Erreurs : %d. Verrouillés : %d.\n' \
        "$updated" "$unreachable" "$deferred" "$failed" "$locked" >> "$summary"
    (( updated > 0 && unreachable == 0 && deferred == 0 && failed == 0 && locked == 0 ))
}

check_profile() {
    local expires expires_epoch
    if ! run_ios security cms -D -i "$app/embedded.mobileprovision" -o "$work/profil.plist" ||
        ! expires=$(plutil -extract ExpirationDate raw -o - "$work/profil.plist") ||
        ! expires_epoch=$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$expires" '+%s'); then
        printf 'Impossible de vérifier l’expiration du profil iOS.\n' >> "$summary"
        return 1
    fi
    printf 'Expiration du profil iOS : %s (UTC).\n' "$expires" >> "$summary"
    profile_expiry=$expires_epoch
    if (( expires_epoch <= $(date +%s) + 518400 )); then
        printf 'Xcode a fourni un profil qui expire avant le prochain passage de 6 jours. Il faut relancer la signature dès que le profil peut être renouvelé.\n' >> "$summary"
        return 1
    fi
}

schedule_ios_retry() {
    [[ -f "$work/a-reessayer" ]] || return 0
    local report=${1:-1} due=$(( $(date +%s) + 7200 )) expiry=$retry_expiry next=$((retry_attempt + 1))
    if (( profile_expiry > 0 && (expiry == 0 || profile_expiry < expiry) )); then
        expiry=$profile_expiry
    fi
    if [[ ! -s "$work/a-reessayer" ]]; then
        rm -f -- "$retry_file"
    elif (( next > 6 )); then
        if (( report )); then printf 'Réessais iOS terminés après 6 tentatives.\n' >> "$summary"; fi
        rm -f -- "$retry_file"
    elif (( due >= expiry )); then
        if (( report )); then
            printf 'Aucun réessai iOS dans 2 h : le profil aura expiré ou sa date d’expiration est inconnue.\n' >> "$summary"
        fi
        rm -f -- "$retry_file"
    else
        {
            printf '%s %s %s\n' "$due" "$expiry" "$next" &&
            cat "$work/a-reessayer"
        } > "$work/reessai-ios" &&
            mv -f -- "$work/reessai-ios" "$retry_file" || return 1
        if (( report )); then printf 'Réessai iOS prévu dans 2 h (tentative %d/6).\n' "$next" >> "$summary"; fi
    fi
}

clear_updated_ios_retries() {
    [[ -s "$work/mis-a-jour" && -f "$retry_file" ]] || return 0
    awk -F '\t' '
        FILENAME == ARGV[1] { updated[$1] = 1; next }
        FNR == 1 { schedule = $0; next }
        !($1 in updated) { if (!remaining++) print schedule; print }
    ' "$work/mis-a-jour" "$retry_file" > "$work/reessai-ios" || return 1
    if [[ -s "$work/reessai-ios" ]]; then
        mv -f -- "$work/reessai-ios" "$retry_file"
    else
        rm -f -- "$retry_file"
    fi
}

finish_deployment() {
    local status=$? report="$work/rapport"
    trap - EXIT
    set +e
    if (( ios )); then
        if (( agent && ! explicit )); then
            if ! schedule_ios_retry; then
                printf 'Impossible de programmer le réessai iOS.\n' >> "$summary"
                status=1
            fi
        elif ! clear_updated_ios_retries; then
            printf 'Impossible d’actualiser les réessais iOS.\n' >> "$summary"
            status=1
        fi
    fi
    if (( restore_presets )); then
        cp -- "$presets_backup" "$presets" && rm -f -- "$presets_backup" && presets_backup=
    fi
    {
        printf 'Date : %s\nCommit : %s\n' "$(date '+%Y-%m-%d %H:%M:%S %z')" "$commit"
        if [[ -n "$version_marketing" && -n "$version_build" ]]; then
            printf 'Version : %s (build %s)\n' "$version_marketing" "$version_build"
        fi
        if [[ -s "$summary" ]]; then cat "$summary"; fi
        if [[ -n "$presets_backup" && -f "$presets_backup" ]]; then
            printf 'Réglages d’export locaux conservés dans %s\n' "$presets_backup"
        fi
        if (( status == 0 )); then
            printf 'Déploiement terminé.\n'
        else
            printf 'Déploiement incomplet. Étape : %s.\n' "$step"
        fi
        printf 'Code de sortie : %d\n' "$status"
    } > "$report"
    cat "$report"
    if (( ! agent )); then cat "$report" >&9; fi
    local state_tmp
    if state_tmp=$(mktemp "$deploy_log_dir/.deploiement-dernier.XXXXXX"); then
        cat "$report" > "$state_tmp" && mv -f -- "$state_tmp" "$deploy_state"
    fi
    if [[ -n "$token" ]]; then
        mv -f -- "$report" "$deploy_dir/resultat.$token"
    fi
    rm -rf -- "$work"
    exit "$status"
}

[[ -f "$project_dir/project.godot" ]] || fail "Impossible de trouver project.godot."
if (( retry_ios )); then
    [[ -f "$retry_file" ]] || exit 0
    # Éviter de prendre le verrou du déploiement à chaque réveil de l’agent.
    if IFS=' ' read -r retry_due _ < "$retry_file" &&
        [[ "$retry_due" =~ ^[1-9][0-9]{0,11}$ ]] && (( $(date +%s) < retry_due )); then
        exit 0
    fi
else
    prepare_deploy_dirs
fi
lock_deployment "$script_dir/deployer.sh" "$@"
retry_expiry=0
retry_attempt=1
profile_expiry=0
if (( retry_ios )); then
    [[ -f "$retry_file" ]] || exit 0
    if ! IFS=' ' read -r retry_due retry_expiry retry_attempt < "$retry_file" ||
        [[ ! "$retry_due" =~ ^[1-9][0-9]{0,11}$ || ! "$retry_expiry" =~ ^[1-9][0-9]{0,11}$ || ! "$retry_attempt" =~ ^[2-6]$ ]]; then
        rm -f -- "$retry_file"
        fail "Le réessai iOS enregistré est invalide."
    fi
    now=$(date +%s)
    if (( now >= retry_expiry )); then
        rm -f -- "$retry_file"
        exit 0
    fi
    if (( now < retry_due )) || deployment_request attente; then exit 0; fi
    prepare_deploy_dirs
fi
printf 'Journal du déploiement : %s\n' "$deploy_log"
exec 9>&1
exec >> "$deploy_log" 2>&1

work=$(mktemp -d "$deploy_dir/travail.XXXXXX")
summary="$work/appareils.txt"
presets="$project_dir/export_presets.cfg"
presets_backup=
restore_presets=0
step="préparation"
commit=inconnu
version_marketing=
version_build=
token=
explicit=0
trap finish_deployment EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if (( retry_ios )); then
    tail -n +2 "$retry_file" > "$work/a-reessayer"
    # Consommer cette tentative avant la compilation, même si le Mac s’arrête en cours de passage.
    schedule_ios_retry 0 || fail "Impossible d’enregistrer la tentative iOS."
elif (( agent )); then
    token=$(deployment_request prendre)
    if [[ -n "$token" ]]; then
        explicit=1
        server=1
        pull=1
    fi
fi

printf '\n[%s] Début du déploiement.\n' "$(date '+%Y-%m-%d %H:%M:%S %z')"
commit=$(git -C "$project_dir" rev-parse HEAD)
for backup in "$deploy_dir"/export_presets.*; do
    if [[ -f "$backup" ]]; then
        presets_backup=$backup
        fail "Réapplique les réglages d’export sauvegardés avant de relancer le déploiement."
    fi
done
if (( ios || server )); then require_session; fi
if (( ios )); then read_signing_config; fi
godot=$(find_godot)
if (( pull )); then
    step="mise à jour Git"
    printf 'Mise à jour du dépôt…\n'
    update_checkout
    commit=$(git -C "$project_dir" rev-parse HEAD)
fi
if (( server || ios )); then
    step="préparation de la version"
    load_app_version "$project_dir" "$commit" || fail "Impossible de déterminer la version du déploiement."
fi
if (( server )); then
    write_version_build "$project_dir/version_build.json" || fail "Impossible d’écrire la version de la vallée."
fi
if (( server || ! ios )); then
    step="import Godot"
    printf 'Import du projet dans Godot…\n'
    "$godot" --headless --path "$project_dir" --import
fi
if (( server )); then
    step="redémarrage de la vallée"
    if (reinstall_server); then
        printf 'Serveur de la vallée prêt.\n' >> "$summary"
    else
        restart_status=$?
        if [[ -r "$agent_plist" ]] && bootstrap_agent "$agent_plist" 1; then
            printf 'LaunchAgent de la vallée rechargé en secours.\n' >> "$summary"
        else
            printf 'Impossible de recharger le LaunchAgent de la vallée en secours.\n' >> "$summary"
        fi
        exit "$restart_status"
    fi
fi
if (( ios )); then
    step="export iOS"
    printf 'Import et export iOS dans une copie temporaire…\n'
    build_ios
    step="installation iOS"
    result=0
    check_profile || result=1
    if retry_profile_expired; then exit 1; fi
    install_on_iphones || result=1
    exit "$result"
fi
printf 'iOS ignoré.\n' >> "$summary"
