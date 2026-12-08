# A plan for a variety of ITPs in KL1

See the [implementation roadmap](IMPLEMENTATION-PLAN.md) for dependencies, acceptance gates, and the abductive and inductive logic programming tracks.

Companion to `DESIGN.md`. That file shows Prolog, Datalog and egglog running on the KLIC port;
this one plans proof assistants on top of them. It is a plan, not an implementation: nothing
below except the build gate (`tools/klic-strict.sh`) exists yet.

> **Prerequisite:** the provers below are meant to be written in a typed ML-like language
> compiled to KL1, so the LCF guarantees (sealed types, exhaustive matches, exceptions) come
> from the compiler. See [SUBSTRATE.md](SUBSTRATE.md). Where this plan says "KL1", read "KML
> compiled to KL1"; the obstacles table in §2 is what SUBSTRATE.md exists to remove.

## 0. Thesis

KL1 is a poor place to write a *kernel* the usual way (no types, no abstract data, no modules
you can seal) and a good place to write the parts around it:

* checkers are deterministic, first-order, tree-walking programs, which committed choice runs
  well and which parallelise by independent subgoal;
* tactic search is *lazy streams of states*, which the Prolog engine's `next(A)` protocol already is;
* automation (ATP, Datalog saturation, e-graphs, native SMT search) is the part the local code
  already has, and it fits an architecture where oracles are **untrusted** and produce
  certificates that a small kernel re-checks.

So the plan is **LCF-style throughout: a few small checkers are the trust base; everything
else (tactics, automation, elaboration) is untrusted and emits something checkable.**

## 1. The variety, and why each

| # | Family | Kernel size | What it forces on KL1 | Local reference |
|---|--------|-------------|-----------------------|-----------------|
| A | **Metamath / MM0** verifier | ~1 screen of rules | substitution, a proof stack, big input | `~/src/Lean0` (`mm0kit`, `spec/lean.mm0`) |
| B | **LF / λProlog** (λΠ, HO pattern unification) | small | binders, HO unification, a logical framework to host many logics | `~/src/teyjus` |
| C | **HOL** (simple type theory, LCF) | ~10 rules | the *trust-boundary* problem (§2) | `~/src/ott/hol`, OpenTheory-style articles |
| D | **Isabelle/Pure-style** tactic framework | small kernel, big library | tactics as lazy streams, HOU | `~/src/l4v`, `~/src/AutoCorrode` |
| E | **CIC / Lean-style** type checker | large (levels, inductives) | whnf/conversion with sharing, parallel checking | `~/src/Lean0` (spec + audit), `~/src/lean`, `~/src/coq`, `~/src/lean-internals-textbook` |
| F | **ACL2 / Boyer–Moore** style | evaluator + induction heuristics | KL1 *is* the executable logic | ICOT BMTP (survey #24) |
| G | **Oracles**: ATP, equational, SMT | untrusted | certificates, speculative parallelism, process control | MGTP/CMGTP in KL1, `~/src/auto-reason-otter` (Prover9), `~/src/z3`, `datalog.kl1`, `egraph.kl1` |
| H | Later / clients | | | `~/src/redprl` (cubical), `~/src/FStar`, `~/src/why3`, `~/src/pvs-cursor` |

ICOT's own precedent is in the survey (`living-computing/pim/docs/icot_software_survey.md`):
**Argus/V** (a KL1/ESP verification system, #31), **EUODHILOS** (a reasoning system, #28, ESP),
**BMTP** (Boyer–Moore in Prolog, #24), and the MGTP family (#22, 81, 82, 90–92). KL1 was
used for provers, not only run them; the MGTP sources are on disk (not yet built on this port).

## 2. KL1 obstacles for a prover, and the response

| Obstacle | Why it matters for an ITP | Response |
|----------|---------------------------|----------|
| **No abstract types.** Any code can write `thm(Concl)`. | LCF's guarantee is "only the kernel makes theorems". | Do not rely on sealing. Two models: (1) *kernel as a process*: theorems are integer handles into a table owned by one KL1 process; clients hold handles, never terms. (2) *checker model*: untrusted code emits a certificate and a separate small checker runs over it (de Bruijn criterion). Prefer (2); use (1) only for interactive HOL. |
| **60-bit integers that silently wrap** (`:=` ignores overflow, per the manual). | A prover that accepts a wrapped numeral is unsound. | Never use KL1 integers for logic-level numbers. Naturals are unary or limb lists with explicit carry; KL1 ints are for indices and counters only. Assert bounds in the checker. |
| **No binders.** | Capture-avoiding substitution is the classic soundness bug. | Locally nameless / de Bruijn indices only, in one `bind` module with `shift`, `inst`, `abstract`; no named variables in the kernel. |
| **Silent clause deletion; unordered clauses.** | A deleted kernel clause is a *rejected check that becomes accepted*. | `tools/klic-strict.sh` fails the build on "Clause deleted/Redundant clause" (done). Kernel files additionally require every clause group to end in an explicit failing clause (`... -> Res = reject(Reason)`), so incompleteness shows up as `reject`, not as a hang or a silent pass. |
| **Guard-only `compare`/`hash`; no user predicates in guards.** | Equality of terms in the kernel. | One `eq/3` over the four-constructor term type, written once, tested against `compare`. |
| **Traversal is not sharing-aware.** | Proof terms and types are DAGs; naive conversion is exponential. | Hash-consing (`egraph.kl1`'s `hc_*`) plus memo tables keyed by pair-of-ids in the substitution trie. |
| **No way to kill running goals.** | Speculative proof search and portfolio runs waste work. | Stop flag on every search process, checked at each step (see Prolog §3, gap 4). Use bounded work steps and cooperative cancellation in KL1. |
| **No mixfix parser.** `getwt` reads Prolog syntax only. | ITP surface syntax is mixfix with user notation. | `getwt` for the bootstrap languages (Metamath tokens, LF/λProlog in Prolog syntax). A KL1 tokenizer plus precedence-climbing parser with a notation table for later families. |
| **Debugging is a tty trace.** | Kernel bugs must be diagnosable. | Every checker returns `accept` or `reject(Reason, Where)`; the pty recipe from `DESIGN.md` §1.8 is in the test harness. |

## 3. Shared infrastructure (build once)

```
L6  front end        tokenizer, notation table, REPL (getwt for bootstrap languages)
L5  oracles          prolog / datalog / egraph / native model search / native SAT and SMT   (untrusted)
L4  proof state      goal tree, tactic = State -> lazy stream of States     (untrusted)
L3  certificates     proof object / article / mmb-like stream formats      (the interface)
L2  checkers         one small checker per logic                           (TRUSTED, small)
L1  binders + memo   de Bruijn ops, hash-consing, pair-memo tables
L0  term + subst     term.kl1, subst.kl1 (exist)
```

Rules for the layers:

* **L2 is the only trusted code** and each checker stays under a size budget (A: ≤400 lines,
  B/C: ≤800, E: tracked against the `lean.mm0` axiom count). Everything above L2 can be wrong
  without making a false theorem acceptable.
* **L4 tactics are lazy streams.** A tactic maps a proof state to a stream of successor
  states; `then`, `orelse`, `repeat`, `try` are stream combinators. This is Isabelle's tactic
  model and our `solutions/5` protocol, so backtracking tactics cost nothing new.
* **AND-parallel subgoals.** Subgoals that share no metavariable are independent KL1 goals:
  spawn a tactic per subgoal and join the certificates. Subgoals that share a metavariable
  are serialised through one metavariable store (a persistent trie, as in `subst.kl1`).
* **Metavariables are explicit**, never KL1 variables (same lesson as Prolog: a failed
  KL1 unification is a crash).

## 4. Per-family plans

### A. Metamath / MM0 verifier (first)

* **What**: read a Metamath database, or an MM0 `.mmb`; check proofs by the compressed-proof
  stack machine with substitution; report the first failing step.
* **KL1 design**: parser is a tokenizer over a `unix` read stream; the verifier is a stack
  machine `check(Steps, Stack, Db, Res)`; substitution via `subst.kl1`; hash-consed
  expressions. Theorems are checked in parallel in dependency order, reusing the dependency
  scheduler in `~/src/omp-kl1/kl1/omp_concurrent.kl1`.
* **Why first**: smallest kernel, no binders (Metamath has none; MM0 uses typed
  first-order terms), and it immediately checks real artefacts: the `.mmb` certificates that
  `~/src/Lean0` produces for Lean 4 declarations, and `set.mm` as a scale test.
* **Exit**: accepts every proof in a pinned `set.mm` slice and the `Lean0` examples;
  **rejects** every one of N mutated proofs (see §6); throughput measured on the pinned fixtures.
* **Risk**: input size and memory churn (KLIC GC on a large heap). Mitigate by streaming and
  per-theorem heaps (one process per theorem, discarded after).

### B. LF / λProlog (host for many logics)

* **What**: λΠ type checking, then a λProlog subset: λ-terms as data, `pi`/`sigma`
  quantifiers, implications in goals, and **higher-order pattern unification** (Miller
  patterns), which is a decidable, most-general-unifier fragment.
* **KL1 design**: terms with de Bruijn binders (L1); a metavariable store with explicit
  scope (the pattern's bound-variable list); the Prolog engine's `run/6` extended with
  `pi`/`=>` frames (fresh-constant and assumption stacks) and HOPU in place of first-order
  `unify`. Teyjus's pattern-unification VM notes (`~/src/teyjus/implnotes`) are the spec.
* **Why**: it is the cheapest route to *many* logics: encode a calculus in LF, write its
  provers and checkers as λProlog programs; Twelf/Abella-style reasoning follows from it.
* **Exit**: runs the `teyjus/examples` handbook programs unchanged; type checks the
  `misc`/`pcf` encodings; HOPU agrees with a small native reference on a generated corpus.
* **Risk**: pattern unification interacts with the choicepoint model (metavariable bindings
  must be undone on backtracking): the persistent store makes that free, but the *scope
  discipline* needs a property test.

### C. HOL (LCF kernel)

* **What**: simple type theory with the ten standard rules (REFL, TRANS, MK_COMB, ABS, BETA,
  ASSUME, EQ_MP, DEDUCT_ANTISYM, INST, INST_TYPE), plus the definition principles. Terms by
  de Bruijn.
* **Trust**: use the **kernel-process model** (§2): one process owns a table
  `Handle -> thm(Hyps, Concl)`; the rule messages return new handles. Client code never
  constructs a theorem term. This is the LCF guarantee recovered without module sealing, and
  it composes with streams: the kernel is the single consumer of a rule-message stream.
* **Also**: a **proof-article checker** in the style of OpenTheory, so HOL proofs from other
  systems can be *imported* and re-checked (the safe path for a library).
* **Exit**: derives a pinned set of classical theorems; checks imported articles; mutation
  test on rule arguments. Kernel ≤ 800 lines.
* **Risk**: the handle table is the trust boundary; its code is the whole TCB, so keep it
  separate from the tactic layer by file and by process.

### D. Isabelle/Pure-style tactic framework

* **What**: a generic natural-deduction core (Pure: `⋀`, `⟹`, `≡`), goals as `Pure`
  propositions, **tactics as `State -> lazy stream of State`**, resolution and assumption
  with higher-order unification (reusing B).
* **KL1 design**: `thm` states are kernel-process handles (C); `resolve_tac`, `assume_tac`,
  `rtac`, `simp` are generators; `THEN`/`ORELSE`/`REPEAT`/`DEPTH_FIRST` are stream
  combinators. The simplifier is a rewriting engine; its congruence/rewriting core is the
  e-graph from `egraph.kl1` (`rebuild` is the congruence closure).
* **Why**: gives interactive proof (apply-style) over B and C without new trusted code.
* **Exit**: replays small Isabelle/HOL-style scripts (lists, induction on `nat`) from a
  documented subset; every proof ends in a kernel handle.

### E. CIC / Lean-style checker

* **What**: *not* an elaborator. A **checker for exported declarations**: type inference,
  weak-head normalisation, definitional equality (with eta, proof irrelevance, literals),
  universe levels, inductive types and recursor generation, quotients.
* **Spec**: `~/src/Lean0/spec/lean.mm0` (~900 lines) and `notes/audit-lean-mm0.md`
  (which already lists known completeness gaps, e.g. some `leqv` level equivalences). Implement
  the checker against that judgment; compare with checked-in expected judgments.
* **KL1 design**: terms hash-consed with a pair-memo for `defeq`; `whnf` as a deterministic
  process with an explicit environment trie; declarations checked **in parallel along the
  dependency DAG** (`omp_concurrent.kl1`'s scheduler); levels solved as a difference-
  constraint problem (a small Datalog program over `<=` edges); big `Nat` literals use the
  limb representation from §2 (never KL1 ints).
* **Stages**: (1) `Nat`/`Prop`/Π/λ core without inductives; (2) definitions and delta/zeta;
  (3) inductives (non-mutual, then mutual, then nested via the kernel's auxiliary-type trick);
  (4) quotients and literal acceleration; (5) universe-level completeness.
* **Exit**: checks a pinned slice of core Lean (`Init`) exports and rejects mutated
  declarations; check against pinned expected verdicts.
* **Risk**: this is the largest family by far. Treat it as a long project gated on A, B and
  the harness; stage 1 alone is already a useful λΠ+universes checker.

### F. ACL2 / Boyer–Moore style

* **What**: a first-order, total, functional logic whose programs *are* the model: define
  functions, prove properties by simplification and induction.
* **KL1 design**: the object language compiles to KL1 clauses, so evaluation uses KLIC's own
  speed; a termination analyser (measure search) admits definitions; the prover is a rewriter
  (e-graph or simple rewrite engine) plus induction-scheme extraction. BMTP's Prolog source is
  the reference for the heuristic structure.
* **Why**: the *most natural* fit for KL1 (execution and logic coincide), and the best test
  of the compile tier from `DESIGN.md` §3/§4.
* **Exit**: admits and proves list/arith lemmas from a documented subset (`app`, `rev`,
  `len`, associativity), with each proof emitted as a certificate for the HOL checker (C).
* **Risk**: termination analysis is itself a trusted component unless certified; emit
  termination certificates to C.

### G. Native certificate-producing automation

Implement model generation inspired by MGTP and CMGTP, resolution inspired by Prover9, finite model search inspired by Mace4, and proof-producing SAT and selected SMT procedures in portable KL1 or KML. Reimplement any required input translator in portable KL1. Use native replay checkers for resolution traces, finite models, Datalog derivations, e-graph equality explanations, and SAT/SMT certificates. Run portfolios as KL1 goals with bounded work steps and cooperative cancellation.

### H. Additional native systems

The [roadmap](IMPLEMENTATION-PLAN.md) specifies the native PVS-style elaborator and prover, Nuprl-style refinement, and the Cartesian cubical checker and elaborator informed by cooltt, redtt, and RedPRL. It also scopes native F*-style refinement checking and Why3-style verification conditions.

## 5. Phased roadmap

| Phase | Deliver | Depends on | Exit criterion |
|-------|---------|------------|----------------|
| **P0** Harness | `klic-strict` (done), `accept/reject(Reason)` convention, mutation harness (§6), pty trace helper, size budgets in CI | — | harness rejects a known-bad kernel clause and a known-bad proof |
| **P1** Metamath/MM0 verifier (A) | L1 (de Bruijn/hashcons/memo) + verifier | P0 | `set.mm` slice + `Lean0` certificates accepted; mutants rejected |
| **P2** HOL kernel + tactic streams (C, D-core) | kernel process, rule messages, `THEN`/`ORELSE`, article checker | P1 | classical theorem set; articles re-checked |
| **P3** LF + HOPU (B) | λΠ checker, λProlog subset | P0, prolog.kl1 | checked-in λProlog examples run; HOPU corpus agrees with expected results |
| **P4** Oracles → certificates (G) | native model generation and resolution, egglog and Datalog replay, native SAT/SMT portfolio | P2 | each oracle's proof is re-checked by C or its own small checker |
| **P5** CIC checker (E), staged | core, then definitions, then inductives | P1, P3, `omp_concurrent` | stage-by-stage agreement with checked-in expected verdicts |
| **P6** ACL2-style (F) and front end | compile tier, termination certificates, mixfix parser, REPL | P2, P4 | subset proofs emitted as C certificates |

P1 → P2 → P4 gives a usable "prove with automation, check with a tiny kernel" system early;
P3 and P5 broaden the logics; P6 is polish and the compile-tier stress test.

## 6. Verification strategy for the provers themselves

* **Mutation testing is mandatory for every checker.** For each accepted proof, generate N
  mutants (swap premise, shift an index, change a binder depth, truncate); every mutant must
  be `reject`. A checker without this suite has not been tested.
* **Differential testing.** Use checked-in expected judgments and independent native reference
  evaluators for supported fragments.
* **Fault injection into the checker.** Delete or weaken one rule or guard at a time; the
  test suite must notice (the same discipline the `pim` skills in this environment use).
* **Compile-time gate.** `tools/klic-strict.sh` on every kernel file; any redundant/deleted
  clause fails the build.
* **Trust report per release**: a generated list of TCB files, line counts, KL1 builtins
  used, and the target KL1 implementation versions, since the runtime and compiler are outside
  the logic.

## 7. Open questions

1. Is the **kernel-process** model acceptable as the LCF boundary for C, or should HOL be
   checker-only (proof articles) so there is a single trust model across A, B, C, E?
2. Which logic first for *interactive* use: HOL (C+D) or LF (B)? The plan above builds C
   first because it needs no HOU, but B reuses more of the Prolog engine.
3. How much of E to attempt without an elaborator: a **checker of exports** is tractable;
   a Lean-compatible *front end* is a different, much larger project.
4. Do we want certificates to be a **single common format** (MM0-like) so one verifier
   (A) can be the final authority for B, C, E, as `Lean0` does for Lean?
5. Parallel KLIC: the port's build disables it; checking and portfolio parallelism above are
   structured for it but only interleave on the sequential runtime.
