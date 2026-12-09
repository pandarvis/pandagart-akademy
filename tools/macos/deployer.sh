#!/bin/bash
set -euo pipefail
set +x

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/deploiement-commun.sh"
source "$script_dir/appareils-ios.sh"
source "$script_dir/profil-ios.sh"
source "$script_dir/plugins-ios.sh"
source "$script_dir/liaison-ios.sh"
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

# Calendrier réel des passages automatiques : le prochain passage suit le dernier passage
# automatique réussi (mémorisé dans $deploy_auto_pass) de l’intervalle du LaunchAgent.
# Seul le passage automatique prévu repart de son propre lancement ($1).
load_ios_schedule() {
    local started=$1
    ios_auto_last=$(read_auto_pass)
    # Une date dans le futur (horloge corrigée) est ignorée.
    if [[ -n "$ios_auto_last" ]] && (( ios_auto_last > started )); then ios_auto_last=; fi
    ios_interval=$(ios_profile_interval "$(read_deploy_interval)")
    ios_scheduled_pass=0
    if (( agent && ! explicit && ! retry_ios )) &&
        ios_profile_is_scheduled_pass "$started" "$ios_auto_last" "$ios_interval"; then
        ios_scheduled_pass=1
        ios_auto_last=$started
    fi
    ios_next_pass=$(ios_profile_next_pass "$started" "$ios_auto_last" "$ios_interval")
}

# D’où vient la date du prochain passage automatique, pour le résumé.
ios_schedule_origin() {
    local interval
    if (( ios_interval % 86400 == 0 )); then
        interval="$((ios_interval / 86400)) jours"
    else
        interval="$ios_interval s"
    fi
    if (( ios_scheduled_pass )); then
        printf '%s après ce passage automatique' "$interval"
    elif [[ -n "$ios_auto_last" ]]; then
        printf 'calendrier de %s depuis le dernier passage automatique réussi du %s (UTC)' \
            "$interval" "$(ios_utc_date "$ios_auto_last")"
    else
        printf '%s après maintenant, faute de dernier passage automatique connu' "$interval"
    fi
}

if (( simulation )); then
    printf 'Simulation du déploiement de %s\n' "$project_dir"
    if (( pull )); then
        printf 'Mettre de côté export_presets.cfg, vérifier les métadonnées Godot entrantes, lancer git pull --ff-only et réappliquer les réglages locaux.\n'
    fi
    printf 'Préparer le numéro de build et importer le projet avec Godot en mode headless.\n'
    if (( server )); then
        printf 'Réinstaller le serveur avec les codes existants et attendre « vallée prête ».\n'
    fi
    if (( ios )); then
        printf 'Lire la configuration Apple locale et préparer une copie pour l’export iOS.\n'
        ios_plugins_simulation
        printf 'Exporter build/ios/Pandagart.xcodeproj.\n'
        simulation_version=$(read_marketing_version "$project_dir") || simulation_version=inconnue
        simulation_signed=
        if [[ -r "$deploy_signed_version" ]]; then
            IFS= read -r simulation_signed < "$deploy_signed_version" || true
        fi
        printf 'Version du jeu : %s. Dernière version signée : %s.\n' \
            "$simulation_version" "${simulation_signed:-aucune}"
        if [[ "$simulation_version" != "$simulation_signed" ]]; then
            printf 'Profil de signature : neuf, car la version a changé.\n'
        else
            printf 'Profil de signature : neuf seulement si le profil actuel manque ou expire avant le prochain passage automatique + 12 h.\n'
        fi
        simulation_now=$(date +%s)
        explicit=0
        load_ios_schedule "$simulation_now"
        printf 'Prochain passage automatique : %s (UTC), %s.\n' \
            "$(ios_utc_date "$ios_next_pass")" "$(ios_schedule_origin)"
        printf 'Pour un profil neuf, déplacer les profils du bundle dans %s (5 gardés).\n' "$ios_profile_archive"
        printf 'Si Xcode ne peut pas créer le profil neuf, remettre les profils en place et signer avec le profil actuel s’il reste valable au moins 24 h ; sinon, ne mettre à jour aucun iPhone.\n'
        printf 'Signer l’app avec xcodebuild en Debug, puis lire l’expiration du profil utilisé.\n'
        printf 'Installer l’app sur chaque iPhone physique joignable.\n'
        printf 'Relier chaque iPhone installé à sa cité d’après son UDID (SIEGE_<UDID>=1 ou 2 dans %s) : déposer %s (adresse du Mac, port, siège, code relu dans le LaunchAgent) dans les documents de l’app.\n' \
            "$deploy_config" "$ios_link_destination"
        if [[ -r "$deploy_config" ]] && (read_local_config) 2>/dev/null; then
            read_local_config
            if [[ -n "$conf_seats" ]]; then
                while read -r simulation_udid simulation_seat; do
                    [[ -n "$simulation_udid" ]] || continue
                    printf 'Liaison prévue : iPhone %s → Cité %s.\n' "$simulation_udid" "$simulation_seat"
                done <<< "$conf_seats"
            else
                printf 'Aucun iPhone relié dans la configuration : ajoutez une ligne SIEGE_<UDID> par iPhone.\n'
            fi
        fi
        if (( agent )); then
            printf 'Préserver les parties ouvertes et réessayer les iPhone en attente après 2 h, avant l’expiration du profil.\n'
        fi
        if (( launch_app )); then printf 'Ouvrir l’app sur les iPhone mis à jour.\n'; fi
    fi
    printf 'Écrire le journal et le résumé du déploiement.\n'
    exit 0
fi

read_signing_config() {
    [[ -r "$deploy_config" ]] || fail "Crée le fichier $deploy_config comme indiqué dans docs/ios.md."
    # Même fichier pour la liaison des iPhone (SIEGE_<UDID>) et les noms des capitales.
    read_local_config "$deploy_config"
    team_id=$conf_team_id
    bundle_id=$conf_bundle_id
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

    pull_deployment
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

# Identifiant de bundle du préréglage iOS préparé pour l’export.
read_ios_bundle() {
    awk '
        { sub(/\r$/, "") }
        /^\[preset\.[0-9]+\]$/ { preset = $0; sub(/\]$/, "", preset) }
        /^platform="iOS"$/ { ios = preset ".options]" }
        /^\[/ { in_ios = (ios != "" && $0 == ios) }
        in_ios && /^application\/bundle_identifier="[^"]+"$/ { split($0, parts, "\""); print parts[2]; exit }
    ' "$1"
}

# Avant la signature : demander un profil neuf à chaque nouvelle version du jeu, si le profil
# existant expire avant le prochain passage automatique + 12 h, ou s’il n’y en a pas.
# Le prochain passage suit le calendrier réel du LaunchAgent (load_ios_schedule), pas « maintenant
# + 6 jours » : un déploiement manuel peu après un passage automatique garde le profil.
# Les profils du bundle sont alors déplacés dans l’archive pour que Xcode en crée un neuf.
prepare_ios_profile() {
    local presets_file=$1 profiles="$work/profils-existants" signed= reason count now
    signing_bundle=${bundle_id:-$(read_ios_bundle "$presets_file")}
    [[ -n "$signing_bundle" ]] || fail "Impossible de lire l’identifiant de bundle du préréglage iOS."
    if [[ -r "$deploy_signed_version" ]]; then
        IFS= read -r signed < "$deploy_signed_version" || true
    fi
    ios_profiles_for_bundle "$team_id" "$signing_bundle" "$work/profil-existant.plist" > "$profiles" ||
        fail "Impossible de lire les profils de provisionnement iOS."
    if [[ -s "$profiles" ]]; then
        # Xcode réutilise le profil valide qui expire le plus tard.
        IFS=$'\t' read -r current_profile_expiry current_profile_date < <(awk -F '\t' '
            $1 > best { best = $1; date = $2 }
            END { print best + 0 "\t" date }
        ' "$profiles")
    fi
    now=$(date +%s)
    load_ios_schedule "$run_started"
    next_pass_label="prochain passage automatique du $(ios_utc_date "$ios_next_pass") (UTC)"
    printf 'Calendrier iOS : %s, %s.\n' "$next_pass_label" "$(ios_schedule_origin)" >> "$summary"
    if ! profile_reason=$(ios_profile_needed "$version_marketing" "$signed" "$current_profile_expiry" "$now" \
        "$ios_auto_last" "$ios_interval"); then
        printf 'Profil iOS conservé : version %s déjà signée, profil valable jusqu’au %s (UTC), après le %s + 12 h.\n' \
            "$version_marketing" "$current_profile_date" "$next_pass_label" >> "$summary"
        return 0
    fi
    case "$profile_reason" in
        version)
            printf 'Profil iOS neuf demandé : nouvelle version %s (dernière signée : %s).\n' \
                "$version_marketing" "${signed:-aucune}" >> "$summary" ;;
        expiration)
            printf 'Profil iOS neuf demandé : le profil actuel expire le %s (UTC), avant le %s + 12 h.\n' \
                "$current_profile_date" "$next_pass_label" >> "$summary" ;;
        *)
            if [[ -s "$profiles" ]]; then
                printf 'Profil iOS neuf demandé : expiration du profil actuel illisible.\n' >> "$summary"
            else
                printf 'Profil iOS neuf demandé : aucun profil existant pour %s.\n' "$signing_bundle" >> "$summary"
            fi ;;
    esac
    [[ -s "$profiles" ]] || return 0
    if ! ios_profiles_archive "$profiles" "$profile_moves"; then
        restore_ios_profiles
        fail "Impossible de déplacer l’ancien profil iOS dans $ios_profile_archive."
    fi
    count=$(wc -l < "$profile_moves")
    printf 'Ancien profil iOS déplacé dans %s (%d fichier(s)).\n' "$ios_profile_archive" "$count" >> "$summary"
}

# Remettre en place les profils déplacés si la signature n’a pas abouti.
restore_ios_profiles() {
    [[ -s "$profile_moves" ]] || return 0
    if ios_profiles_restore "$profile_moves"; then
        printf 'Ancien profil iOS remis en place.\n' >> "$summary"
    else
        printf 'Impossible de remettre en place tous les anciens profils iOS. Ils restent dans %s.\n' \
            "$ios_profile_archive" >> "$summary"
    fi
    : > "$profile_moves"
}

# Après une signature réussie : garder les profils archivés, mémoriser la version signée et,
# pour le passage automatique prévu, le départ du calendrier suivant.
# Après un repli sur le profil actuel, la version n’est pas mémorisée : le prochain
# déploiement redemandera le profil neuf de cette version.
commit_ios_profile() {
    local temporary
    : > "$profile_moves"
    ios_profiles_prune_archive ||
        printf 'Impossible de limiter l’archive des profils iOS à %d fichiers.\n' "$ios_profile_archive_keep" >> "$summary"
    if (( ios_scheduled_pass )) && ! write_auto_pass "$ios_auto_last"; then
        printf 'Impossible de mémoriser la date de ce passage automatique.\n' >> "$summary"
    fi
    if (( ios_fallback )); then
        if [[ "$profile_reason" != expiration ]]; then
            printf 'Version %s non mémorisée comme signée : le prochain déploiement redemandera un profil neuf.\n' \
                "$version_marketing" >> "$summary"
        fi
        return 0
    fi
    if temporary=$(mktemp "$deploy_log_dir/.version-ios-signee.XXXXXX") &&
        printf '%s\n' "$version_marketing" > "$temporary" &&
        mv -f -- "$temporary" "$deploy_signed_version"; then
        return 0
    fi
    rm -f -- "${temporary:-}"
    printf 'Impossible de mémoriser la version signée : le prochain passage redemandera un profil neuf.\n' >> "$summary"
}

# Compiler et signer avec Xcode. $1 = 1 : Xcode peut créer un profil avec le compte Apple ;
# $1 = 0 : repli, Xcode signe avec les profils déjà présents sur le Mac, sans le compte.
sign_ios_app() {
    local updates=
    if (( $1 )); then
        updates=-allowProvisioningUpdates
    else
        printf 'Nouvel essai de signature iOS avec le profil actuel…\n'
    fi
    run_ios xcodebuild -quiet -project "$xcode_project" -scheme Pandagart -configuration Debug \
        -destination 'generic/platform=iOS' -derivedDataPath "$products" \
        ${updates:+"$updates"} "DEVELOPMENT_TEAM=$team_id" CODE_SIGN_STYLE=Automatic \
        PROVISIONING_PROFILE_SPECIFIER= PROVISIONING_PROFILE= build
}

build_ios() {
    local ios_project="$work/projet" xcode_project products
    local private_theme=assets/audio/musique-privee/theme.ogg
    mkdir -p "$ios_project/build/ios"
    # Copier les fichiers suivis, avec leur contenu local, dans un dossier hors Git.
    git -C "$project_dir" ls-files -z |
        tar -C "$project_dir" -cf - --null -T - | tar -C "$ios_project" -xf -
    if [[ -f "$project_dir/$private_theme" ]]; then
        # Godot régénère l’import depuis la piste déposée sur le Mac.
        mkdir -p -- "$ios_project/${private_theme%/*}"
        cp -- "$project_dir/$private_theme" "$ios_project/$private_theme"
    fi
    write_ios_settings "$presets" "$team_id" "$bundle_id" "$version_marketing" "$version_build" \
        > "$ios_project/export_presets.cfg" ||
        fail "Impossible de préparer le préréglage iOS."
    write_version_build "$ios_project/version_build.json" || fail "Impossible d’écrire la version de l’app iOS."
    # Notifications, économie d’énergie et partage de photo : plugins natifs compilés ici, activés dans la copie seulement.
    step="plugins iOS"
    ios_plugins_prepare "$ios_project" "$work/plugins-ios" "$ios_project/export_presets.cfg" "$summary"
    step="export iOS"
    run_ios "$godot" --headless --path "$ios_project" --import
    xcode_project="$ios_project/build/ios/Pandagart.xcodeproj"
    run_ios "$godot" --headless --path "$ios_project" --export-debug iOS "$xcode_project"
    [[ -f "$xcode_project/project.pbxproj" ]] || fail "Godot n’a pas produit le projet Xcode iOS."

    step="signature iOS"
    prepare_ios_profile "$ios_project/export_presets.cfg"
    printf 'Compilation et signature iOS avec Xcode…\n'
    products="$work/xcode"
    if ! ios_profile_sign sign_ios_app "$profile_moves" "$current_profile_expiry" "$(date +%s)"; then
        case "$ios_sign_outcome" in
            remise-impossible)
                printf 'Échec de la signature iOS avec un profil neuf. Aucun iPhone n’a été mis à jour.\n' >> "$summary"
                printf 'Impossible de remettre en place tous les anciens profils iOS. Ils restent dans %s.\n' \
                    "$ios_profile_archive" >> "$summary" ;;
            sans-profil-valable)
                printf 'Ancien profil iOS remis en place.\n' >> "$summary"
                printf 'Échec de la signature iOS avec un profil neuf, et aucun profil actuel valable au moins 24 h (compte Apple inaccessible : ouvrez Xcode sur le Mac). Aucun iPhone n’a été mis à jour.\n' \
                    >> "$summary" ;;
            repli-echec)
                printf 'Ancien profil iOS remis en place.\n' >> "$summary"
                printf 'Échec de la signature iOS avec un profil neuf, puis avec le profil actuel. Aucun iPhone n’a été mis à jour.\n' \
                    >> "$summary" ;;
            *)
                printf 'Échec de la compilation ou de la signature iOS. Aucun iPhone n’a été mis à jour.\n' >> "$summary" ;;
        esac
        fail "Xcode n’a pas pu compiler ou signer l’app iOS. Consulte le journal $deploy_log."
    fi
    if [[ "$ios_sign_outcome" == repli ]]; then
        ios_fallback=1
        printf 'Ancien profil iOS remis en place.\n' >> "$summary"
        printf 'Profil neuf impossible (compte Apple inaccessible : ouvrez Xcode sur le Mac). Profil actuel utilisé jusqu’au %s (UTC).\n' \
            "$current_profile_date" >> "$summary"
    fi
    app="$products/Build/Products/Debug-iphoneos/Pandagart.app"
    [[ -d "$app" && -f "$app/Info.plist" ]] || fail "Xcode n’a pas produit l’app iOS."
    app_bundle=$(plutil -extract CFBundleIdentifier raw -o - "$app/Info.plist")
    app_executable=$(plutil -extract CFBundleExecutable raw -o - "$app/Info.plist")
    [[ -n "$app_bundle" && -n "$app_executable" ]] || fail "Impossible d’identifier l’app compilée."
    [[ $(plutil -extract CFBundleShortVersionString raw -o - "$app/Info.plist") == "$version_marketing" &&
       $(plutil -extract CFBundleVersion raw -o - "$app/Info.plist") == "$version_build" ]] ||
        fail "L’app iOS signée ne porte pas la version $version_marketing (build $version_build)."
    commit_ios_profile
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
    local id reachability name udid lock_state process_state link_result
    local updated=0 unreachable=0 deferred=0 failed=0 locked=0 linked=0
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
            FILENAME == ARGV[1] { state[$1] = $2; name[$1] = $3; udid[$1] = $4; next }
            { print $1, ($1 in state ? state[$1] : "absent"), ($1 in name ? name[$1] : $2), ($1 in udid ? udid[$1] : $3) }
        ' "$devices" "$work/a-reessayer" > "$work/iphones-en-attente"
        devices="$work/iphones-en-attente"
    fi
    : > "$remaining"
    while IFS=$'\t' read -r id reachability name udid; do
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
            printf '%s\t%s\t%s\n' "$id" "$name" "$udid" >> "$remaining"
            continue
        fi
        if [[ "$lock_state" == verrouille-depuis-demarrage ]]; then
            record_device 'Verrouillé depuis le démarrage' "$name" "$id" " — Déverrouillez l'iPhone une fois depuis son redémarrage"
            locked=$((locked + 1))
            printf '%s\t%s\t%s\n' "$id" "$name" "$udid" >> "$remaining"
            continue
        fi

        if (( agent && ! explicit )); then
            rm -f -- "$details"
            if ! run_ios xcrun devicectl device info processes --device "$id" --timeout 20 --json-output "$details" ||
                ! process_state=$(coredevice_json processus "$details" "${app##*/}" "$app_executable"); then
                if [[ "$lock_state" != verrouille ]]; then
                    record_device 'Reporté' "$name" "$id" ' — impossible de vérifier si le jeu tourne'
                    deferred=$((deferred + 1))
                    printf '%s\t%s\t%s\n' "$id" "$name" "$udid" >> "$remaining"
                    continue
                fi
                process_state=arrete
            fi
            if [[ "$process_state" != arrete ]]; then
                record_device 'Reporté' "$name" "$id" ' — jeu ouvert'
                deferred=$((deferred + 1))
                printf '%s\t%s\t%s\n' "$id" "$name" "$udid" >> "$remaining"
                continue
            fi
        fi

        if retry_profile_expired; then return 1; fi
        printf 'Installation sur %s…\n' "$name"
        if run_ios xcrun devicectl device install app --device "$id" --timeout 120 "$app" | tee "$install_log"; then
            updated=$((updated + 1))
            printf '%s\n' "$id" >> "$work/mis-a-jour"
            # Un seul monde : l’iPhone reçoit sa liaison (siège de son UDID) avant d’être ouvert.
            if link_result=$(ios_link_device "$id" "$udid" "$app_bundle" "$work" 2>>"$deploy_log"); then
                linked=$((linked + 1))
            elif [[ "$link_result" != non\ relié* ]]; then
                failed=$((failed + 1))
            fi
            record_device 'Liaison' "$name" "$id" " — $link_result"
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
            printf '%s\t%s\t%s\n' "$id" "$name" "$udid" >> "$remaining"
        else
            record_device 'Installation échouée' "$name" "$id" ''
            failed=$((failed + 1))
            printf '%s\t%s\t%s\n' "$id" "$name" "$udid" >> "$remaining"
        fi
    done < "$devices"

    mv -f -- "$remaining" "$work/a-reessayer" || fail "Impossible d’enregistrer les iPhone en attente."
    if [[ ! -s "$devices" ]]; then
        printf 'Aucun iPhone physique détecté.\n' >> "$summary"
    fi
    printf 'iPhone mis à jour : %d. Non joignables : %d. Reportés : %d. Erreurs : %d. Verrouillés : %d.\n' \
        "$updated" "$unreachable" "$deferred" "$failed" "$locked" >> "$summary"
    printf 'iPhone reliés à leur cité : %d.\n' "$linked" >> "$summary"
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
    if (( ios_fallback )); then
        # Repli sur le profil actuel : l’installation compte, même si le profil n’atteint pas le passage suivant.
        if ! ios_profile_fallback_ok "$expires_epoch" "$(date +%s)"; then
            printf 'Le profil utilisé en repli expire dans moins de 24 h.\n' >> "$summary"
            return 1
        fi
        if (( expires_epoch <= ios_next_pass + ios_profile_margin )); then
            printf 'Ce profil expire avant le %s + 12 h : ouvrez Xcode sur le Mac, puis relancez le déploiement pour obtenir un profil neuf.\n' \
                "$next_pass_label" >> "$summary"
        fi
        return 0
    fi
    if (( expires_epoch <= ios_next_pass + ios_profile_margin )); then
        printf 'Xcode a fourni un profil qui expire avant le %s + 12 h de marge. Il faut relancer la signature dès que le profil peut être renouvelé.\n' \
            "$next_pass_label" >> "$summary"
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
    local status=$? report="$work/rapport" keep_work=0
    trap - EXIT
    set +e
    # Une interruption entre le déplacement du profil et la fin de la signature le remet en place.
    restore_ios_profiles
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
    if ! restore_godot_metadata; then
        printf 'Métadonnées Godot locales à récupérer dans %s/metadonnees.\n' "$work" >> "$summary"
        keep_work=1
        status=1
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
    if (( ! keep_work )); then rm -rf -- "$work"; fi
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
profile_moves="$work/profils-deplaces"
signing_bundle=
presets="$project_dir/export_presets.cfg"
presets_backup=
restore_presets=0
staged_godot=()
step="préparation"
commit=inconnu
version_marketing=
version_build=
token=
explicit=0
# Profil iOS actuel, calendrier des passages automatiques et repli (voir prepare_ios_profile).
current_profile_expiry=0
current_profile_date=
profile_reason=
ios_fallback=0
ios_sign_outcome=
ios_auto_last=
ios_interval=$ios_profile_cycle
ios_scheduled_pass=0
ios_next_pass=0
next_pass_label=
run_started=$(date +%s)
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
