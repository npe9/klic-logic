#!/bin/sh
# Compare exact public-interface outputs with the checked-out OMP evaluator.
# Usage: sh test/omp-rules.sh /path/to/omp-kl1 /absolute/path/to/klic
set -eu
cd "$(dirname "$0")/.."
root=$PWD
omp=$(cd "$1" && pwd)
compiler=$2
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 2' HUP INT TERM

mkdir "$scratch/reference" "$scratch/candidate"
for dir in "$scratch/reference" "$scratch/candidate"; do
    cp "$omp/kl1/omp_rules.kl1" "$omp/kl1/omp_klic_host.h" "$dir/"
    cp test/omp-rules-main.kl1 "$dir/"
    cp "$omp/kl1/native_rules_main.kl1" "$omp/kl1/omp_json.kl1" \
       "$omp/kl1/omp_utf8.kl1" "$omp/kl1/omp_rules_json.kl1" "$dir/"
done
cp src/datalog.kl1 src/omp_datalog.kl1 src/subst.kl1 "$scratch/candidate/"

# Retain OMP validation, predicate-level stratification, and the entry
# point. Replace only the prepared evaluator in the candidate copy.
cd "$scratch/candidate"
awk '
    /^derive_prepared\(/ {
        if (!patched) {
            print "derive_prepared(Prepared, Facts, Rounds, Result) :- true |"
            print "    omp_datalog:derive_prepared(Prepared, Facts, Rounds, Result)."
            patched = 1
        }
        skip = 1
    }
    /^validate_rules\(/ { skip = 0 }
    !skip { print }
    END { if (!patched) exit 1 }
' omp_rules.kl1 > replacement.kl1
mv replacement.kl1 omp_rules.kl1
"$root/tools/klic-strict.sh" "$compiler" -o run omp-rules-main.kl1 omp_rules.kl1 \
    omp_datalog.kl1 datalog.kl1 subst.kl1
cd "$scratch/reference"
"$root/tools/klic-strict.sh" "$compiler" -o run omp-rules-main.kl1 omp_rules.kl1

for fixture in "$root"/test/omp-rules/*.in; do
    "$scratch/reference/run" < "$fixture" > "$scratch/reference.out"
    "$scratch/candidate/run" < "$fixture" > "$scratch/candidate.out"
    diff -u "$scratch/reference.out" "$scratch/candidate.out"
    printf 'ok   omp-rules-%s\n' "$(basename "$fixture" .in)"
done

for backend in reference candidate; do
    cd "$scratch/$backend"
    set --
    if [ "$backend" = candidate ]; then
        set -- omp_datalog.kl1 datalog.kl1 subst.kl1
    fi
    "$root/tools/klic-strict.sh" "$compiler" -o json native_rules_main.kl1 \
        omp_rules.kl1 omp_json.kl1 omp_utf8.kl1 omp_rules_json.kl1 "$@"
done
for fixture in "$root"/test/omp-rules/*.json; do
    ref=0
    new=0
    "$scratch/reference/json" < "$fixture" > "$scratch/reference.out" 2> "$scratch/reference.err" || ref=$?
    "$scratch/candidate/json" < "$fixture" > "$scratch/candidate.out" 2> "$scratch/candidate.err" || new=$?
    case "$fixture" in
        */round-limit.json) expected=1 ;;
        *) expected=0 ;;
    esac
    test "$ref" = "$expected" && test "$new" = "$expected" || {
        cat "$scratch/reference.err" "$scratch/candidate.err" >&2
        exit 1
    }
    diff -u "$scratch/reference.out" "$scratch/candidate.out"
    diff -u "$scratch/reference.err" "$scratch/candidate.err"
    printf 'ok   omp-rules-json-%s\n' "$(basename "$fixture" .json)"
done
