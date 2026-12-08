#!/bin/sh
# Usage: sh test/diagnostics.sh /absolute/path/to/klic
set -eu
cd "$(dirname "$0")/.."
strict="$PWD/tools/klic-strict.sh"
compiler=${1:-klic}
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 2' HUP INT TERM
cp test/deleted-clause.kl1 test/suspended-goal.kl1 test/portable.kl1 "$scratch/"
cd "$scratch"

if "$strict" "$compiler" -o deleted deleted-clause.kl1 > deleted.log 2>&1 ||
   ! grep -E 'Clause deleted: pick/1|Redundant clause' deleted.log; then
    cat deleted.log >&2
    exit 1
fi

"$strict" "$compiler" -o suspended suspended-goal.kl1
if ./suspended </dev/null > suspended.log 2>&1 ||
   ! grep -i 'perpetually suspending goals' suspended.log; then
    cat suspended.log >&2
    exit 1
fi

"$strict" "$compiler" -o portable portable.kl1
./portable
echo "ok   portable semantic smoke test"
