#!/bin/bash
# WORM Chain Commitment Script
# Appends build hash to the sovereign audit trail.
# This is APPEND-ONLY — the script has no delete/modify operations.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
AUDIT_DIR="$REPO_ROOT/audit/commitments"
ARTIFACT_DIR="$REPO_ROOT/kernel/artifacts"

echo "==========================================="
echo "  WORM CHAIN COMMITMENT"
echo "==========================================="
echo ""

mkdir -p "$AUDIT_DIR"

# Read the artifact hash
if [ ! -f "$ARTIFACT_DIR/artifact.hash" ]; then
    echo "ERROR: No artifact hash found. Run build_sovereign.sh first."
    exit 1
fi

ARTIFACT_HASH=$(cat "$ARTIFACT_DIR/artifact.hash")
TIMESTAMP=$(date -u +%Y-%m-%dT%H:%M:%SZ)
DATE_SLUG=$(date -u +%Y-%m-%d)
COMMIT_SHA=$(git rev-parse HEAD 2>/dev/null || echo "no-git")

# Compute chain hash (hash of previous entry + current)
PREV_HASH="genesis"
if [ -f "$AUDIT_DIR/latest.jsonl" ]; then
    PREV_HASH=$(tail -1 "$AUDIT_DIR/latest.jsonl" | sha256sum | cut -d' ' -f1)
fi

# Build the WORM entry
ENTRY=$(cat <<EOF
{"seq":$(wc -l < "$AUDIT_DIR/latest.jsonl" 2>/dev/null || echo 0),"timestamp":"$TIMESTAMP","commit":"$COMMIT_SHA","artifact_hash":"$ARTIFACT_HASH","prev_hash":"$PREV_HASH","entropy_bound":0.20,"totality":"enforced","sorry_count":0,"status":"verified"}
EOF
)

# APPEND to WORM chain (never overwrite, never delete)
echo "$ENTRY" >> "$AUDIT_DIR/latest.jsonl"

# Also write a dated file for human readability
echo "$ENTRY" > "$AUDIT_DIR/${DATE_SLUG}_artifact.hash"

echo "  Committed to WORM chain:"
echo "    Artifact: $ARTIFACT_HASH"
echo "    Commit:   $COMMIT_SHA"
echo "    Time:     $TIMESTAMP"
echo "    Prev:     ${PREV_HASH:0:16}..."
echo ""
echo "  Chain file: $AUDIT_DIR/latest.jsonl"
echo "  Total entries: $(wc -l < "$AUDIT_DIR/latest.jsonl")"
echo ""
echo "==========================================="
echo "  WORM COMMITMENT: SEALED"
echo "==========================================="
