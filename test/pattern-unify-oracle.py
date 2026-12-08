"""Differential tests for atomic Miller-pattern systems.

In this fragment, satisfying assignments need only constants or projections.
Any other shared normal form has a fixed head and can be mapped to a constant.
Comparing observations from all such assignments also detects overly specific
answers, which verdict comparison alone would miss.
"""
import ast
from itertools import combinations_with_replacement, permutations, product
import random
import subprocess
import sys


def encode(term):
    kind, value, *rest = term
    if kind == "meta":
        return f"meta({value},{list(rest[0])})"
    return f"{kind}({value},[])"


def decode(node):
    kind = node.func.id
    value = node.args[0]
    if kind == "meta":
        return kind, ast.literal_eval(value), tuple(ast.literal_eval(node.args[1]))
    return kind, value.id if kind == "rigid" else ast.literal_eval(value)


CONSTANTS = (("rigid", "a"), ("rigid", "b"))


def assignments(terms):
    arities = {term[1]: len(term[2]) for term in terms if term[0] == "meta"}
    domains = [CONSTANTS + tuple(("project", i) for i in range(n)) for n in arities.values()]
    for choices in product(*domains):
        yield dict(zip(arities, choices))


def evaluate(term, assignment):
    if term[0] != "meta":
        return term
    value = assignment[term[1]]
    return ("bound", term[2][value[1]]) if value[0] == "project" else value


def scaffold():
    depth = 3
    for arities in ((0, 0), (0, 2), (1, 1), (1, 2), (2, 2), (3, 3)):
        probes = tuple(
            ("meta", i, args)
            for i, arity in enumerate(arities)
            for args in permutations(range(depth), arity)
        )
        terms = probes + CONSTANTS + tuple(("bound", i) for i in range(depth))
        equations = list(combinations_with_replacement(terms, 2))
        for eq in equations:
            yield depth, [eq], probes
        rng = random.Random(sum(arities))
        for _ in range(100):
            yield depth, rng.choices(equations, k=rng.randint(2, 5)), probes


def main():
    cases = list(scaffold())
    queries = []
    for depth, equations, probes in cases:
        pairs = ",".join(f"eq({encode(l)},{encode(r)})" for l, r in equations)
        query = ",".join(map(encode, probes))
        queries.append(f"case({depth},[{pairs}],[{query}])")
    result = subprocess.run(
        [sys.argv[1], "oracle"], input="[" + ",".join(queries) + "].\n",
        text=True, capture_output=True, check=True, timeout=20,
    )
    rows = result.stdout.splitlines()
    assert len(rows) == len(cases), result
    for (_, equations, probes), row in zip(cases, rows):
        expected = {
            tuple(evaluate(term, values) for term in probes)
            for values in assignments(probes)
            if all(evaluate(left, values) == evaluate(right, values) for left, right in equations)
        }
        parsed = ast.parse(row, mode="eval").body
        if parsed.func.id == "error":
            assert not expected and parsed.args[0].id in {"scope_escape", "rigid_mismatch"}, (equations, row)
            continue
        assert parsed.func.id == "ok", row
        resolved = tuple(map(decode, parsed.args[0].elts))
        actual = {
            tuple(evaluate(term, values) for term in resolved)
            for values in assignments(resolved)
        }
        assert expected == actual, (equations, probes, row, expected - actual, actual - expected)
    print(f"ok   pattern-unify-oracle ({len(cases)} systems)")


if __name__ == "__main__":
    main()
