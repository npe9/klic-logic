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
# Equivalent decimal spellings address the same entry, even beyond machine range.
awk '{print} /^refl$/ {
    print "\"old\"\n000\ndef\npop\n-0\ndef\npop\n0\nref\npop\n-000\nremove"
    print "-000123456789012345678901234567890\ndef\npop\n-123456789012345678901234567890\nremove"
}' "$fixture" > "$scratch/keys.art"
test "$("$checker" < "$scratch/keys.art")" = verified_article
# Split a nonempty list, leaving its tail above its head.
awk '{print} /^refl$/ {print "nil\ncons\nhdTl\npop"}' "$fixture" > "$scratch/list.art"
test "$("$checker" < "$scratch/list.art")" = verified_article
abstraction=$(dirname "$fixture")/abstraction.art
test "$("$checker" < "$abstraction")" = verified_article
# Change the body of the last abstraction to refer to the inner binder.
awk '/^"c"$/ && ++c == 2 {$0 = "\"d\""} {print}' "$abstraction" > "$scratch/corrupt.art"
if "$checker" < "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Changed bound variable accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq "at($(awk '/^thm$/ {print NR}' "$abstraction"),invalid_article_instruction)" "$scratch/err"
substitution=$(dirname "$fixture")/substitution.art
test "$("$checker" < "$substitution")" = verified_article
# Substitute a polymorphic term for a boolean variable.
awk '/^"y"$/ && ++n == 1 {print; getline; getline; print "\"A\"\nvarType"; next} {print}' "$substitution" > "$scratch/corrupt.art"
if "$checker" < "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Ill-typed substitution accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq "at($(awk '/^subst$/ {print NR}' "$scratch/corrupt.art"),invalid_article_instruction)" "$scratch/err"
# An unrelated operator name cannot stand in for the primitive arrow.
sed 's/^"->"$/"fun"/' "$fixture" > "$scratch/corrupt.art"
if "$checker" < "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Unregistered function type operator accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'at(34,invalid_article_instruction)' "$scratch/err"
definition=$(dirname "$fixture")/bool-def.art
test "$("$checker" < "$definition")" = verified_article
# A later definition cannot reuse a name already registered in the article.
sed 's/^"Data.Bool.F"$/"Data.Bool.T"/' "$definition" > "$scratch/corrupt.art"
if "$checker" < "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Duplicate constant definition accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq "at(148,invalid_article_instruction)" "$scratch/err"
# The equality constant is reserved against redefinition.
sed 's/^"Data.Bool.T"$/"="/' "$definition" > "$scratch/corrupt.art"
if "$checker" < "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Definition of primitive equality accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq "at(118,invalid_article_instruction)" "$scratch/err"
# Re-export a theorem by resolving its exact sequent in a prior article.
{
    printf '6\nversion\n'
    sed -n '/^refl$/,$p' "$fixture" | sed '1d; $d'
    printf '0\ndef\naxiom\nnil\n0\nremove\nthm\n'
} > "$scratch/import.art"
test "$("$checker" "$fixture" "$scratch/import.art")" = verified_article
for mode in reversed changed; do
    case "$mode" in
        reversed) set -- "$scratch/import.art" "$fixture" ;;
        changed)
            sed 's/^"x"$/"z"/' "$scratch/import.art" > "$scratch/changed.art"
            set -- "$fixture" "$scratch/changed.art"
            ;;
    esac
    if "$checker" "$@" > "$scratch/out" 2> "$scratch/err"; then
        printf 'Unresolved theorem import accepted (%s)\n' "$mode" >&2
        exit 1
    fi
    test ! -s "$scratch/out"
    grep -Fq 'invalid_article_instruction' "$scratch/err"
done
# Replay the upstream theorem with the definitions and theorem exports it needs.
truth=$(dirname "$fixture")/bool-true-thm.art
test "$("$checker" "$definition" "$truth")" = verified_article
# Replay the full intuitionistic Boolean article and corrupt its first reflexivity.
intuitionistic=$(dirname "$fixture")/bool-int.art
test "$("$checker" "$definition" "$intuitionistic")" = verified_article
sed '233s/^refl$/assume/' "$intuitionistic" > "$scratch/corrupt.art"
if "$checker" "$definition" "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Invalid inference on a partial equality accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'at(233,invalid_article_instruction)' "$scratch/err"
# Moving an import into the article that exports it must not make it available.
{ cat "$fixture"; tail -n +3 "$scratch/import.art"; } > "$scratch/same.art"
if "$checker" "$scratch/same.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Same-article export accepted as an import\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq "at($(awk '/^axiom$/ {print NR}' "$scratch/same.art"),invalid_article_instruction)" "$scratch/err"
# An empty versioned article is valid and contributes no exports.
test "$(printf '6\nversion\n' | "$checker")" = verified_article
type_definition=$(dirname "$fixture")/type-definition.art
test "$("$checker" < "$type_definition")" = verified_article
# Leave the parameter list empty while retaining the polymorphic witness.
sed '45d; 47d' "$type_definition" > "$scratch/corrupt.art"
if "$checker" < "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Incomplete type definition parameters accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'at(49,invalid_article_instruction)' "$scratch/err"
# Apply the one-parameter type constructor with no arguments.
sed '69,70d; 72d' "$type_definition" > "$scratch/corrupt.art"
if "$checker" < "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Invalid type constructor arity accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'at(70,invalid_article_instruction)' "$scratch/err"
articles=$(dirname "$fixture")
choice=$articles/axiom-choice.art
extensionality=$articles/axiom-extensionality.art
# The default mode does not grant the two model axioms.
for root in "$choice" "$extensionality"; do
    if "$checker" "$definition" "$root" > "$scratch/out" 2> "$scratch/err"; then
        printf 'Classical root accepted in strict mode\n' >&2
        exit 1
    fi
    test ! -s "$scratch/out"
    grep -Fq 'invalid_article_instruction' "$scratch/err"
done
# Replay the Boolean, unit, and natural-number definitions from the pinned library.
set -- classical "$definition" "$choice" "$extensionality" "$intuitionistic" \
    "$articles/bool-ext.art" "$articles/bool-class.art" "$articles/unit-def.art" \
    "$articles/function-def.art" "$articles/axiom-infinity.art"
test "$("$checker" "$@" "$articles/natural-def.art" "$articles/function-thm.art" \
    "$articles/unit-thm.art" "$articles/natural-thm.art" "$articles/natural-dest-def.art")" = verified_article
sed 's/^"Number.Natural.natural"$/"ind"/' "$articles/natural-def.art" > "$scratch/corrupt.art"
if "$checker" "$@" "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Redefinition of primitive individual type accepted\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'at(9238,invalid_article_instruction)' "$scratch/err"
sed 's/^"Number.Natural.pre"$/"select"/' "$articles/natural-dest-def.art" > "$scratch/corrupt.art"
if "$checker" "$@" "$articles/natural-def.art" "$articles/natural-thm.art" \
    "$scratch/corrupt.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Existing constant redefined by defineConstList\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'at(2007,invalid_article_instruction)' "$scratch/err"
if "$checker" classical "$scratch/import.art" > "$scratch/out" 2> "$scratch/err"; then
    printf 'Arbitrary axiom accepted in classical mode\n' >&2
    exit 1
fi
test ! -s "$scratch/out"
grep -Fq 'invalid_article_instruction' "$scratch/err"
printf 'ok   opentheory-check\n'
