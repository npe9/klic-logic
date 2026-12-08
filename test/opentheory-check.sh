#!/bin/sh
set -eu
checker=$1
fixture=$(dirname "$0")/opentheory/reflexivity.art
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 2' HUP INT TERM

test "$("$checker" < "$fixture")" = verified_article
sed 's/^refl$/assume/' "$fixture" > "$scratch/corrupt.art"
if "$checker" < "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Corrupted reflexivity proof accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'at(56,invalid_article_instruction)' "$scratch/err"

# A theorem cannot be imported from an untrusted axiom instruction.
sed 's/^refl$/axiom/' "$fixture" > "$scratch/corrupt.art"
if "$checker" < "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Untrusted axiom accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'at(11,invalid_article_instruction)' "$scratch/err"

# Store, retrieve and consume a proof without rebuilding it.
awk '{print} /^refl$/ {print "7\ndef\npop\n7\nref\npop\n7\nremove"}' "$fixture" > "$scratch/dictionary.art"
test "$("$checker" < "$scratch/dictionary.art")" = verified_article
awk '{print} /^remove$/ {print "7\nref"}' "$scratch/dictionary.art" > "$scratch/corrupt.art"
if "$checker" < "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Removed dictionary entry accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'at(21,invalid_article_instruction)' "$scratch/err"
# Split a nonempty list, leaving its tail above its head.
awk '{print} /^refl$/ {print "nil\ncons\nhdTl\npop"}' "$fixture" > "$scratch/list.art"
test "$("$checker" < "$scratch/list.art")" = verified_article
printf 'ok   opentheory-check\n'
