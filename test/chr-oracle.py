#!/usr/bin/env python3
"""Check ordered ground CHR traces against an exhaustive multiset model."""

from itertools import permutations, product
from pathlib import Path
import subprocess
import sys


def run(initial, rules, budget):
    store = list(enumerate(initial))
    next_id = len(store)
    trace = []
    fired = set()
    while True:
        candidates = (
            (rule, tuple(row[0] for row in match[: len(kept)]),
             tuple(row[0] for row in match[len(kept):]), added)
            for rule, (kept, removed, guard, added) in enumerate(rules) if guard
            for match in permutations(store, len(kept) + len(removed))
            if tuple(row[1] for row in match) == kept + removed
        )
        action = next((candidate for candidate in candidates
                       if candidate[:3] not in fired), None)
        if action is None:
            return "quiescent", store, trace
        if len(trace) == budget:
            return "limit", store, trace
        rule, kept, removed, added = action
        trace.append((rule, kept, removed))
        if added is None:
            return "contradiction", store, trace
        if not removed:
            fired.add((rule, kept, removed))
        store = [(i, item) for i, item in store if i not in removed]
        store.extend(enumerate(added, next_id))
        next_id += len(added)


def kl_list(values):
    return "[" + ",".join(map(str, values)) + "]"


def input_case(case):
    initial, rules, budget = case
    clauses = [
        f"rule({kl_list(kept)},{kl_list(removed)},{str(guard).lower()},"
        + ("fail)" if added is None else f"add({kl_list(added)}))")
        for kept, removed, guard, added in rules
    ]
    return f"case({kl_list(initial)},{kl_list(clauses)},{budget})"


def output_case(case):
    status, store, trace = run(*case)
    items = kl_list(f"item({i},{value})" for i, value in store)
    history = kl_list(f"fired({r},{kl_list(k)},{kl_list(d)})" for r, k, d in trace)
    return f"outcome({status}({items}),{history})"


def fixtures():
    rules = (
        (("a", "a"), (), True, ("b",)),
        (("a",), ("b",), True, ("c",)),
        ((), ("b",), True, ("a",)),
        ((), ("c",), True, None),
        ((), ("a",), False, ("c",)),
    )
    stores = [()] + list(product(("a", "b"), repeat=3))
    for initial, order, budget in product(stores, permutations(rules, 2), (0, 1, 4)):
        yield initial, order, budget


def main():
    exe = Path(sys.argv[1]).resolve()
    cases = list(fixtures())
    invalid = {
        "case([a|bad],[],0)": "outcome(error(invalid_store),[])",
        "case([a],[],a)": "outcome(error(invalid_step_limit),[])",
        "case([a],[], -1)": "outcome(error(invalid_step_limit),[])",
        "case([a],[rule([],[],true,fail)],1)": "outcome(error(invalid_rules),[])",
        "case([a],[rule([a],[],waiting,fail)],1)": "outcome(error(invalid_rules),[])",
        "case([a],[rule([a],[],true,add(bad))],1)": "outcome(error(invalid_rules),[])",
    }
    expected = dict(zip(map(input_case, cases), map(output_case, cases)))
    expected.update(invalid)
    wire = kl_list(expected) + ".\n"
    result = subprocess.run([exe], input=wire, text=True, capture_output=True, check=True)
    rows = result.stdout.splitlines()
    if len(rows) != len(expected):
        raise SystemExit(f"expected {len(expected)} CHR outcomes, received {len(rows)}")
    for (case, verdict), actual in zip(expected.items(), rows):
        if "".join(actual.split()) != verdict:
            raise SystemExit(f"{case}\nexpected {verdict}\nactual   {actual}")
    print(f"ok   chr-oracle ({len(cases)} traces, {len(invalid)} validation cases)")


if __name__ == "__main__":
    main()
