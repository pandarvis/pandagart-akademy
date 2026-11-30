#!/bin/bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$script_dir/commun.sh"
require_session

unload_agent
rm -f -- "$agent_plist"
printf 'Serveur de la vallée désinstallé. Les sauvegardes et le journal ont été conservés.\n'
