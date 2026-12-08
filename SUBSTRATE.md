# KL1 as a substrate for provers, the way ML is

See the [implementation roadmap](IMPLEMENTATION-PLAN.md) for dependencies, acceptance gates, and the CHR, abductive, and inductive logic programming tracks.

ML was designed as the *metalanguage* of LCF. The kernel could be small because the language
enforced the invariant: a `thm` could only be built by the kernel. This note says what that
takes and how to give KL1 the same role. Companion to `ITP-PLAN.md`, which assumes it.

## 1. What ML provides, and what KL1 has today

| ML gives a prover author | KL1 today | Provide it by |
|---|---|---|
| **Abstract types** (`thm` unforgeable) | none; any code can build any term | static signature sealing in a typed front end (§3) |
| **Static type safety** | none; wrong-shaped data is a run-time crash or a silent hang | HM type inference + exhaustiveness check in the front end |
| **Exceptions** | none; a failed goal aborts the program | `ok(V) | exn(E)` results (§2) |
| **Higher-order functions** (tactics, tacticals) | no closures | closure conversion to `clo(Tag,Env)` + generated `apply` (§2) |
| **References / state** | none (single assignment) | a threaded *world token* (§2) |
| **Strict, sequential evaluation** | body goals run in any order | token threading orders effects; pure code stays free to run concurrently |
| **Datatypes, pattern matching** | yes (untyped) | typed `datatype`, exhaustiveness-checked match |
| **Modules, functors** | `:- module` only; no interfaces | ML-style structures and signatures, opaque ascription |
| **Bignums, strings, hash tables** | 60-bit integers that wrap silently | portable KL1 data structures (§5) |

Three of those are properties of *the language*, not libraries: sealing, type safety, and
exhaustiveness. They cannot be added by discipline inside raw KL1, because raw KL1 can always
forge a value. They have to be enforced by a compiler, and only compiler output (plus a small
audited runtime) may be linked into a prover.

## 2. The translation scheme (validated)

`spike/mlstyle.kl1` is a hand-compiled program in the proposed scheme. It runs under the port
and prints `-1, 5, 1, 2, [12,22,32], uncaught div`, with the last statement never executing.
The ML source it implements (refs, `try`/`raise`, a closure passed to `map`, sequencing) is in
the file header.

| ML construct | KL1 encoding |
|---|---|
| value | ints, lists, constructor terms |
| `raise E` / `try .. with` | partial calls return `ok(V)` or `exn(E)`; handlers match on it; propagation is a clause per call site |
| `ref`, `!`, `:=`, `print` | one *world token* `w(NextRef, Store, Out)` passed into and out of every effectful call. A call cannot begin until its input world exists, so effects are ordered even though KL1 bodies are not. The store is the persistent trie from `subst.kl1` |
| sequencing `e1; e2` | `seq(R1, Continuation, W1, W, R)`: stop at the first `exn`, otherwise run the continuation |
| `fun x -> ..` capturing variables | `clo(Tag, Env)`; one generated `apply/5` clause per lambda (defunctionalisation) |
| pure function | no world argument, so independent calls run concurrently for free |

Two consequences worth stating:

* **Compiled code cannot deadlock or fail.** Every output variable is bound exactly once on
  every path, by construction. That is the property KL1 programmers normally get only by care.
* **A free effect analysis.** Functions that take no world and cannot raise need no `ok/exn`
  wrapping and no token. Without that optimisation the scheme is correct but slow; it is
  the first thing to measure.

## 3. The language ("KML")

Not a change to KL1, but a typed language that compiles to it:

* ML core: Hindley–Milner inference, `datatype`, records, `match` with exhaustiveness
  (a missing case is a compile error, which also closes the silent-clause-deletion hole at
  the source level), `let rec`, exceptions, refs.
* **Modules with opaque signatures.** `structure Kernel :> KERNEL` hides `thm`; the compiler
  rejects any client that constructs one. This is the LCF guarantee, enforced statically.
* **Whole-program rule.** All code in a prover is KML-generated; hand-written KL1 is allowed
  only in the audited runtime. A build that links a stray KL1 file fails.
* **KL1-native features, typed.** Logic variables as `'a promise`, streams, and processes,
  with a mode discipline (each variable has one writer; the write end is linear, the read end
  is copyable). This is the idea behind Ueda's Moded Flat GHC; it is what makes concurrency
  *safe* in the typed language instead of an escape hatch.
* **Effect types** distinguish pure (parallelisable) from effectful (sequenced) functions,
  and drive the optimisation in §2.

What KL1 adds beyond ML: `par`/`race` combinators, and tacticals whose branches run
concurrently. A concurrent LCF, with the kernel still sequential and sealed.

## 4. Bootstrapping

Write the KML compiler and reference interpreter in portable KL1. Start with a ground AST fixture format and lower it to portable KL1. Add the ML-like parser over portable input sequences once the core agrees with the interpreter. Keep this compiler as the bootstrap when a KML self-hosted compiler is ready.

## 5. Portable runtime

Implement exact integers with bounded limbs, strings with portable sequences, persistent tables with explicit data structures, and reference state with store passing. Run the same KL1 fixtures on KLIC and on FGCS as its required features land. KML signature sealing and control of compiler link inputs enforce abstraction.

## 6. Trust

As with ML, the compiler and runtime join the trusted base, and the prover kernel written in
KML is small on top of them. To keep the base honest: type-soundness property tests
(well-typed programs never reach a stuck KL1 state), **translation validation** (a reference
KML interpreter and the compiled program must agree on a test corpus), the strict build gate,
and a generated trust report listing the compiler, runtime, target KL1 implementation versions.

## 7. Milestones

| M | Deliver | Acceptance |
|---|---------|------------|
| M0 | the spike (done) | `spike/mlstyle.kl1` runs; scheme documented |
| M1 | untyped core compiler (host: portable KL1): functions, datatypes, match, exceptions, refs, closures, world token | the spike's source compiles to equivalent output; a test corpus of ~50 programs agrees with a reference interpreter |
| M2 | portable KL1 runtime for exact integers, strings, and tables | large integer fixtures agree across target word sizes |
| M3 | HM types, exhaustiveness, effect inference; skip wrapping for pure total code | ill-typed and non-exhaustive programs rejected; benchmark shows the wrapping overhead removed |
| M4 | modules, signatures, opaque ascription | a client constructing a sealed `thm` is a compile error |
| M5 | **Acceptance test:** port a small LCF kernel (HOL Light's, ~1k lines of OCaml) | the kernel compiles; derives the standard theorems; forging a theorem fails to compile |
| M6 | typed promises/streams/processes with modes; `par`, `race` | a parallel tactical runs; mode violations rejected |
| M7 | the ITP plan proper: Metamath checker, tactics, oracles written in KML | per `ITP-PLAN.md` |

## 8. Risks

* **Overhead.** `ok/exn` and world-passing cost something; the effect analysis (M3) is the
  mitigation and must be measured before any larger commitment.
* **Order of pure evaluation.** Pure KL1 goals may run in any order, so when several pure
  calls could raise, *which* exception wins is unspecified. Fix the semantics as "an
  exception", as Haskell does; sequence explicitly where it matters.
* **Closures and separate compilation.** Defunctionalisation wants whole-program knowledge;
  KLIC modules compile separately. Start with whole-program output and explicit closure dispatch.
* **KLIC maintenance.** The compiler and runtime are 1990s C with warnings under modern
  clang; every guarantee above rests on them.
* **Scope.** This is a language implementation, not a library. M1 to M5 is the real cost;
  M0 only shows the target is reachable.
