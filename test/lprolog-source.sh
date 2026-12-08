#!/bin/sh
set -eu
checker=$1
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 2' HUP INT TERM

cat > "$scratch/example.mod" <<'MOD'
/* A small source module with recursive clauses and scoped assumptions. */
module example.
kind item type.
type pick item -> o.

pick a.
pick b.
walk nil.
walk (X::Xs) :- pick X, walk Xs.
MOD

check() {
    test "$(printf '%s\n' "$1" | "$checker" "$module")" = "$2"
}

module=$scratch/example.mod
check 'pick X, X = b.' 'yes([at(0,rigid(b,[]))])'
check 'walk (a::b::nil).' 'yes([])'
check 'pi c\ (pick c => pick c).' 'yes([])'
check 'sigma X\ (pi c\ X = c).' 'no'
check '(x\ F x) = (x\ s x).' 'yes([at(0,lam(rigid(s,[bound(0,[])])))])'

if printf '%s\n' 'pick (F a).' | "$checker" "$module" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Unsupported nonpattern application accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq nonpattern_application "$scratch/err"

cat > "$scratch/root.mod" <<'MOD'
module root.
accumulate left, right.
pick local.
MOD
cat > "$scratch/left.mod" <<'MOD'
module left.
accumulate shared.
pick left.
MOD
cat > "$scratch/right.mod" <<'MOD'
module right.
accumulate shared.
pick right.
MOD
printf '%s\n' 'module shared.' 'pick shared.' > "$scratch/shared.mod"
module=$scratch/root.mod
check 'pick X.' 'yes([at(0,rigid(shared,[]))])'
check 'pick right.' 'yes([])'
printf '%s\n' 'module shared.' 'accumulate root.' > "$scratch/shared.mod"
if printf 'pick X.\n' | "$checker" "$module" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Accumulation cycle accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'accumulation_cycle(root)' "$scratch/err"
printf '%s\n' 'module wrong.' 'pick shared.' > "$scratch/shared.mod"
if printf 'pick X.\n' | "$checker" "$module" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Incorrect module name accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'module_name_mismatch(shared,wrong)' "$scratch/err"

if [ "$#" -ge 2 ]; then
    module=$2
    python3 - "$module" <<'PY'
from hashlib import sha256
from pathlib import Path
import sys

expected = "2212a0b8c94c6dea45b42a77b11bb1b1e33e799906b29aadca627da65f0eb979"
if sha256(Path(sys.argv[1]).read_bytes()).hexdigest() != expected:
    raise SystemExit("Expected the pinned Teyjus tr_recognizer.mod")
PY
    check 'tl_rec (fix F\ (abs X\ (abs Y\ (app (app F X) Y)))).' 'yes([])'
    check 'tl_rec (fix F\ (abs X\ (abs Y\ (cond X (app (app F X) Y) Y)))).' 'yes([])'
    check 'tl_rec (fix F\ (abs X\ (abs Y\ (app (app g (app (app F X) Y)) X)))).' 'no'
    upstream=$(dirname "$module")
    python3 - "$upstream" <<'PYHASH'
from hashlib import sha256
from pathlib import Path
import sys

expected = {
    "tr1_test.mod": "72a6c53a85996ac679d1bfea62a41414f56c89fd9fa394107a350a35a8291b95",
    "terms.mod": "c4d2dae0f55ff18ba081653e9f72576d43dadf389c311ffdadc5c59c7a7d34e6",
}
for name, digest in expected.items():
    if sha256((Path(sys.argv[1]) / name).read_bytes()).hexdigest() != digest:
        raise SystemExit(f"Expected the pinned Teyjus {name}")
PYHASH
    module=$upstream/tr1_test.mod
    check 'test 1.' 'yes([])'
    check 'test 2.' 'yes([])'
    check 'test 3.' 'no'
    printf 'ok   lprolog-upstream-tail-recursion\n'
fi
printf 'ok   lprolog-source\n'
