#!/bin/sh
# Usage: sh test/bench.sh [build-directory]
set -eu
cd "$(dirname "$0")/.."
build=${1:-build}
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 2' HUP INT TERM

awk 'BEGIN {
    for (i = 1; i < 200; i++) printf "edge(%d,%d).\n", i, i + 1
    print "path(X,Y) :- edge(X,Y)."
    print "path(X,Y) :- path(X,Z), edge(Z,Y)."
}' > "$scratch/chain.dl"

# wait4 reports child peak RSS on both Darwin and Linux.
python3 - "$build" "$scratch" <<'PY'
import os
from pathlib import Path
import sys
import time

build = Path(sys.argv[1]).resolve()
scratch = Path(sys.argv[2])
rss_unit = "bytes" if sys.platform == "darwin" else "KiB"
cases = [
    ("datalog", scratch / "chain.dl"),
    ("egglog", Path("examples/math.egg")),
]
for name, source in cases:
    output = scratch / f"{name}.out"
    with source.open("rb") as stdin, output.open("wb") as stdout:
        start = time.monotonic()
        pid = os.posix_spawn(
            str(build / name),
            [str(build / name)],
            os.environ,
            file_actions=[
                (os.POSIX_SPAWN_DUP2, stdin.fileno(), 0),
                (os.POSIX_SPAWN_DUP2, stdout.fileno(), 1),
            ],
        )
        _, status, usage = os.wait4(pid, 0)
        elapsed = time.monotonic() - start
    if status != 0:
        raise SystemExit(f"{name} failed with wait status {status}")
    lines = set(output.read_text().splitlines())
    if name == "datalog":
        expected = {f"edge({i},{i+1})." for i in range(1, 200)}
        expected.update(f"path({i},{j})." for i in range(1, 200) for j in range(i+1, 201))
        if lines != expected or len(output.read_text().splitlines()) != len(expected):
            raise SystemExit("incorrect 200-node chain closure")
    elif output.read_bytes() != Path("test/expected/egglog-math.out").read_bytes():
        raise SystemExit("incorrect egglog output")
    print(f"{name}: {elapsed:.3f} s wall, peak RSS {usage.ru_maxrss} {rss_unit}")
PY
