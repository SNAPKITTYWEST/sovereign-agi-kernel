# FORBIDDEN ZONES

Per the Sovereign Trust Deed and HyperKitty Constraint DSL:

## What is forbidden and why

| Path | Violation | Reason |
|------|-----------|--------|
| `/models/` | Unverifiable weights | STATIC_DECLARATION_ONLY — all constraints must be types, not learned parameters |
| `/data/` | External datasets | Local_First_Sovereign_OS requires air-gapped builds. External data breaks sovereignty |
| `/scripts/*.py` calling kernel directly | Untyped access | Refinement predicates require Idris 2 type system. Python/JS bypass invalidates proofs |
| Untyped code importing `FlightKernel` directly | Flight gate bypass | All flight requests MUST route through `FlightGate.idr`. Direct access bypasses envelope protection and WORM audit |
| Manually constructing `FlightState` with unchecked bounds | Envelope violation | Use only the verified constructors — out-of-envelope states are uninhabited by design |
| `sorry` in kernel modules | Incomplete proof | ValidationProof == true requires zero sorry. Any sorry = untrusted artifact |
| `assert_total` in kernel | Escape hatch | Totality is the entropy bound. assert_total circumvents it |
| `%partial` anywhere | Divergence risk | Entropy <= 0.20 means termination is guaranteed. Partiality violates this |

## Enforcement

These zones are enforced by:
1. `CI_SOVEREIGN.yml` — forbidden_check stage rejects PRs
2. Idris 2 compiler — rejects non-total, over-entropy constructions
3. Docker `--network=none` — no external data can enter during build

## The Rule

> All constraints must be TYPES, not runtime checks.
> All builds must be AIR-GAPPED after initial image pull.
> All proofs must have ZERO sorry.
> Violations invalidate `ValidationProof == true`.

If you need neural network weights, learned parameters, or external data:
they live OUTSIDE this repository, in unverified components that MUST
call through `Reasoning_IDL.idr` to access the kernel.

The kernel verifies. It does not learn. It does not guess. It proves.
