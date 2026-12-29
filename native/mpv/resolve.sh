#!/bin/bash
# Prints the libass commit to build and the next free release tag, as key=value lines.
set -euo pipefail
pins="$(dirname "$0")/pins.json"
ref="${1:-}"
repository="$(jq -er .libass_repository "$pins")"

if [[ -z "$ref" ]]; then
    commit="$(jq -er .libass_commit "$pins")"
elif [[ "$ref" =~ ^[0-9a-f]{40}$ ]]; then
    commit="$ref"
else
    # For an annotated tag, the last line (^{}) is the commit it points to.
    commit="$(git ls-remote "$repository" "refs/heads/$ref" "refs/tags/$ref" "refs/tags/$ref^{}" | tail -n 1 | cut -f 1)"
    [[ -n "$commit" ]] || { echo "No branch or tag '$ref' in $repository" >&2; exit 1; }
fi

prefix=native-mpv-0.2.2-
last="$(git ls-remote --tags --refs origin "refs/tags/$prefix*" | sed -nE "s|.*refs/tags/$prefix([0-9]+)\$|\1|p" | sort -n | tail -n 1)"
echo "libass_commit=$commit"
echo "release_tag=$prefix$((${last:-0} + 1))"
