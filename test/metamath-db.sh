#!/bin/sh
set -eu
checker=$1
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 2' HUP INT TERM

check() {
    actual=$(printf '%s\n' "$1" | "$checker")
    test "$actual" = "verified($2)"
}

reject() {
    if printf '%s\n' "$1" | "$checker" > "$scratch/out" 2> "$scratch/err"; then
        printf 'FAIL Metamath accepted %s\n' "$1" >&2
        exit 1
    fi
    test ! -s "$scratch/out"
    grep -Fq "$2" "$scratch/err"
}

database='$c wff |- -> ( ) $.
$v p q r $.
wp $f wff p $.
wq $f wff q $.
wr $f wff r $.
ax $a |- p $.
${ $d p q $.
   h1 $e |- p $.
   h2 $e |- ( p -> q ) $.
   mp $a |- q $.
$}
$( This comment contains a keyword $[ which is ignored. $)
${ $d p q $.
   a1 $e |- p $.
   a2 $e |- ( p -> q ) $.
   ordinary $p |- q $= wp wq a1 a2 mp $.
   compressed $p |- q $= ( ordinary ) AB CDE $.
$}
one $p |- p $= ( ax ) AB $.'
check "$database" 3

# A formerly active floating hypothesis may not be used after its scope.
reject '$c wff $. ${ $v x $. fx $f wff x $. $}
  $v x $. gx $f wff x $. bad $p wff x $= fx $.' 'unknown_label'
# An optional hypothesis can appear in a compressed label table.
check '$c wff |- k $. $v x $. fx $f wff x $.
  ${ hx $e wff x $. erase $a |- k $. $}
  th $p |- k $= ( fx erase ) A Z C B $.' 1
reject '$c wff |- $.
    $v x y $. fx $f wff x $. fy $f wff y $.
    ${ $d x y $. pair $a |- x y $. $}
    bad $p |- x y $= fx fy pair $.' 'disjoint_violation'
reject '$c wff |- $.
    $v x y $. fx $f wff x $. fy $f wff y $.
    ${ $d x y $. pair $a |- x y $. $}
    bad $p |- x x $= fx fx pair $.' 'disjoint_violation'
reject '$c wff $. $v x $. fx $f wff x $. th $p wff x $= th $.' 'unknown_label'
reject '$c wff $. $v x $. fx $f wff x $. th $p wff x $= ( nope ) A $.' 'unknown_label'
reject '$c wff $. $v x $. bad $a wff x $.' 'untyped_or_inactive_symbol'
reject '$c wff $. $v x $. fx $f wff x $. gx $f wff x $.' 'invalid_floating_variable'
reject '$c wff $. ${ $v x $. $} $c x $.' 'redeclared_symbol'
reject '$c wff $. ${ f $a wff $. $} f $a wff $.' 'reused_label'
reject '$c wff $. $v x $. $d x x $.' 'invalid_disjoint_variable'
reject '${ $c wff $. $}' 'local_constant'
reject '${' 'unclosed_scope'
reject '$}' 'unexpected_scope_end'
reject '$( missing close' 'unclosed_comment'
reject '$( $( nested $)' 'invalid_comment_delimiter'
reject "\$[ $scratch/missing.mm \$]" 'cannot_open_database'
reject '$[ malformed.mm $.' 'invalid_include'
reject '${ $[ skipped.mm $] $}' 'scoped_include'

reject '$c wff' 'unterminated_statement'
cat > "$scratch/root.mm" <<'MM'
$c wff |- $.
$v p $.
wp $f wff p $.
$[ first.mm $]
$[ second.mm $]
$[ first.mm $]
th $p |- p $= wp ax $.
MM
cat > "$scratch/first.mm" <<'MM'
$[ root.mm $]
$[ second.mm $]
MM
cat > "$scratch/second.mm" <<'MM'
ax $a |- p $.
MM
test "$("$checker" "$scratch/root.mm")" = 'verified(1)'
(
    cd "$scratch"
    test "$("$checker" root.mm)" = 'verified(1)'
    test "$(printf '%s\n' '$c wff |- $. $v p $. wp $f wff p $. $[ second.mm $] th $p |- p $= wp ax $.' | "$checker")" = 'verified(1)'
)
printf 'ok   metamath-includes\n'

# The comment opener and a formal token cross native file input blocks.
awk 'BEGIN {
    for (i=0; i<16383; ++i) printf " "
    printf "$( "
    for (i=0; i<16374; ++i) printf " "
    print " $) $c wff |- $."
    print "$v ph $. wph $f wff ph $. ax $a |- ph $. th $p |- ph $= wph ax $."
}' > "$scratch/blocks.mm"
test "$("$checker" "$scratch/blocks.mm")" = 'verified(1)'
printf 'ok   metamath-input-blocks\n'

fixture=$(dirname "$0")/metamath-upstream/demo0.mm
test "$("$checker" "$fixture")" = 'verified(1)'
corrupt=$(sed 's/a1 mp mp \$\./a1 mp $./' "$fixture")
reject "$corrupt" 'final_stack_size'
printf 'ok   metamath-upstream-demo0\n'
slice=$(dirname "$0")/metamath-upstream/set-a1i.mm
test "$("$checker" "$slice")" = 'verified(1)'
reject "$(sed 's/ABADCABEF/ABADCABDF/' "$slice")" 'essential_mismatch'
printf 'ok   metamath-upstream-set-a1i\n'
printf 'ok   metamath-db\n'

# Pass the pinned set.mm path as a second argument to run the full replay gate.
if [ "$#" -ge 2 ]; then
    python3 - "$2" "$scratch/set-corrupt.mm" <<'PY'
from hashlib import sha256
from pathlib import Path
import sys

database = Path(sys.argv[1]).read_bytes()
expected = "fd6d00168ded9a389b3945f55c697783fdf5d2694735578efa22997df0ce9ea3"
if sha256(database).hexdigest() != expected:
    raise SystemExit("Expected set.mm revision 22572c1dcbf0cdafb706813109f3791d853c9309")
proof = b"idi $p |- ph $=\n      (  ) B $."
if database.count(proof) != 1:
    raise SystemExit("Expected exactly one original idi proof")
Path(sys.argv[2]).write_bytes(database.replace(proof, proof.replace(b" B ", b" A ")))
PY
    test "$("$checker" -h 16m -H 128m "$2")" = 'verified(48595)'
    if "$checker" -h 16m -H 128m "$scratch/set-corrupt.mm" > "$scratch/out" 2> "$scratch/err"; then
        printf 'Corrupted set.mm proof accepted\n' >&2
        exit 1
    fi
    test ! -s "$scratch/out"
    grep -Fq 'at([105,100,105],conclusion_mismatch)' "$scratch/err"
    printf 'ok   metamath-upstream-set-full\n'
fi
