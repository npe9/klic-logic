#!/bin/sh
# Check translated assertions from the pinned upstream revision against both
# KL1 backends. If an upstream binary and checkout are supplied, run those
# exact revision files as an additional check.
set -eu
cd "$(dirname "$0")/.."
runner=$1
upstream_binary=${2:-}
upstream_root=${3:-}
revision=363d42005136c20c9782e9b52664703c0c265d19
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 2' HUP INT TERM
for fixture in test/egg-upstream/*.in; do
    name=$(basename "$fixture" .in)
    result=$("$runner" < "$fixture")
    if [ "$result" != pass ]; then
        printf '%s: %s\n' "$name" "$result" >&2
        exit 1
    fi
    printf 'ok   egg-upstream-%s\n' "$name"
    if [ -n "$upstream_binary" ] && [ -n "$upstream_root" ]; then
        case "$name" in
            birewrite) path=tests/web-demo/birewrite.egg ;;
            before-proofs) path=tests/before-proofs.egg ;;
        esac
        git -C "$upstream_root" show "$revision:$path" > "$scratch/program.egg"
        "$upstream_binary" "$scratch/program.egg" > "$scratch/upstream.out"
        printf 'ok   egg-upstream-live-%s\n' "$name"
    fi
done
