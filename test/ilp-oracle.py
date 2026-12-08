#!/usr/bin/env python3
"""Exhaustively rank tiny two-hop and reachability hypotheses.

The oracle enumerates complete tuples of variable IDs, rejects those that
violate the fixture bias, grounds each clause over the finite node set, and
computes closure from the resulting implications. It shares neither the
learner's clause generator nor either KL1 evaluation algorithm.
"""

from itertools import combinations, product
from pathlib import Path
import subprocess
import sys


EDGES = frozenset((("a", "b"), ("b", "c"), ("c", "d"), ("e", "f")))
NODES = sorted({node for edge in EDGES for node in edge})
NEGATIVE = {("a", "a"), ("d", "a"), ("a", "e"), ("e", "a")}
SURFACE_MODES = (
    "body(edge,[out(node),out(node)])",
    "body(edge,[in(node),out(node)])",
    "body(path,[in(node),out(node)])",
)


def catalogue(recursive):
    # With no initial bindings, only edge(out,out) can start a body.
    for length in (1, 2):
        predicates = [("edge",)] if length == 1 else [("edge", "edge")]
        if recursive and length == 2:
            predicates.append(("edge", "path"))
        for names in predicates:
            for body_ids in product(range(3), repeat=2 * length):
                # Restricted growth strings assign successive IDs in first
                # occurrence order. This generates every alpha-normal form.
                if tuple(dict.fromkeys(body_ids)) != tuple(range(len(set(body_ids)))):
                    continue
                if names[-1] == "path" and body_ids[2] not in body_ids[:2]:
                    continue
                body = tuple((name, *body_ids[2 * i : 2 * i + 2])
                             for i, name in enumerate(names))
                nvars = len(set(body_ids))
                for head in product(range(nvars), repeat=2):
                    yield head, body, nvars


def ground(clause):
    head, body, nvars = clause
    for values in product(NODES, repeat=nvars):
        premises = tuple((values[x], values[y]) for pred, x, y in body
                         if pred == "path")
        if all((values[x], values[y]) in EDGES for pred, x, y in body
               if pred == "edge"):
            yield (values[head[0]], values[head[1]]), premises


def close(hypothesis, grounded, seed):
    known = set(seed)
    implications = [step for clause in hypothesis for step in grounded[clause]]
    while True:
        derived = {fact for fact, premises in implications
                   if all(premise in known for premise in premises)}
        if derived <= known:
            return known
        known.update(derived)


def ranked_search(positive, negative, recursive, clause_limit, seed):
    clauses = sorted(catalogue(recursive))
    grounded = {clause: tuple(ground(clause)) for clause in clauses}
    passing = []
    for size in range(clause_limit + 1):
        for hypothesis in combinations(clauses, size):
            covered = close(hypothesis, grounded, seed)
            if positive <= covered and not negative.intersection(covered):
                passing.append((size, sum(len(c[1]) for c in hypothesis), hypothesis))
    return min(passing)[2] if passing else None


def kl_list(parts):
    return "[" + ",".join(parts) + "]"


def kl_fact(predicate, x, y):
    return f"f({predicate},[a({x}),a({y})])"


def kl_facts(predicate, pairs):
    return kl_list(kl_fact(predicate, x, y) for x, y in sorted(pairs))


def kl_clause(clause):
    (x, y), body, nvars = clause
    literals = kl_list(f"s({pred},[v({i}),v({j})])" for pred, i, j in body)
    return f"rule(s(path,[v({x}),v({y})]),{literals},[],[],{nvars})"


def check(executable, name, positives, negatives, recursive, limit, seed=()):
    mode = "recursive" if recursive else "nonrecursive"
    # Duplicate and reverse mode declarations to exercise canonical ranking.
    modes = kl_list((*reversed(SURFACE_MODES), SURFACE_MODES[0]))
    bias = f"bias({mode},bounds({limit},2,3),head(path,[in(node),in(node)]),{modes},[])"
    facts = kl_list([kl_fact("edge", *edge) for edge in sorted(EDGES)]
                    + [kl_fact("path", *fact) for fact in seed])
    task = f"task({facts},[],{kl_facts('path', positives)},{kl_facts('path', negatives)},{bias},20000)."
    expected = ranked_search(positives, negatives, recursive, limit, seed)
    output = subprocess.run([executable], input=task + "\n", text=True,
                            capture_output=True, check=True).stdout.strip()
    oracle = "complete(no_solution)" if expected is None else (
        f"complete(best({kl_list(map(kl_clause, expected))}))"
    )
    if "".join(output.split()) != oracle:
        raise SystemExit(f"{name}: learner produced {output}; oracle selected {oracle}")
    print(f"ok   ilp-oracle-{name}")


def check_background_cycle(executable):
    facts = "[f(bridge,[a(a)])]"
    rules = ("[rule(s(bridge,[v(0)]),[s(middle,[v(0)])],[],[],1),"
             "rule(s(middle,[v(0)]),[s(target,[v(0)])],[],[],1)]")
    syntax = "bounds(1,1,1),head(target,[in(node)]),[body(bridge,[out(node)])],[]"
    for mode, expected in (
        ("nonrecursive", "complete(no_solution)"),
        ("recursive", "complete(best([rule(s(target,[v(0)]),[s(bridge,[v(0)])],[],[],1)]))"),
    ):
        task = f"task({facts},{rules},[f(target,[a(a)])],[],bias({mode},{syntax}),10)."
        result = subprocess.run([executable], input=task + "\n", text=True,
                                capture_output=True, check=True)
        if "".join(result.stdout.split()) != expected:
            raise SystemExit(f"background cycle ({mode}): {result.stdout.strip()}")
    print("ok   ilp-oracle-background-cycle")


def main():
    executable = str(Path(sys.argv[1]).resolve())
    check(executable, "two-hop", {("a", "c"), ("b", "d")},
          NEGATIVE | {("a", "b")}, False, 1)
    check(executable, "recursive", {("a", "b"), ("b", "c"), ("c", "d"), ("a", "d")},
          NEGATIVE, True, 2)
    check(executable, "lexical-tie", {("a", "a")}, set(), False, 2)
    check(executable, "impossible", {("d", "f")}, NEGATIVE, False, 2)
    check(executable, "background-only", {("d", "f")}, NEGATIVE, True, 2, (("d", "f"),))
    check_background_cycle(executable)


if __name__ == "__main__":
    main()
