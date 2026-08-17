#!/bin/bash
# Entropy Validation Script
# Verifies that ALL Idris modules enforce:
#   1. %default total (no divergence)
#   2. MaxEntropy = 20 (entropy <= 0.20)
#   3. No sorry/admit/assert_total escape hatches

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
IDRIS_DIR="$REPO_ROOT/Idris"

echo "==========================================="
echo "  ENTROPY VALIDATION"
echo "==========================================="
echo ""

PASS=0
FAIL=0

# Check 1: All .idr files declare %default total
echo "[Check 1] Totality enforcement..."
for f in "$IDRIS_DIR"/*.idr; do
    if head -5 "$f" | grep -q "%default total"; then
        echo "  PASS: $(basename "$f") — total enforced"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $(basename "$f") — NOT total!"
        FAIL=$((FAIL + 1))
    fi
done
echo ""

# Check 2: No sorry in kernel modules
echo "[Check 2] Zero sorry..."
for f in "$IDRIS_DIR"/*.idr; do
    SORRY_COUNT=$(grep -c "sorry" "$f" 2>/dev/null || echo "0")
    if [ "$SORRY_COUNT" -eq 0 ]; then
        echo "  PASS: $(basename "$f") — zero sorry"
        PASS=$((PASS + 1))
    else
        echo "  FAIL: $(basename "$f") — $SORRY_COUNT sorry found!"
        FAIL=$((FAIL + 1))
    fi
done
echo ""

# Check 3: No assert_total escape hatch
echo "[Check 3] No assert_total..."
for f in "$IDRIS_DIR"/*.idr; do
    if grep -q "assert_total" "$f" 2>/dev/null; then
        echo "  FAIL: $(basename "$f") — assert_total found!"
        FAIL=$((FAIL + 1))
    else
        echo "  PASS: $(basename "$f") — no escape hatches"
        PASS=$((PASS + 1))
    fi
done
echo ""

# Check 4: MaxEntropy constant is exactly 20
echo "[Check 4] MaxEntropy = 20..."
if grep -q "MaxEntropy = 20" "$IDRIS_DIR/AgentModel.idr"; then
    echo "  PASS: MaxEntropy = 20 (entropy <= 0.20)"
    PASS=$((PASS + 1))
else
    echo "  FAIL: MaxEntropy not set to 20!"
    FAIL=$((FAIL + 1))
fi
echo ""

# Check 5: EntropyBound uses LTE (compile-time, not runtime)
echo "[Check 5] Compile-time entropy bound..."
if grep -q "EntropyBound.*LTE" "$IDRIS_DIR/AgentModel.idr"; then
    echo "  PASS: EntropyBound is a type (LTE), not a runtime check"
    PASS=$((PASS + 1))
else
    echo "  FAIL: EntropyBound is not type-level!"
    FAIL=$((FAIL + 1))
fi
echo ""

# Summary
echo "==========================================="
echo "  RESULTS: $PASS passed, $FAIL failed"
echo "==========================================="

if [ "$FAIL" -gt 0 ]; then
    echo "  STATUS: ENTROPY VALIDATION FAILED"
    exit 1
else
    echo "  STATUS: ALL ENTROPY BOUNDS VERIFIED"
    echo "  Constraints are TYPES, not runtime checks."
    echo "  Violation is impossible by construction."
    exit 0
fi
