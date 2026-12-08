# Prolog, Datalog and egglog in KL1 (on the KLIC port)

See the [implementation roadmap](IMPLEMENTATION-PLAN.md) for dependencies, acceptance gates, and the CHR, abductive, and inductive logic programming tracks.

Status: three working proofs of concept, ~1.3k lines of KL1, all compiled and run with the
macOS KLIC port (`/tmp/klic-inst/bin/klic`, built from `~/src/KLIC/klic-3.014` by
`~/src/omp-kl1/scripts/build-klic-macos.sh`). `make test` passes.

```
make            # build/prolog  build/datalog  build/egglog
make test       # diff against test/expected/
KLIC=/path/to/klic make        # /tmp is ephemeral; override if the install moved
```

| Engine  | Files                                   | What runs                                                         |
|---------|-----------------------------------------|-------------------------------------------------------------------|
| Prolog  | `prolog.kl1`, `plmain.kl1`              | cut, `->`/`;`, `\+`, `findall`, arithmetic, lazy solution stream  |
| Datalog | `datalog.kl1`, `dlmain.kl1`             | semi-naive, stratified negation, `\=`/`<`, queries                |
| egglog  | `egraph.kl1`, `eggmain.kl1`             | rewrites, run-to-saturation, congruence rebuild, check, extract   |
| shared  | `term.kl1`, `subst.kl1`                 | term encoding, reader (via KLIC), persistent substitution trie    |

Measured: 6-queens (4 solutions), transitive closure over a 200-node chain (~20k derived facts,
2.4 s, unindexed), naive reverse of 300 elements (~45k LI, 0.18 s, ~250k LIPS), and
`x*1+0 => x`, `a+(b+c) = (c+b)+a`, `a=b => g(f(a)) = g(f(b))` in egglog.

The macOS KLIC port is the existing development baseline. New engines and the KML compiler are implemented in KL1 while FGCS is developed concurrently. Run the same KL1 fixtures on FGCS as its features land.

## 1. What KL1 changes (the constraints that drive every decision)

These were all hit while building the prototypes.

1. **Committed choice, no backtracking.** A guard commits to one clause. Prolog search must be
   an explicit data structure, not control flow.
2. **A failed body `=` is a program failure, not a logic failure.** KL1 variables are
   single-assignment and shared, so native unification cannot run a search. All three engines
   represent logic variables as data (`v(N)`) and keep bindings in a *persistent* map
   (`subst.kl1`). A choicepoint is then just "keep the old map".
3. **Guards are restricted.** No user predicates, no building structures inside a guard goal
   (KLIC fails at C compile time with an undeclared label), `compare/3` and `hash/2` are
   guard-only. Compute in the body, branch on the result.
4. **Clause order is not guaranteed.** KLIC silently deletes a clause it thinks is subsumed
   ("Redundant clause / Clause deleted" on stderr). A specific clause before a general one needs
   `otherwise.` between them. Treat that warning as an error.
5. **Builtin names shadow yours.** `or/3` is `integer_arithmetics:or`, so my own `or/3` failed
   at run time with no source-level hint. Use distinctive predicate names.
6. **Quote operator atoms** in heads (`'='`, `'<'`, `'\\+'`).
7. **The port is sequential.** `DEF_PARALLEL='no'` in the build. KL1 concurrency here is
   interleaving, not multicore. The "parallel" structure below is real (independent goals,
   deterministic splicing) and pays off when the distributed-memory KLIC in the same tree is
   built, but nothing here claims a multicore speedup.
8. **Debugging a goal failure.** The runtime prints only `Can't open /dev/tty for trace`.
   Run under a pty to see the failing goal:
   `(printf 'q\n'; sleep 1; printf 'q\n') | script -q /tmp/out sh -c './build/egglog < in'`.
   That printed `FAIL: integer_arithmetics:or(no,no,_)`.

KLIC also gives us two things for free that matter here:

* **A Prolog reader.** `klicio` streams' `getwt` message parses Prolog syntax (operators via
  `addop`) into a *ground wrapped term* (`functor(f(atom(a),variable("X")))`). `term:import/4`
  converts that to the internal form. All three front ends use it, so Prolog, Datalog and the
  egglog command language share one parser.
* **Dynamic code objects** (`module:new`, `predicate:new`, `predicate:call/apply`), which is the
  hook for the compile-to-KL1 tier described below.

## 2. Shared substrate

* **Terms** (`term.kl1`): `v(N) | a(Atom) | i(Int) | s(Name,Args)`; lists are `s('.',[H,T])`.
  Uniform, so no engine needs `functor/arg` on user data, and `compare/3` gives a total order.
* **Substitutions** (`subst.kl1`): a persistent binary trie keyed by variable number
  (heap indexing). `walk`, `resolve`, `unify`, `unify_list`. O(log n), O(1) to snapshot.
  The same trie is reused as the Datalog hash-bucket set, the e-graph union-find, the hashcons
  table and the e-class index.
* **Streams as the interface.** Engines are KL1 processes talking over streams. Prolog answers
  are pulled with `next(A)`; solutions are only searched for on demand.

## 3. Prolog

### Implemented design (`prolog.kl1`)

A deterministic depth-first machine, one KL1 process per query:

```
run(Goals, Subst, ChoicePoints, N, DB, Res)    Res = yes(S,CPs,N) | no(N) | error(E)
Goals  = [g(Term, CutBarrier) ...]
CPs    = [alt(Goals,S) | try(Clauses,Args,Goals,S)] ...   (persistent list)
```

* **Cut is free.** A cut barrier is the choicepoint stack *at call time*; `!` sets the stack to
  it. No trail, no markers.
* **Nested `run/6`** gives exact once-semantics for `\+`, `(C->T;E)`, `call/1` and `findall/3`
  (`findall` loops `run` then `backtrack`).
* **Demand-driven answers.** `solutions/5` keeps `more(CPs,N)` between requests, so
  `next(A)` resumes the search where it stopped. This is how Prolog's lazy behaviour is
  recovered in an eager language.
* Variable renaming is an integer offset (`term:rename`); the counter `N` is monotone and
  threaded through backtracking so `findall` results never alias.

### Known gaps (in order of value)

1. `assert/retract` (DB is a threaded alist; needs a logical-update view and a place to live
   across nested runs), `write/nl` (needs an output stream in the machine state), strings,
   floats, exceptions (`catch/throw` fits the `Res` protocol: add `thrown(T)` and unwind CPs),
   occurs-check option, `op/3`.
2. **First-argument indexing** (`lookup_pred` is a linear alist, `try` tries every clause).
   Index key = principal functor of arg 1; store clauses in the trie keyed by predicate hash.
3. **Compile tier.** Keep this interpreter as the reference and for `assert`/meta-calls, but
   translate static predicates to KL1 source (as MGTP's `mg2kl1.pl` does for its rule
   language) using success/failure continuations, so KLIC's own indexing and clause
   compilation do the work. Expect one to two orders of magnitude over the ~250k LIPS here.
4. **OR-parallelism** is available only for predicates with no cut/side effects: spawn one
   `run` per clause alternative and merge answer streams in clause order (so the result order
   is still Prolog's). The pull protocol must then add a "stop" flag, because KL1 has no way to
   kill running goals; speculative branches otherwise run to completion.

## 4. Datalog

### Implemented design (`datalog.kl1`)

* Clauses compile to `rule(Head, Pos, Neg, Tests, NVars)`.
* **Stratification** by level relaxation (`\+` edges weigh 1, with a fuel bound that doubles as
  cycle detection, returning `unstratifiable`).
* **Semi-naive fixpoint per stratum.** Each round runs one *variant* per
  `(rule, positive literal)`, with that literal reading the delta and the others the full
  relation. Round 0 uses delta = everything, so there is no separate naive pass.
* Every variant is its own KL1 goal; results are spliced with difference lists in fixed order,
  so evaluation is concurrent *and* deterministic.
* Relations: `r(Pred, Tuples, Set)`, Set a hash-bucket trie for O(log) duplicate and ground
  `\+` checks. Non-ground negation (`\+ p(_,X)`) is existential and matches by unification;
  an early bug here (treating `_` as a value) is covered by the tests.
* Output is sorted by atom *text* (`tcmp`), since atom-table order is arbitrary.

This replaces the naive evaluator in `~/src/omp-kl1/kl1/omp_rules.kl1`, which rescans flat
lists and does an O(n) `contains` per derived fact. The *interface* it exposes (typed rules,
bounded rounds, stratum errors) maps directly onto `strata/2` + `evaluate/3`, so a swap is
mechanical.

### Known gaps

1. **Join selection.** The evaluator indexes each ground column with a
   hash-bucket trie. It starts from the delta and prefers full joins with
   a bound indexed column. Selectivity estimates and compound indexes
   remain open. See the [measured baseline](IMPLEMENTATION-PLAN.md#verified-implementation-progress).
2. Arithmetic and stratified aggregates (`count/sum/min/max`) remain open.
   The in-process APIs validate head safety and, for stratified programs,
   negation and comparison safety.
3. **Compile tier.** For fixed rule sets, emit a KL1 module per program, one specialised join
   predicate per variant (this is exactly how ICOT's MGTP did it: `mg2kl1.pl` generates the
   `problem:c/4` matcher that `naive_a_st.kl1` calls). Worth it for the egglog use below.
4. Magic sets / top-down queries; incremental maintenance (deltas are already first-class).

## 5. egglog

### Implemented design (`egraph.kl1`)

Follows egglog's execution model: **search, apply, rebuild**.

* E-graph `eg(Next, UF, HC, Nodes)`: persistent union-find, hashcons (bucket trie keyed by
  `k(Op,Children)`), node list. Constants are leaf e-nodes (`Op = i(3)`), so every term
  position is a class id.
* **Search** (`ematch`) is read-only against a frozen index (class -> nodes) and emits
  substitutions as difference lists. Every `(rule, root class)` pair is an independent goal.
* **Apply** replays matches one at a time (`inst` adds RHS nodes, `union` merges). This is the
  only part that threads mutable state.
* **Rebuild** re-canonicalises all nodes; two nodes colliding on a key force a union; repeat
  until no change. This is congruence closure (`a=b => f(a)=f(b)`, tested).
* `run(N)` stops early on saturation, `check` compares classes, `extract` computes the
  cheapest (AST size) term by a cost fixpoint.

### The route to real egglog: build it on the Datalog engine

egglog's own `src/term_encoding.rs` shows the intended layering: every constructor/function
becomes explicit *term tables*, canonical *view tables* (the e-nodes used for matching) and
per-sort *union-find (`parent`) tables*, and rebuilding is itself a set of Datalog rules
(`rebuilding`, `rebuilding_cleanup`, merge rules). So:

```
egglog program --(term encoding)--> Datalog rules over tables + UF --> datalog.kl1
```

That is the right second stage here, replacing the prototype's whole-graph recanonicalisation
and all-classes root scan:

1. Relations get the functional dependency `f(args) -> out` plus a **merge function**
   (union for e-class sorts, `min`/`max`/`old`/user for lattice outputs). Add `set`, `delete`,
   and "new fact => `Changed`" tracking in `add_fact`.
2. E-matching becomes a rule body over view tables, evaluated semi-naively (deltas), with
   indexes from Datalog gap #1. Rebuild only touches rows mentioning a re-parented class.
3. Rulesets and schedules (`run`, `saturate`, `seq`, `repeat`) are a small interpreter over
   `fix/4`.
4. Primitives (`+`, `<`, ...), containers, `:cost`, `extract` with costs from the program, and
   proofs (the term encoding was designed to carry them).

The Rust source to port from is `~/src/egglog-faster`: `core-relations` (tables, free-join),
`egglog-bridge` (rules, rebuilding) and `union-find`.

Gaps in the prototype itself: no functions with merge/default, no `set`, size-only cost, ties
in extraction are arbitrary, scheduler is run-N-until-saturated only, and the e-graph can blow
up quickly with AC rules (as in real egglog; there is no match limit or backoff scheduler yet).

## 6. How the three fit together

```
            Prolog syntax reader (klicio getwt) + term.kl1 + subst.kl1
                 |                    |                      |
             prolog.kl1           datalog.kl1  <---------- egraph (term encoding)
        (search, cut, meta)   (relations, semi-naive,       (rulesets, merge,
                               strata, indexes)              extract)
```

* **Datalog is the core.** egglog is Datalog plus union-find plus merge functions, so the
  second and third engines share one evaluator, one index implementation and one rule compiler.
* **Prolog stays separate** (it needs search, cut and side effects, which relations do not
  model) but should *call* the relational layer: a `table/1`-style predicate that evaluates a
  Datalog program for a call pattern gives tabling, and egglog `check`/`extract` become Prolog
  builtins over the same e-graph.
* **Compile tier in common.** Datalog variants, egglog rules and static Prolog predicates all
  lower to specialised KL1 clauses via the same emitter that ICOT's MGTP used, and KLIC
  compiles them to C.

## 7. Suggested order

1. Datalog column indexes (biggest measured bottleneck), then re-run the 200-chain benchmark.
2. Swap `omp_rules.kl1`'s evaluator for `datalog.kl1` behind its existing interface.
3. Functional-dependency tables with merge; port egglog's term encoding to emit them.
4. Prolog: `assert`, `write`, `catch/throw`, first-argument indexing.
5. Compile tier (shared emitter) for Datalog variants first, since the shape is fixed.
6. Build KLIC's distributed-memory runtime and place variants/branches on nodes.

## 8. Proof assistants

See [ITP-PLAN.md](ITP-PLAN.md): a plan for a variety of ITPs (Metamath/MM0, LF/λProlog, HOL,
Isabelle/Pure-style tactics, a Lean-style checker, ACL2-style, plus untrusted oracles) built on
these engines, with a roadmap and a verification strategy. `tools/klic-strict.sh` (used by the
Makefile) already fails the build on KLIC's silent clause deletion.

See also [SUBSTRATE.md](SUBSTRATE.md): how to make KL1 a substrate for such tools the way ML
is (typed front end, sealed types, exceptions, refs, closures), with a validated translation
spike in `spike/mlstyle.kl1`.

## 9. Open questions

* Should the omp agent's KL1 kernel (`omp-kl1`) consume this as its rule engine, or stay
  independent? The Datalog engine is a drop-in for `omp_rules`, but it adds `compare`/`hash`
  on terms the agent currently treats as plain JSON values.
* How far to push egglog compatibility: surface syntax (S-expressions need their own reader;
  `getwt` only reads Prolog syntax), or a Prolog-syntax dialect with a translator.
* Whether to build parallel KLIC at all on this machine; the port's build script disables it
  and the runtime has not been checked for the Apple Silicon/clang combination.
