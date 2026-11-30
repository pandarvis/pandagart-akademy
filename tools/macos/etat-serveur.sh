#!/bin/bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/commun.sh"
require_session

status=0
if pid=$(server_pid); then
    printf 'Serveur de la vallée en cours d’exécution (PID %s).\n' "$pid"
else
    printf 'Serveur de la vallée arrêté ou en cours de démarrage.\n'
    status=1
fi
show_address
show_log
exit "$status"
