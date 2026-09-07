#!/usr/bin/env bash
# Remove visit-planning metadata from idh-dev before sandbox refresh (optional pre-step).
# Note: Tooling API cannot delete CustomObject rows; use sandbox refresh for ghost cleanup.
#
# Usage: ./scripts/shell/cleanupGhostMetadataIdhDev.sh idh-dev
#
set -euo pipefail

ORG_ALIAS="${1:-idh-dev}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$REPO_ROOT"

echo "==> Removing visit-planning metadata from ${ORG_ALIAS} (purge on delete)"
sf project deploy start \
  --target-org "${ORG_ALIAS}" \
  --manifest manifest/package-empty.xml \
  --post-destructive-changes manifest/destructiveChanges.xml \
  --purge-on-delete \
  --wait 20

echo "Done. Ghost Tooling rows may remain until sandbox refresh completes."
