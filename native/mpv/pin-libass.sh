#!/bin/bash
# Points pins.json at the given libass commit for this build.
set -euo pipefail
pins="$(dirname "$0")/pins.json"
[[ "${1:-}" =~ ^[0-9a-f]{40}$ ]] || { echo "Not a full commit: ${1:-}" >&2; exit 1; }
updated="$(jq --arg commit "$1" '.libass_commit = $commit' "$pins")"
printf '%s\n' "$updated" > "$pins"
