# ROOT CLAIMS (Non-Negotiable Axioms)

Per the HyperKitty Constraint DSL, these are the foundational truths
of this repository. They are enforced by the type system, not by policy.

## Axiom 1: All entropy bounds are compile-time types

```idris
EntropyBound : (n : Nat) -> Type
EntropyBound n = LTE n 20  -- 20 = 0.20 * 100 fixed-point
```

This is NOT a runtime check. The Idris 2 compiler rejects any program
that constructs a value violating this bound. Violation is impossible
by construction — not prevented by monitors, not caught by tests.

## Axiom 2: Active agents must be trusted (no runtime exceptions)

```idris
data Agent : ActiveStatus -> TrustStatus -> Type where
  MkActiveAgent : ... -> Agent Active Trusted
  -- NO constructor for Agent Active Untrusted exists.
```

The type `Agent Active Untrusted` is uninhabited. No value of this type
can be constructed in any Idris 2 program. This is proved by the absence
of a matching constructor — not by a theorem, not by a test.

## Axiom 3: Artifact = Proof (zero sorry by construction)

Every `.idr` file in `/Idris/` is `%default total`. The Idris 2 compiler:
- Rejects non-terminating functions (entropy bound)
- Rejects incomplete pattern matches (no unhandled cases)
- Rejects `sorry` (no unproved obligations)

The compiled artifact IS the proof. If it compiles, it is verified.

## Axiom 4: WORM chain is append-only by construction

```idris
data WORMChain : (length : Nat) -> Type where
  Genesis : WORMChain Z
  Append : AuditEntry -> WORMChain n -> WORMChain (S n)
  -- NO Remove, Modify, or Replace constructor.
```

Deletion is not prevented by access control — it is prevented by the
type system. There is no function that can reduce the chain length.

## Axiom 5: The kernel is the only trust anchor

All mathematical claims from AGI components MUST pass through
`Reasoning_IDL.verifyClaim`. Direct kernel access from untyped code
is structurally impossible (no import path exists outside Idris 2).

---

These axioms are not policies. They are types. They cannot be violated
without changing the source code and re-compiling — at which point the
CI pipeline catches the violation before it merges.
