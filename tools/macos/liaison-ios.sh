#!/bin/bash

# Un seul monde : chaque iPhone est lié à sa cité de la vallée, une fois pour toutes, à
# l’installation. La correspondance UDID → siège vit dans la configuration locale du Mac
# (SIEGE_<UDID>=1|2 dans ~/.config/pandagart/deploiement.conf, lue par read_local_config).
# Après l’installation, le déploiement dépose dans les documents de l’app un petit fichier de
# liaison (adresse du serveur, port, siège, code) que le jeu lit au lancement
# (scripts/valley_link.gd). Le code vient du LaunchAgent de la vallée : il n’est jamais écrit
# dans le dépôt ni dans le journal.
#
# À sourcer après commun.sh et read_local_config.

ios_link_file=liaison-vallee.cfg
ios_link_destination="Documents/$ios_link_file"

# Protéger une valeur pour une chaîne du format ConfigFile de Godot (\ et ").
ios_link_quote() {
    printf '%s' "$1" | perl -pe 's/(["\\])/\\$1/g'
}

# Adresse du serveur donnée aux iPhone : VALLEE_ADRESSE, sinon l’adresse IP locale du Mac.
ios_link_address() {
    if [[ -n "${conf_address:-}" ]]; then
        printf '%s' "$conf_address"
    else
        local_address
    fi
}

# Écrire le fichier de liaison $1 pour le siège $2. Échoue sans code ou sans adresse.
ios_link_write() {
    local file=$1 seat=$2 code address
    code=$(read_server_code "$seat") || return 1
    [[ -n "$code" ]] || return 1
    address=$(ios_link_address)
    [[ -n "$address" ]] || return 2
    (
        umask 077
        {
            printf '[liaison]\n\n'
            printf 'address="%s"\n' "$(ios_link_quote "$address")"
            printf 'port=%s\n' "$port"
            printf 'seat=%s\n' "$seat"
            printf 'code="%s"\n' "$(ios_link_quote "$code")"
        } > "$file"
    )
}

# Relier un iPhone : $1 identifiant CoreDevice, $2 UDID, $3 identifiant de bundle, $4 dossier de travail.
# Affiche le résultat en une ligne ; code de retour 0 relié, 1 échec, 3 iPhone non configuré.
ios_link_device() {
    local id=$1 udid=$2 bundle=$3 work_dir=$4 seat file status=0
    seat=$(seat_for_udid "$udid")
    if [[ -z "$seat" ]]; then
        printf 'non relié — ajoutez SIEGE_%s=1 ou 2 dans %s\n' "${udid:-UDID}" "$deploy_config"
        return 3
    fi
    file="$work_dir/$ios_link_file"
    if ! ios_link_write "$file" "$seat"; then
        rm -f -- "$file"
        printf 'liaison impossible — code de la Cité %s ou adresse du Mac introuvable (installez le serveur)\n' "$seat"
        return 1
    fi
    # Certaines versions de devicectl demandent l’utilisateur du conteneur : nouvel essai avec mobile.
    if ! xcrun devicectl device copy to --device "$id" --timeout 30 \
            --domain-type appDataContainer --domain-identifier "$bundle" \
            --source "$file" --destination "$ios_link_destination" >&2 &&
        ! xcrun devicectl device copy to --device "$id" --timeout 30 --user mobile \
            --domain-type appDataContainer --domain-identifier "$bundle" \
            --source "$file" --destination "$ios_link_destination" >&2; then
        status=1
    fi
    rm -f -- "$file"
    if (( status )); then
        printf 'liaison échouée — dépôt du fichier impossible dans l’app\n'
        return 1
    fi
    printf 'relié à la Cité %s\n' "$seat"
}
