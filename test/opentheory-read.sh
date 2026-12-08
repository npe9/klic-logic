#!/bin/sh
set -eu
reader=$1
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 2' HUP INT TERM

actual=$(printf '%s\r\n' '# sample' 6 version '"bool"' typeOp nil opType '"x\"y\\z"' -123 |
    "$reader")
test "$actual" = 'article_tokens([at(2,integer(positive,[54])),at(3,command(version)),at(4,name([98,111,111,108])),at(5,command(typeOp)),at(6,command(nil)),at(7,command(opType)),at(8,name([120,34,121,92,122])),at(9,integer(negative,[49,50,51]))])'

reject() {
    if printf '%s\n' "$1" | "$reader" > "$scratch/out" 2> "$scratch/err"; then
        printf 'FAIL OpenTheory reader accepted malformed input\n' >&2
        exit 1
    fi
    test ! -s "$scratch/out"
    grep -Fq "$2" "$scratch/err"
}
reject '"unclosed' 'at(1,unterminated_name)'
reject '"bad\n"' 'at(1,invalid_name_escape)'
reject '"x" refl' 'at(1,trailing_name_input)'
reject '1x' 'at(1,invalid_number)'
reject 'refl refl' 'at(1,unknown_command'
printf 'ok   opentheory-reader\n'
