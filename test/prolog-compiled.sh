#!/bin/sh
# Usage: sh test/prolog-compiled.sh /path/to/klic /path/to/prologc /path/to/prolog
set -eu
cd "$(dirname "$0")/.."
root=$PWD
compiler=$1
prologc=$2
interpreter=$3
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 2' HUP INT TERM

cp src/term.kl1 src/subst.kl1 src/datalog.kl1 src/prolog.kl1 \
   src/prolog_db.kl1 src/prolog_table.kl1 src/chr.kl1 src/chr_logic.kl1 src/plmain.kl1 "$scratch/"
cd "$scratch"
"$prologc" < "$root/test/prolog-static.pl" > prolog_static.kl1
# Ensure this fixture exercises both routes in the generated executable.
grep -q '^m[0-9].* :- true |' prolog_static.kl1
grep -q 'cl(.*a(!)' prolog_static.kl1
"$root/tools/klic-strict.sh" "$compiler" -o compiled term.kl1 subst.kl1 datalog.kl1 \
    prolog.kl1 prolog_db.kl1 prolog_table.kl1 chr.kl1 chr_logic.kl1 prolog_static.kl1 plmain.kl1

cat "$root/test/prolog-static.pl" "$root/test/prolog-static-queries.pl" > reference.in
"$interpreter" < reference.in > reference.out
./compiled < "$root/test/prolog-static-queries.pl" > compiled.out
diff -u reference.out compiled.out
if printf '%s\n' 'p(a).' ':- dynamic(p/1).' | "$prologc" > rejected.kl1 2> rejected.err; then
    printf 'FAIL prologc accepted a directive\n' >&2
    exit 1
fi
test ! -s rejected.kl1
grep -q 'prologc: expected static clauses' rejected.err
printf 'ok   prolog-compiled\n'
