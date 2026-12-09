#!/bin/bash

source "$script_dir/commun.sh"

deploy_label=com.pandagart.deploiement
deploy_service="$launch_domain/$deploy_label"
deploy_plist="$agents_dir/$deploy_label.plist"
retry_label="$deploy_label.reessai-ios"
retry_service="$launch_domain/$retry_label"
retry_plist="$agents_dir/$retry_label.plist"
deploy_dir="$HOME/Library/Application Support/Pandagart/deploiement"
retry_file="$deploy_dir/reessai-ios"
deploy_pending="$deploy_dir/demande"
deploy_lock="$deploy_dir/verrou"
deploy_log_dir="$HOME/Library/Logs/Pandagart"
deploy_log="$deploy_log_dir/deploiement.log"
deploy_state="$deploy_log_dir/deploiement-dernier.txt"
# Version du jeu (config/version) de la dernière app iOS signée avec succès.
deploy_signed_version="$deploy_log_dir/version-ios-signee.txt"
# Date (secondes) du dernier passage automatique iOS réussi, ou du chargement du LaunchAgent :
# point de départ du calendrier de 6 jours. Les déploiements manuels ne la modifient pas.
deploy_auto_pass="$deploy_dir/passage-automatique-ios"

prepare_deploy_dirs() {
    umask 077
    mkdir -p "$deploy_dir" "$deploy_log_dir"
    touch "$deploy_log"
}

lock_deployment() {
    [[ "${PANDAGART_VERROU_DEPLOIEMENT:-}" == 1 ]] && return
    export PANDAGART_VERROU_DEPLOIEMENT=1
    # Le verrou est libéré à la fin du processus, même après un redémarrage du Mac.
    exec perl -MFcntl=:flock,F_SETFD -e '
        open my $lock, ">>", shift @ARGV or die "Impossible de créer le verrou de déploiement.\n";
        flock($lock, LOCK_EX | LOCK_NB) or die "Un autre déploiement est en cours.\n";
        fcntl($lock, F_SETFD, 0) or die "Impossible de transmettre le verrou de déploiement.\n";
        exec @ARGV or die "Impossible de lancer le script de déploiement.\n";
    ' "$deploy_lock" /bin/bash "$@"
}

deployment_request() {
    # L’agent et les commandes SSH se partagent une seule demande, avec une date limite.
    perl -MFcntl=:flock -e '
        use strict;
        use warnings;
        my ($path, $action, $token, $deadline) = @ARGV;
        open my $lock, ">>", "$path.verrou" or die "Impossible d’ouvrir le verrou des demandes.\n";
        flock($lock, LOCK_EX) or die "Impossible de verrouiller les demandes.\n";
        my $pending;
        if (open my $input, "<", $path) {
            my $line = <$input> // "";
            close $input;
            if ($line =~ /\A([a-zA-Z0-9]+) ([0-9]+)\s*\z/ && $2 > time) {
                $pending = $1;
            }
            if (!defined($pending) || $action eq "prendre") {
                unlink $path or die "Impossible d’effacer la demande.\n";
            }
        }
        if ($action eq "deposer") {
            exit 1 if defined($pending);
            open my $output, ">", $path or die "Impossible d’écrire la demande.\n";
            print {$output} "$token $deadline\n";
            close $output or die "Impossible d’enregistrer la demande.\n";
        } elsif ($action eq "prendre") {
            print "$pending\n" if defined($pending);
        } elsif ($action eq "attente") {
            exit !defined($pending);
        }
    ' "$deploy_pending" "$@"
}

deployment_running() {
    launchctl print "$deploy_service" 2>/dev/null | awk '
        $1 == "pid" && $2 == "=" && $3 ~ /^[1-9][0-9]*$/ { running = 1 }
        END { exit !running }
    '
}

require_deployment_idle() {
    if deployment_running || deployment_request attente; then
        fail "Un déploiement est en cours ou en attente."
    fi
}

# Retirer uniquement les métadonnées Godot locales à l’emplacement d’un fichier entrant.
pull_deployment() {
    local target path file parent tracked pathspec metadata_prefix=literal candidates=()
    GIT_TERMINAL_PROMPT=0 git -C "$project_dir" fetch || return 1
    target=$(git -C "$project_dir" rev-parse --verify '@{upstream}^{commit}') || return 1
    if ! git -C "$project_dir" merge-base --is-ancestor HEAD "$target"; then
        git -C "$project_dir" merge-base --is-ancestor "$target" HEAD && return 0
        fail "Le dépôt a divergé de sa branche distante. La mise à jour exige une avance rapide."
    fi
    # Git peut écraser des fichiers ignorés lors d’une avance rapide.
    git -C "$project_dir" diff --quiet HEAD "$target" -- ':(top,icase,literal)assets/audio/musique-privee' ||
        fail "Impossible de mettre à jour le dépôt sans protéger le dossier de musique privée."
    if [[ $(git -C "$project_dir" config --type=bool --get core.ignorecase) == true ]]; then
        metadata_prefix=icase,literal
    fi
    git -C "$project_dir" diff --no-renames --name-only -z --diff-filter=A HEAD "$target" > "$work/fichiers-entrants" || return 1
    while IFS= read -r -d '' path; do
        file="$project_dir/$path"
        [[ -e "$file" || -L "$file" ]] || continue
        pathspec=":($metadata_prefix)$path"
        tracked=$(git -C "$project_dir" ls-files -- "$pathspec") || return 1
        [[ -z "$tracked" ]] || continue
        parent=$(cd -- "$(dirname -- "$file")" && pwd -P) || return 1
        [[ "$parent" == "$(dirname -- "$file")" && -f "$file" && ! -L "$file" && -f "${file%.*}" ]] ||
            fail "Fichier local en conflit avec le dépôt : $path"
        case "$path" in
            *.import)
                grep -Eq '^\[remap\]'$'\r?$' "$file" && grep -Eq '^source_file="res://' "$file" ||
                    fail "Fichier local en conflit avec le dépôt : $path" ;;
            *.uid)
                [[ $(cat -- "$file") =~ ^uid://[a-z0-9]+$ ]] || fail "Fichier local en conflit avec le dépôt : $path" ;;
            *) fail "Fichier local en conflit avec le dépôt : $path" ;;
        esac
        candidates+=("$path")
    done < "$work/fichiers-entrants"
    # Bash 3.2 traite un tableau vide comme une variable absente sous set -u.
    for path in ${candidates[@]+"${candidates[@]}"}; do
        printf 'Métadonnée Godot locale mise de côté : %s\n' "$path"
        mkdir -p -- "$(dirname -- "$work/metadonnees/$path")" || return 1
        staged_godot+=("$path")
        mv -- "$project_dir/$path" "$work/metadonnees/$path" || return 1
    done
    # Intégrer exactement le commit examiné, même si la branche distante avance entre-temps.
    GIT_TERMINAL_PROMPT=0 git -C "$project_dir" pull --ff-only . "$target" || return 1
    staged_godot=()
}

restore_godot_metadata() {
    local path backup status=0
    for path in ${staged_godot[@]+"${staged_godot[@]}"}; do
        backup="$work/metadonnees/$path"
        [[ -f "$backup" ]] || continue
        if [[ -e "$project_dir/$path" || -L "$project_dir/$path" ]] || ! mv -- "$backup" "$project_dir/$path"; then
            status=1
        fi
    done
    return "$status"
}

# Dernier passage automatique iOS réussi (secondes), rien s’il est inconnu.
read_auto_pass() {
    local value=
    if [[ -r "$deploy_auto_pass" ]]; then
        IFS= read -r value < "$deploy_auto_pass" || true
    fi
    if [[ "$value" =~ ^[1-9][0-9]{0,11}$ ]]; then printf '%s\n' "$value"; fi
    return 0
}

# Mémoriser la date d’un passage automatique iOS (ou du chargement du LaunchAgent).
write_auto_pass() {
    local temporary
    temporary=$(mktemp "$deploy_dir/.passage-automatique-ios.XXXXXX") || return 1
    if printf '%s\n' "$1" > "$temporary" && mv -f -- "$temporary" "$deploy_auto_pass"; then
        return 0
    fi
    rm -f -- "$temporary"
    return 1
}

# Intervalle (secondes) du LaunchAgent de déploiement installé, rien s’il est illisible.
read_deploy_interval() {
    [[ -r "$deploy_plist" ]] || return 0
    plutil -extract StartInterval raw -o - "$deploy_plist" 2>/dev/null || true
}
