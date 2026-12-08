#!/bin/sh
# Regression tests: run each example and diff against test/expected/.
# Usage: sh test/run.sh [--update]
cd "$(dirname "$0")/.." || exit 2
fail=0
UPDATE=0
build_dir=${BUILD_DIR:-build}
scratch=$(mktemp -d) || exit 2
trap 'rm -rf "$scratch"' EXIT
trap 'exit 2' HUP INT TERM
check() {  # name binary input
  out=test/expected/$1.out
  got="$scratch/$1.out"
  if ! "$build_dir/$2" < "$3" > "$got" 2>&1; then
    echo "FAIL $1 (execution failed)"
    cat "$got"
    fail=1
  elif [ "$UPDATE" = 1 ]; then
    cp "$got" "$out" || fail=1
  elif diff -u "$out" "$got"; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    fail=1
  fi
}
[ "${1:-}" = "--update" ] && UPDATE=1
check prolog-basic   prolog  examples/basic.pl
check prolog-classic prolog  examples/classic.pl
check prolog-index   prolog test/prolog-index.pl
check prolog-occurs  prolog test/prolog-occurs.pl
check prolog-occurs-mode prolog test/prolog-occurs-mode.pl
check prolog-exceptions prolog test/prolog-exceptions.pl
check prolog-scalars prolog test/prolog-scalars.pl
check prolog-operators prolog test/prolog-operators.pl
check prolog-io prolog test/prolog-io.pl
check prolog-dynamic prolog test/prolog-dynamic.pl
check prolog-tabled prolog test/prolog-tabled.pl
check datalog-tc     datalog examples/tc.dl
check datalog-arithmetic datalog test/arithmetic.dl
check egglog-math    egglog  examples/math.egg
check egg-tables egg-tables /dev/null
check egg-rewrite egg-rewrite /dev/null
check egg-schedule egg-schedule /dev/null
check datalog-positive positive /dev/null
check datalog-stratified stratified /dev/null
check datalog-aggregates aggregates /dev/null
check datalog-bounded bounded /dev/null
check kml-eval kml-eval /dev/null
check kml-types kml-types /dev/null
check kml-lexer kml-lexer /dev/null
check kml-lower kml-lower /dev/null
check chr-ground chr-ground /dev/null
check chr-logic chr-logic /dev/null
check prolog-chr prolog-chr /dev/null
check datalog-provenance provenance /dev/null
check abduction abduction /dev/null
check ilp-bias ilp-bias /dev/null
check ilp ilp /dev/null
check metamath-replay metamath-replay /dev/null
check mm0-binary mm0-binary /dev/null
check pattern-unify pattern-unify /dev/null
check lambda-prolog lambda-prolog /dev/null
exit $fail
