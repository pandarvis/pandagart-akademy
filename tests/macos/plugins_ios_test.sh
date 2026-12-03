#!/bin/bash
# Plugins iOS (tools/macos/plugins-ios.sh) : sources sans en-tête Godot, compilation simulée, activation dans
# la copie d’export et déploiement qui continue sans notifications si la compilation échoue.
# Se lance sur le Mac comme sur un PC (Git Bash) : xcrun et xcodebuild sont simulés.
set -euo pipefail

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
tools="$project_dir/tools/macos"
[[ -d "$project_dir/build" ]] || mkdir "$project_dir/build"
fixture=$(mktemp -d "$project_dir/build/test plugins.XXXXXX")
trap 'rm -rf -- "$fixture"' EXIT

echec() {
    printf 'ÉCHEC — %s\n' "$*" >&2
    exit 1
}

source "$tools/plugins-ios.sh"

# Les plugins n’incluent que le SDK iOS.
for dir in "${ios_plugin_dirs[@]}"; do
    ios_plugin_check_source "$project_dir/ios/plugins/$dir/$dir.mm" || echec "$dir.mm dépend des en-têtes Godot"
    grep -q '^void '"${dir}"'_init() {$' "$project_dir/ios/plugins/$dir/$dir.mm" ||
        echec "$dir.mm ne définit pas ${dir}_init() en C++"
    if grep -v '^[[:space:]]*//' "$project_dir/ios/plugins/$dir/$dir.mm" | grep -q 'extern "C"'; then echec "$dir.mm ne doit pas utiliser extern \"C\""; fi
    [[ $(ios_plugin_name "$project_dir/ios/plugins/$dir/$dir.gdip") == Pandagart* ]] || echec "nom du plugin $dir illisible"
done
grep -q 'UserNotifications.framework' "$project_dir/ios/plugins/pandagart_notifications/pandagart_notifications.gdip" ||
    echec "le .gdip des notifications doit lier UserNotifications.framework"
[[ ! -e "$project_dir/ios/plugins/pandagart_energie/pandagart_energie.h" ]] || echec "l’ancien en-tête GDCLASS doit disparaître"
printf '#include "core/config/engine.h"\n' > "$fixture/godot.mm"
if ios_plugin_check_source "$fixture/godot.mm"; then echec "une source qui inclut core/ doit être refusée"; fi
[[ $(ios_plugin_symbol pandagart_notifications_init) == __Z28pandagart_notifications_initv ]] || echec "symbole C++ attendu"
[[ $(ios_plugin_symbol pandagart_partage_deinit) == __Z24pandagart_partage_deinitv ]] || echec "symbole C++ du partage attendu"

# Feuille de partage : plugin compilé, UIKit lié, demande lue dans Documents/partage, clé Photos dans le préréglage.
[[ " ${ios_plugin_dirs[*]} " == *' pandagart_partage '* ]] || echec "le plugin de partage doit être compilé"
[[ $(ios_plugin_name "$project_dir/ios/plugins/pandagart_partage/pandagart_partage.gdip") == PandagartPartage ]] ||
    echec "nom du plugin de partage"
grep -q 'UIKit.framework' "$project_dir/ios/plugins/pandagart_partage/pandagart_partage.gdip" ||
    echec "le .gdip du partage doit lier UIKit.framework"
for mot in UIActivityViewController demande.json partage-resultat.json pret.json '@"partage"' NSTimer; do
    grep -q -- "$mot" "$project_dir/ios/plugins/pandagart_partage/pandagart_partage.mm" || echec "pandagart_partage.mm : $mot attendu"
done
ios_plugin_photo_usage "$project_dir/export_presets.cfg" || echec "NSPhotoLibraryAddUsageDescription manque dans le préréglage iOS"
grep -q 'Pandagart enregistre les photos de votre cité dans Photos.' "$project_dir/export_presets.cfg" || echec "texte de la clé Photos"
grep -v 'NSPhotoLibraryAddUsageDescription' "$project_dir/export_presets.cfg" > "$fixture/sans-photos.cfg"
if ios_plugin_photo_usage "$fixture/sans-photos.cfg"; then echec "un préréglage sans la clé Photos doit être refusé"; fi

# Simulation : les étapes sont annoncées, rien n’est compilé.
sortie=$(bash "$tools/plugins-ios.sh" --simulation)
[[ "$sortie" == *'pandagart_notifications.mm'* && "$sortie" == *'xcodebuild -create-xcframework'* &&
   "$sortie" == *'sans notifications'* ]] || echec "simulation des plugins : $sortie"
sortie=$(HOME="$fixture/maison" bash "$tools/deployer.sh" --simulation --sans-serveur --sans-git)
[[ "$sortie" == *'pandagart_notifications.mm'* && "$sortie" == *'plugins/<Nom>=true'* ]] ||
    echec "deployer.sh --simulation doit annoncer les plugins : $sortie"
[[ ! -e "$fixture/maison" ]] || echec "la simulation ne doit rien écrire"

# Activation dans le préréglage iOS de la copie seulement, sans doublon.
cp "$project_dir/export_presets.cfg" "$fixture/export_presets.cfg"
ios_plugin_enable "$fixture/export_presets.cfg" PandagartNotifications
ios_plugin_enable "$fixture/export_presets.cfg" PandagartNotifications
[[ $(grep -c '^plugins/PandagartNotifications=true$' "$fixture/export_presets.cfg") == 1 ]] || echec "plugin activé une seule fois"
awk '/^\[preset\.[0-9]+\.options\]$/ { section = $0 } /^plugins\/PandagartNotifications=true$/ { print section }' \
    "$fixture/export_presets.cfg" | grep -qx '\[preset.2.options\]' || echec "le plugin doit être activé dans le préréglage iOS"
cmp -s <(grep -v '^plugins/' "$fixture/export_presets.cfg") <(tr -d '\r' < "$project_dir/export_presets.cfg") ||
    echec "le reste du préréglage ne doit pas changer"

# Compilation simulée : xcrun et xcodebuild produisent des fichiers vides et les symboles attendus.
xcrun() {
    printf 'xcrun %s\n' "$*" >> "$fixture/commandes"
    while [[ "$1" == --sdk ]]; do shift 2; done
    case "$1" in
        --show-sdk-path) printf '/SDK/iPhoneOS.sdk\n' ;;
        clang++)
            [[ "${CLANG_ECHEC:-0}" == 0 ]] || { printf 'error: compilation\n' >&2; return 1; }
            while [[ "$1" != -o ]]; do shift; done
            touch "$2" ;;
        libtool) touch "$4" ;;
        nm) printf '0000 T __Z28pandagart_notifications_initv\n0000 T __Z30pandagart_notifications_deinitv\n'
            printf '0000 T __Z22pandagart_energie_initv\n0000 T __Z24pandagart_energie_deinitv\n'
            printf '0000 T __Z22pandagart_partage_initv\n0000 T __Z24pandagart_partage_deinitv\n' ;;
        *) return 1 ;;
    esac
}
xcodebuild() {
    printf 'xcodebuild %s\n' "$*" >> "$fixture/commandes"
    [[ "$1" == -create-xcframework ]] || return 1
    mkdir -p "$5/ios-arm64"
    touch "$5/Info.plist"
}
export -f xcrun xcodebuild

copie="$fixture/copie"
mkdir -p "$copie/ios/plugins"
cp -R "$project_dir/ios/plugins/pandagart_notifications" "$project_dir/ios/plugins/pandagart_energie" \
    "$project_dir/ios/plugins/pandagart_partage" "$copie/ios/plugins/"
cp "$project_dir/export_presets.cfg" "$copie/export_presets.cfg"
: > "$fixture/resume"
ios_plugins_prepare "$copie" "$fixture/travail" "$copie/export_presets.cfg" "$fixture/resume" > /dev/null
grep -q 'Plugin iOS PandagartNotifications compilé et activé.' "$fixture/resume" || echec "notifications compilées : $(cat "$fixture/resume")"
grep -q 'Plugin iOS PandagartEnergie compilé et activé.' "$fixture/resume" || echec "énergie compilée"
[[ -f "$copie/ios/plugins/pandagart_notifications/pandagart_notifications.xcframework/Info.plist" ]] || echec "xcframework absent"
grep -qx 'plugins/PandagartNotifications=true' "$copie/export_presets.cfg" || echec "notifications non activées"
grep -qx 'plugins/PandagartEnergie=true' "$copie/export_presets.cfg" || echec "énergie non activée"
grep -q 'Plugin iOS PandagartPartage compilé et activé.' "$fixture/resume" || echec "partage compilé"
grep -qx 'plugins/PandagartPartage=true' "$copie/export_presets.cfg" || echec "partage non activé"
[[ -d "$copie/ios/plugins/pandagart_partage/pandagart_partage.xcframework/ios-arm64" ]] || echec "xcframework du partage absent"
grep -q 'clang++ -x objective-c++ .*-fobjc-arc .*-arch arm64 .*pandagart_notifications.mm' "$fixture/commandes" ||
    echec "commande de compilation : $(cat "$fixture/commandes")"
grep -q 'xcodebuild -create-xcframework -library .*libpandagart_notifications.a' "$fixture/commandes" || echec "xcframework non créé"
[[ ! -e "$project_dir/ios/plugins/pandagart_notifications/pandagart_notifications.xcframework" ]] ||
    echec "le dépôt ne doit pas recevoir le xcframework"

# Échec de compilation : pas de plugin activé, le résumé le signale, la fonction n’échoue pas.
rm -rf "$copie/ios/plugins/"*/*.xcframework
cp "$project_dir/export_presets.cfg" "$copie/export_presets.cfg"
: > "$fixture/resume"
CLANG_ECHEC=1 ios_plugins_prepare "$copie" "$fixture/travail2" "$copie/export_presets.cfg" "$fixture/resume" > /dev/null 2>&1 ||
    echec "un plugin non compilé ne doit pas arrêter le déploiement"
grep -q 'PandagartNotifications non compilé : l’app part SANS notifications' "$fixture/resume" || echec "échec non signalé"
grep -q 'PandagartPartage non compilé : le mode photo garde la capture d’écran' "$fixture/resume" || echec "échec du partage non signalé"
if grep -q '^plugins/' "$copie/export_presets.cfg"; then echec "aucun plugin ne doit être activé après un échec"; fi
[[ ! -e "$copie/ios/plugins/pandagart_notifications/pandagart_notifications.xcframework" ]] || echec "xcframework partiel laissé"

# Copie sans sources (ancien dépôt) : ignoré sans erreur.
: > "$fixture/resume"
mkdir -p "$fixture/vide"
ios_plugins_prepare "$fixture/vide" "$fixture/travail3" "$copie/export_presets.cfg" "$fixture/resume" > /dev/null
grep -q 'absent de la copie' "$fixture/resume" || echec "plugin absent non signalé"

printf 'Tests des plugins iOS réussis.\n'
