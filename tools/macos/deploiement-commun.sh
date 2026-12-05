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
deploy_config="$HOME/.config/pandagart/deploiement.conf"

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
