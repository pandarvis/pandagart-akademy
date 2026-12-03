#!/bin/bash
# Utilisable avec Git Bash avant un export Windows, ou chargé par deployer.sh.

# Afficher config/version de project.godot (numéro de release, sans le build).
read_marketing_version() {
    local version
    version=$(awk '
        { sub(/\r$/, "") }
        /^\[/ { in_app = ($0 == "[application]") }
        in_app && /^config\/version="[0-9]+\.[0-9]+\.[0-9]+"$/ { split($0, parts, "\""); print parts[2] }
    ' "$1/project.godot") || return 1
    if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        printf 'Version manquante ou invalide dans project.godot.\n' >&2
        return 1
    fi
    printf '%s\n' "$version"
}

load_app_version() {
    local project=$1 commit=$2
    version_marketing=$(read_marketing_version "$project") || return 1
    version_build=$(git -C "$project" rev-list --count "$commit") || return 1
    version_commit=$(git -C "$project" rev-parse --short "$commit") || return 1
    version_date=$(date -u '+%Y-%m-%dT%H:%M:%SZ') || return 1
}

write_version_build() {
    local target=$1 temporary
    temporary=$(mktemp "$target.tmp.XXXXXX") || return 1
    if printf '{"build":%s,"commit":"%s","date":"%s"}\n' \
        "$version_build" "$version_commit" "$version_date" > "$temporary" &&
        mv -f -- "$temporary" "$target"; then
        return 0
    fi
    rm -f -- "$temporary"
    return 1
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    set -euo pipefail
    project_dir=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
    commit=$(git -C "$project_dir" rev-parse HEAD)
    load_app_version "$project_dir" "$commit"
    write_version_build "$project_dir/version_build.json"
    printf 'Version %s (build %s) · commit %s\n' "$version_marketing" "$version_build" "$version_commit"
fi
