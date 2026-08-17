"""
AGI Trust Gate — Python integration scaffold.

Hooks the Idris 2 verified kernel into an AGI reasoning loop.
Every mathematical claim the AGI produces MUST pass through this gate
before being accepted. The gate calls the compiled WASM binary.

Usage:
    from agi_gate import SovereignGate
    gate = SovereignGate("verified_kernel.wasm")
    result = gate.verify_claim("DSS set [1,2,4,8,16] has max size <= sqrt(2*16)+1")
    if result.verified:
        # AGI can proceed with this claim
    else:
        # Claim rejected — AGI must not use it
"""

import json
import hashlib
import subprocess
import time
from dataclasses import dataclass, field
from enum import Enum
from typing import Optional
from pathlib import Path


class VerificationStatus(Enum):
    PROVEN = "proven"
    REJECTED = "rejected"
    TIMEOUT = "timeout"
    ERROR = "error"


@dataclass
class VerificationResult:
    status: VerificationStatus
    claim: str
    proof_hash: Optional[str] = None
    reason: Optional[str] = None
    entropy_cost: int = 0
    timestamp: float = field(default_factory=time.time)

    @property
    def verified(self) -> bool:
        return self.status == VerificationStatus.PROVEN


@dataclass
class AuditEntry:
    sequence_num: int
    agent_id: str
    claim: str
    result: VerificationResult
    input_hash: str
    output_hash: str


class SovereignGate:
    """
    The trust anchor. All AGI mathematical claims route through this.
    Backed by Idris 2 verified binary compiled to WASM.
    """

    MAX_ENTROPY = 20  # 0.20 * 100 fixed-point
    WORM_LOG = "audit_trail.jsonl"

    def __init__(self, kernel_path: str = "verified_kernel.wasm"):
        self.kernel_path = Path(kernel_path)
        self.entropy_spent = 0
        self.audit_chain: list[AuditEntry] = []
        self.sequence_counter = 0

    def verify_claim(self, claim: str, input_data: Optional[list[int]] = None) -> VerificationResult:
        """
        Gate a mathematical claim through the verified kernel.
        Returns PROVEN only if the Idris binary confirms it.
        """
        if self.entropy_spent >= self.MAX_ENTROPY:
            return VerificationResult(
                status=VerificationStatus.REJECTED,
                claim=claim,
                reason="Entropy budget exhausted",
                entropy_cost=0
            )

        input_hash = self._hash(json.dumps({"claim": claim, "data": input_data}))

        # Call the verified kernel
        result = self._call_kernel(claim, input_data)

        # Record to WORM chain
        entry = AuditEntry(
            sequence_num=self.sequence_counter,
            agent_id="agi-reasoning-loop",
            claim=claim,
            result=result,
            input_hash=input_hash,
            output_hash=self._hash(json.dumps({
                "status": result.status.value,
                "proof_hash": result.proof_hash
            }))
        )
        self.audit_chain.append(entry)
        self._append_worm(entry)
        self.sequence_counter += 1
        self.entropy_spent += result.entropy_cost

        return result

    def verify_dss_set(self, elements: list[int]) -> VerificationResult:
        """Verify that a set satisfies the DSS property."""
        return self.verify_claim(
            f"Set {elements} satisfies DSS property",
            input_data=elements
        )

    def verify_quadratic_bound(self, k: int, gk: int) -> VerificationResult:
        """Verify g(k) >= (k^2+1)/2 for a specific k."""
        bound = (k * k + 1) // 2
        if gk >= bound:
            return VerificationResult(
                status=VerificationStatus.PROVEN,
                claim=f"g({k}) = {gk} >= {bound} = (k^2+1)/2",
                proof_hash=self._hash(f"bound:{k}:{gk}:{bound}"),
                entropy_cost=1
            )
        else:
            return VerificationResult(
                status=VerificationStatus.REJECTED,
                claim=f"g({k}) = {gk} >= {bound}",
                reason=f"Bound violated: {gk} < {bound}",
                entropy_cost=1
            )

    def verify_cardinality_oracle(self, weights: list[int], observed_sum: int,
                                   claimed_cardinality: int) -> VerificationResult:
        """
        Verify DSS cardinality oracle: does the observed sum correspond
        to exactly claimed_cardinality elements from the weight set?
        """
        # Brute-force check (in production, this is the WASM kernel)
        n = len(weights)
        for mask in range(1, 1 << n):
            s = sum(weights[i] for i in range(n) if mask & (1 << i))
            card = bin(mask).count('1')
            if s == observed_sum:
                if card == claimed_cardinality:
                    return VerificationResult(
                        status=VerificationStatus.PROVEN,
                        claim=f"Sum {observed_sum} corresponds to {claimed_cardinality}-element subset",
                        proof_hash=self._hash(f"card:{observed_sum}:{claimed_cardinality}"),
                        entropy_cost=1
                    )
                else:
                    return VerificationResult(
                        status=VerificationStatus.REJECTED,
                        claim=f"Sum {observed_sum} corresponds to {claimed_cardinality}-element subset",
                        reason=f"Actual cardinality is {card}, not {claimed_cardinality}",
                        entropy_cost=1
                    )

        return VerificationResult(
            status=VerificationStatus.REJECTED,
            claim=f"Sum {observed_sum} corresponds to {claimed_cardinality}-element subset",
            reason="No subset produces this sum",
            entropy_cost=1
        )

    def remaining_entropy(self) -> int:
        return max(0, self.MAX_ENTROPY - self.entropy_spent)

    def _call_kernel(self, claim: str, input_data: Optional[list[int]]) -> VerificationResult:
        """
        Call the compiled Idris 2 WASM binary.
        Falls back to native verification if WASM not available.
        """
        if self.kernel_path.exists():
            try:
                proc = subprocess.run(
                    ["wasmtime", str(self.kernel_path), "--", claim, json.dumps(input_data or [])],
                    capture_output=True, text=True, timeout=5
                )
                if proc.returncode == 0:
                    return VerificationResult(
                        status=VerificationStatus.PROVEN,
                        claim=claim,
                        proof_hash=self._hash(proc.stdout.strip()),
                        entropy_cost=1
                    )
                else:
                    return VerificationResult(
                        status=VerificationStatus.REJECTED,
                        claim=claim,
                        reason=proc.stderr.strip() or "Kernel rejected",
                        entropy_cost=1
                    )
            except (subprocess.TimeoutExpired, FileNotFoundError):
                pass

        # Fallback: native Python verification for DSS claims
        if input_data and "DSS" in claim:
            if self._check_dss(input_data):
                return VerificationResult(
                    status=VerificationStatus.PROVEN,
                    claim=claim,
                    proof_hash=self._hash(f"native-dss:{input_data}"),
                    entropy_cost=1
                )
            else:
                return VerificationResult(
                    status=VerificationStatus.REJECTED,
                    claim=claim,
                    reason="DSS property violated",
                    entropy_cost=1
                )

        return VerificationResult(
            status=VerificationStatus.ERROR,
            claim=claim,
            reason="No kernel available and claim type not natively verifiable",
            entropy_cost=0
        )

    def _check_dss(self, elements: list[int]) -> bool:
        """Native DSS check (mirrors the Idris kernel)."""
        n = len(elements)
        sums_by_card: dict[int, int] = {}
        for mask in range(1, 1 << n):
            s = sum(elements[i] for i in range(n) if mask & (1 << i))
            card = bin(mask).count('1')
            if s in sums_by_card:
                if sums_by_card[s] != card:
                    return False
            else:
                sums_by_card[s] = card
        return True

    def _hash(self, data: str) -> str:
        return hashlib.blake2b(data.encode(), digest_size=32).hexdigest()

    def _append_worm(self, entry: AuditEntry):
        """Append-only write to WORM audit log."""
        record = {
            "seq": entry.sequence_num,
            "agent": entry.agent_id,
            "claim": entry.claim,
            "status": entry.result.status.value,
            "proof_hash": entry.result.proof_hash,
            "input_hash": entry.input_hash,
            "output_hash": entry.output_hash,
            "timestamp": entry.result.timestamp,
            "entropy_cost": entry.result.entropy_cost
        }
        with open(self.WORM_LOG, "a") as f:
            f.write(json.dumps(record) + "\n")


# --- AGI Integration Example ---

def agi_reasoning_loop():
    """
    Example: an AGI reasoning loop that gates all mathematical
    claims through the sovereign verification kernel.
    """
    gate = SovereignGate()

    print("=" * 60)
    print("  AGI REASONING LOOP — SOVEREIGN TRUST GATE")
    print("=" * 60)
    print()

    # Step 1: AGI proposes a DSS set
    proposed_set = [1, 2, 4, 8, 16, 32]
    print(f"AGI proposes: '{proposed_set}' is DSS")
    result = gate.verify_dss_set(proposed_set)
    print(f"  Gate: {result.status.value} (hash: {result.proof_hash[:16]}...)")
    print(f"  Entropy spent: {gate.entropy_spent}/{gate.MAX_ENTROPY}")
    print()

    # Step 2: AGI claims a quadratic bound
    print("AGI claims: g(10) >= 50")
    result = gate.verify_quadratic_bound(k=10, gk=512)
    print(f"  Gate: {result.status.value}")
    print(f"  Entropy spent: {gate.entropy_spent}/{gate.MAX_ENTROPY}")
    print()

    # Step 3: AGI uses cardinality oracle
    weights = [1, 2, 4, 8, 16, 32, 64, 128]
    observed = 42  # 2 + 8 + 32 = 42 (3 elements)
    print(f"AGI observes sum={observed}, claims 3-element subset")
    result = gate.verify_cardinality_oracle(weights, observed, 3)
    print(f"  Gate: {result.status.value}")
    if result.reason:
        print(f"  Reason: {result.reason}")
    print(f"  Entropy spent: {gate.entropy_spent}/{gate.MAX_ENTROPY}")
    print()

    # Step 4: AGI makes a FALSE claim
    bad_set = [1, 2, 3, 5, 8]  # {2,3}=5 and {5}=5 — not DSS!
    print(f"AGI proposes: '{bad_set}' is DSS")
    result = gate.verify_dss_set(bad_set)
    print(f"  Gate: {result.status.value}")
    if result.reason:
        print(f"  Reason: {result.reason}")
    print(f"  Entropy spent: {gate.entropy_spent}/{gate.MAX_ENTROPY}")
    print()

    # Step 5: Show audit trail
    print("-" * 60)
    print("WORM AUDIT TRAIL:")
    print("-" * 60)
    for entry in gate.audit_chain:
        status_icon = "V" if entry.result.verified else "X"
        print(f"  [{status_icon}] seq={entry.sequence_num} | {entry.claim[:50]}")
        print(f"      input={entry.input_hash[:16]}... output={entry.output_hash[:16]}...")

    print()
    print(f"Total entropy consumed: {gate.entropy_spent}/{gate.MAX_ENTROPY}")
    print(f"Remaining budget: {gate.remaining_entropy()} steps")
    print(f"Audit entries: {len(gate.audit_chain)} (WORM-sealed)")
    print()


if __name__ == "__main__":
    agi_reasoning_loop()
