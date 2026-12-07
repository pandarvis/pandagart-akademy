#!/bin/bash
# Plugins iOS de Pandagart (ios/plugins/*) : compilation sur le Mac mini, sans aucun en-tête Godot.
#
# Chaque plugin est un seul fichier Objective-C++ qui n’inclut que le SDK iOS. Il est compilé avec
# xcrun clang++ (arm64, iphoneos), archivé avec libtool, puis emballé avec xcodebuild -create-xcframework
# à côté de son .gdip. deployer.sh le fait dans la copie d’export et y active le plugin
# (plugins/<Nom>=true dans le préréglage iOS) : la configuration locale du dépôt n’est pas modifiée.
#
# Utilisation directe :
#   bash tools/macos/plugins-ios.sh --simulation   affiche les étapes sans rien compiler ;
#   bash tools/macos/plugins-ios.sh --verifier     compile chaque plugin dans un dossier temporaire et
#                                                  vérifie sources, symboles, xcframework et la clé
#                                                  NSPhotoLibraryAddUsageDescription (docs/ios.md).

# Plugins compilés avant l’export : dossier de ios/plugins et nom déclaré dans le .gdip.
ios_plugin_dirs=(pandagart_notifications pandagart_energie pandagart_partage)
ios_plugin_min_version=${PANDAGART_IOS_MIN:-14.0}

# Nom du plugin (name="…") dans un .gdip.
ios_plugin_name() {
    awk -F '"' '/^name="[^"]+"/ { print $2; exit }' "$1"
}

# Symbole C++ attendu (mangling Itanium, préfixe « _ » de Mach-O) pour une fonction « void nom() ».
ios_plugin_symbol() {
    printf '__Z%d%sv\n' "${#1}" "$1"
}

# La source ne doit dépendre d’aucun en-tête du moteur (piège de l’ancien plugin PandagartEnergie).
ios_plugin_check_source() {
    local source=$1
    [[ -f "$source" ]] || return 1
    if grep -Eq '^[[:space:]]*#[[:space:]]*(include|import)[[:space:]]*["<](core|servers|scene|platform|drivers|main|modules)/' "$source" ||
        grep -Eq 'GDCLASS|ClassDB|Engine::get_singleton|godot_cpp' "$source"; then
        return 1
    fi
}

# Compile ios/plugins/<dossier> en <dossier>.xcframework dans ce même dossier.
# Arguments : dossier du plugin, dossier de travail. Sortie : messages pour le journal.
ios_plugin_build() {
    local plugin_dir=$1 work_dir=$2 base sdk object library framework init deinit
    base=${plugin_dir##*/}
    framework="$plugin_dir/$base.xcframework"
    ios_plugin_check_source "$plugin_dir/$base.mm" || {
        printf 'Source %s.mm absente ou dépendante des en-têtes Godot.\n' "$base"
        return 1
    }
    mkdir -p "$work_dir/$base" || return 1
    object="$work_dir/$base/$base.o"
    library="$work_dir/$base/lib$base.a"
    sdk=$(xcrun --sdk iphoneos --show-sdk-path) || return 1
    xcrun --sdk iphoneos clang++ -x objective-c++ -std=c++17 -fobjc-arc -O2 -Wall \
        -arch arm64 -isysroot "$sdk" "-miphoneos-version-min=$ios_plugin_min_version" \
        -c "$plugin_dir/$base.mm" -o "$object" || return 1
    xcrun --sdk iphoneos libtool -static -o "$library" "$object" || return 1
    init=$(awk -F '"' '/^initialization="/ { print $2; exit }' "$plugin_dir/$base.gdip")
    deinit=$(awk -F '"' '/^deinitialization="/ { print $2; exit }' "$plugin_dir/$base.gdip")
    if [[ -n "$init" ]] && ! xcrun --sdk iphoneos nm -g "$library" | grep -q " T $(ios_plugin_symbol "$init")\$"; then
        printf 'Le symbole %s() manque dans lib%s.a.\n' "$init" "$base"
        return 1
    fi
    if [[ -n "$deinit" ]] && ! xcrun --sdk iphoneos nm -g "$library" | grep -q " T $(ios_plugin_symbol "$deinit")\$"; then
        printf 'Le symbole %s() manque dans lib%s.a.\n' "$deinit" "$base"
        return 1
    fi
    rm -rf -- "$framework"
    xcodebuild -create-xcframework -library "$library" -output "$framework" || return 1
    [[ -f "$framework/Info.plist" ]]
}

# Active plugins/<Nom>=true dans les options du préréglage iOS (le fichier est réécrit sur place).
ios_plugin_enable() {
    local presets=$1 name=$2 temporary
    temporary=$(mktemp "$presets.XXXXXX") || return 1
    if IOS_PLUGIN="$name" awk '
        { sub(/\r$/, "") }
        /^\[preset\.[0-9]+\]$/ { preset = $0; sub(/\]$/, "", preset) }
        /^platform="iOS"$/ { ios = preset ".options]" }
        /^\[/ { in_ios = (ios != "" && $0 == ios) }
        in_ios && index($0, "plugins/" ENVIRON["IOS_PLUGIN"] "=") == 1 { next }
        { print }
        in_ios && $0 == ios { print "plugins/" ENVIRON["IOS_PLUGIN"] "=true"; found = 1 }
        END { if (!found) exit 1 }
    ' "$presets" > "$temporary"; then
        mv -f -- "$temporary" "$presets"
    else
        rm -f -- "$temporary"
        return 1
    fi
}

# Compile et active chaque plugin de la copie d’export. N’échoue jamais : un plugin non compilé est
# simplement laissé de côté, et une ligne du résumé le signale.
# Arguments : copie du projet, dossier de travail, préréglages de la copie, fichier résumé.
ios_plugins_prepare() {
    local project=$1 work_dir=$2 presets=$3 summary_file=$4 dir name built=0
    for dir in "${ios_plugin_dirs[@]}"; do
        local plugin_dir="$project/ios/plugins/$dir"
        if [[ ! -f "$plugin_dir/$dir.gdip" ]]; then
            printf 'Plugin iOS %s absent de la copie : ignoré.\n' "$dir" >> "$summary_file"
            continue
        fi
        name=$(ios_plugin_name "$plugin_dir/$dir.gdip")
        printf 'Compilation du plugin iOS %s…\n' "$name"
        if ios_plugin_build "$plugin_dir" "$work_dir" && ios_plugin_enable "$presets" "$name"; then
            printf 'Plugin iOS %s compilé et activé.\n' "$name" >> "$summary_file"
            built=$((built + 1))
        else
            rm -rf -- "$plugin_dir/$dir.xcframework"
            case "$dir" in
                pandagart_notifications)
                    printf 'Plugin iOS %s non compilé : l’app part SANS notifications (voir le journal).\n' "$name" >> "$summary_file" ;;
                pandagart_partage)
                    printf 'Plugin iOS %s non compilé : le mode photo garde la capture d’écran, sans feuille de partage (voir le journal).\n' "$name" >> "$summary_file" ;;
                *)
                    printf 'Plugin iOS %s non compilé : l’app part sans lui (voir le journal).\n' "$name" >> "$summary_file" ;;
            esac
        fi
    done
    return 0
}

ios_plugins_simulation() {
    local dir
    for dir in "${ios_plugin_dirs[@]}"; do
        printf 'Compiler ios/plugins/%s/%s.mm (xcrun clang++ arm64 iphoneos, iOS %s+, sans en-tête Godot), libtool, puis xcodebuild -create-xcframework.\n' \
            "$dir" "$dir" "$ios_plugin_min_version"
    done
    printf 'Activer chaque plugin compilé dans le préréglage iOS de la copie d’export (plugins/<Nom>=true) ; si la compilation échoue, exporter sans lui et le signaler dans le résumé (sans notifications).\n'
}

# Un fichier JSON d’exemple doit rester lisible par NSJSONSerialization (plutil sur le Mac).
ios_plugin_json_readable() {
    plutil -convert json -o /dev/null -- "$1" 2>/dev/null || plutil -lint "$1" >/dev/null 2>&1
}

# Vérification sur le Mac, hors déploiement : rien n’est écrit dans le dépôt.
ios_plugins_verify() {
    local project=$1 scratch dir name status=0 sample
    command -v xcrun >/dev/null && command -v xcodebuild >/dev/null || {
        printf 'xcrun et xcodebuild sont nécessaires : lance ce script sur le Mac mini avec Xcode installé.\n' >&2
        return 1
    }
    scratch=$(mktemp -d "${TMPDIR:-/tmp}/pandagart-plugins.XXXXXX") || return 1
    for dir in "${ios_plugin_dirs[@]}"; do
        mkdir -p "$scratch/plugins/$dir"
        cp "$project/ios/plugins/$dir/$dir.mm" "$project/ios/plugins/$dir/$dir.gdip" "$scratch/plugins/$dir/"
        name=$(ios_plugin_name "$scratch/plugins/$dir/$dir.gdip")
        if ! ios_plugin_check_source "$scratch/plugins/$dir/$dir.mm"; then
            printf 'ÉCHEC — %s : la source inclut des en-têtes Godot.\n' "$name"
            status=1
            continue
        fi
        if ios_plugin_build "$scratch/plugins/$dir" "$scratch/travail" && [[ -d "$scratch/plugins/$dir/$dir.xcframework/ios-arm64" ]]; then
            printf 'OK — %s : compilé (arm64 iphoneos), symboles init/deinit présents, %s.xcframework créé.\n' "$name" "$dir"
        else
            printf 'ÉCHEC — %s : compilation impossible ou xcframework sans tranche ios-arm64 (messages ci-dessus).\n' "$name"
            status=1
        fi
    done
    # Les fichiers écrits par le jeu doivent rester des JSON lisibles par NSJSONSerialization.
    sample="$scratch/notifications.json"
    printf '{"format":1,"actives":true,"demander_autorisation":true,"notifications":[{"id":"pandagart.chantier.futaie.2","date":%s,"titre":"Le Camp de bûcherons passe au niveau 2","texte":"L’amélioration est achevée."}]}\n' \
        "$(( $(date +%s) + 3600 ))" > "$sample"
    if ios_plugin_json_readable "$sample"; then
        printf 'OK — exemple de notifications.json lisible.\n'
    else
        printf 'ÉCHEC — exemple de notifications.json illisible.\n'
        status=1
    fi
    sample="$scratch/demande.json"
    printf '{"format":1,"identifiant":"photo-%s-1","chemin":"Pandagart-2026-12-03T18-30-00-1.png"}\n' "$(date +%s)" > "$sample"
    if ios_plugin_json_readable "$sample"; then
        printf 'OK — exemple de demande.json (partage de photo) lisible.\n'
    else
        printf 'ÉCHEC — exemple de demande.json (partage de photo) illisible.\n'
        status=1
    fi
    # Enregistrer l’image dans Photos depuis la feuille de partage exige cette clé dans Info.plist.
    if ios_plugin_photo_usage "$project/export_presets.cfg"; then
        printf 'OK — NSPhotoLibraryAddUsageDescription dans le préréglage iOS (Enregistrer l’image).\n'
    else
        printf 'ÉCHEC — NSPhotoLibraryAddUsageDescription manque dans le préréglage iOS : « Enregistrer l’image » fermerait l’app.\n'
        status=1
    fi
    rm -rf -- "$scratch"
    if (( status == 0 )); then
        printf 'Plugins iOS vérifiés. Le prochain déploiement les compilera et les activera.\n'
    fi
    return "$status"
}

# Le préréglage iOS ajoute NSPhotoLibraryAddUsageDescription (avec son texte) à Info.plist.
ios_plugin_photo_usage() {
    awk '
        { sub(/\r$/, "") }
        /^\[preset\.[0-9]+\]$/ { preset = $0; sub(/\]$/, "", preset) }
        /^platform="iOS"$/ { ios = preset ".options]" }
        /^\[/ { in_ios = (ios != "" && $0 == ios) }
        in_ios && /^application\/additional_plist_content=/ {
            key = index($0, "<key>NSPhotoLibraryAddUsageDescription</key>")
            if (key > 0 && substr($0, key + 44) ~ /^[^<]*<string>[^<]+<\/string>/) found = 1
        }
        END { exit !found }
    ' "$1"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    set -uo pipefail
    plugins_script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
    plugins_project_dir=$(cd -- "$plugins_script_dir/../.." && pwd -P)
    case "${1:-}" in
        --simulation) ios_plugins_simulation ;;
        --verifier) ios_plugins_verify "$plugins_project_dir"; exit $? ;;
        *)
            printf 'Utilisation : bash tools/macos/plugins-ios.sh --simulation | --verifier\n'
            [[ "${1:-}" == --aide || "${1:-}" == -h || "${1:-}" == --help ]] ;;
    esac
fi
