# Lean0 self-test certificate

The fixtures come from Lean0 revision `cdd92e63a8986c6f0860113a5ee90095bdc58441`. The `mm0kit` example `selftest` reads `spec/lean.mm0` and emits the public MM0 statement stream and its MMB certificate. Lean0's mm0kit is licensed under Apache-2.0.

For offline generation, a temporary copy of mm0kit used the cached num-bigint 0.4.6 and Rust's standard hash maps and hasher. The upstream example, specification, and certificate encoding were used as supplied. The regression test pins the uncompressed certificate hash and checks the binary proof stream.

Uncompressed SHA-256 values

- MMB certificate: `56b8e3f19420ab955ad8fa4f31eb426c670208e5e7462b220e6754237ac0b6b5`
- Companion MM0: `04a9e3652778fb48764b2c7a1d30eb3154afdc65716cfdfb305a346cf23ef6b0`

## Lean 4 export of `Eq.symm`

The `lean0-eqsymm` pair is generated from the `Eq.symm` export and its
dependencies. It uses the same Lean0 revision and Lean 4 v4.35.0 with
lean4export revision `5a9a355dc6c5fd82b69058d433e2ae2e8dfbf8fe`.
From Lean0's `tests/lake` directory, build `Demo` and run
`lake exe lean4export Demo -- Eq.symm`. Feed that output to
`lean0 gen eqsymm.ndjson out eqsymm`. The fixture uses the companion
statement stream from `lean0 joined out/eqsymm.mm0`. The temporary
Darwin build of Lean0 disabled the glibc-only allocator diagnostic.

Uncompressed SHA-256 values

- MMB certificate: `a615dcf396d2fb353591b4ef79657a42c8e4429f066f1bf611da4c5a3e07a559`
- Joined MM0: `76dd368b2b0bd37729514f87c539f447e27f3d862ff5806f87fff789aef8b03a`
