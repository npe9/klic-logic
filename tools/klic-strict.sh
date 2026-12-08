#!/bin/sh
# Run klic; fail the build if it deleted a clause it judged redundant, or hit
# any KL1 compile error.  In a prover kernel a silently dropped clause is a
# soundness bug: KL1 clause order is not guaranteed, and `otherwise.' is the
# only way to say "specific before general".
# Usage: klic-strict.sh /path/to/klic klic-args...
klic=$1; shift
log=$(mktemp) || exit 1
trap 'rm -f "$log"' EXIT
trap 'exit 2' HUP INT TERM
"$klic" "$@" >"$log" 2>&1; rc=$?
# C-compiler noise from the 1990s runtime headers is expected; KL1-level messages are not.
if grep -E "Clause deleted|Redundant clause|Unrecognized|translation failed|Illegal|Syntax error" "$log" >&2; then
  echo "klic-strict: KL1 diagnostics above are treated as errors" >&2; exit 1
fi
if [ "$rc" -ne 0 ]; then cat "$log" >&2; exit "$rc"; fi
