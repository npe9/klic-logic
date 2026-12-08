#!/usr/bin/env python3
"""Compare portable KML integer operations against Python exact integers."""

from itertools import product
import json
from pathlib import Path
from random import Random
import subprocess
import sys


def main():
    rng = Random(5)
    edges = ("0", "-0", "+0000", "1", "-1", "999", "1000", "1001",
             "-1000", "-000001", "999999", "-1000000", str(2**60),
             str(-(2**60 + 1)), str(10**90 - 1), str(-(10**112)))
    valid = list(product(edges, repeat=2))
    for _ in range(96):
        digits = rng.randrange(3, 85)
        valid.append(tuple(str(rng.randrange(-10**digits, 10**digits)) for _ in range(2)))
    invalid = [(text, "1") for text in ("", "+", "-", "12x", " 1", "--1", "3.4")]
    cases = valid + invalid

    wire = "[" + ",".join(f"pair({json.dumps(a)},{json.dumps(b)})" for a, b in cases) + "].\n"
    executable = str(Path(sys.argv[1]).resolve())
    result = subprocess.run([executable], input=wire, text=True, check=True, capture_output=True)
    lines = result.stdout.splitlines()
    if len(lines) != len(cases):
        raise SystemExit(f"expected {len(cases)} results, got {len(lines)}")
    expected = []
    for a, b in valid:
        a, b = int(a), int(b)
        values = ",".join(json.dumps(str(n)) for n in (a, b, a + b, a - b, a * b))
        expected.append(f"answer({values},{(a > b) - (a < b)})")
    expected.extend("invalid" for _ in invalid)
    for case, got, want in zip(cases, lines, expected):
        if "".join(got.split()) != want:
            raise SystemExit(f"{case}: {got} != {want}")
    print(f"ok   kml-integer ({len(valid)} arithmetic cases, {len(invalid)} invalid inputs)")


if __name__ == "__main__":
    main()
