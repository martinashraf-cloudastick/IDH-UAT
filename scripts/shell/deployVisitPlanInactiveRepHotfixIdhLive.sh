#!/usr/bin/env bash
# Hotfix: inactive rep visit owner fallback for idhLIVE (production).
#
# Auth (pick one):
#   Cloud Agent secret SFDX_AUTH_URL = full force://... URL (runtime secret in dashboard)
#   Or local: sf org login web --alias idhLIVE --instance-url https://idhcorp.my.salesforce.com
#
# Usage:
#   ./scripts/shell/deployVisitPlanInactiveRepHotfixIdhLive.sh [ORG_ALIAS]
#
set -euo pipefail

ORG_ALIAS="${1:-idhLIVE}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$REPO_ROOT"

if command -v sf >/dev/null 2>&1; then
  SF="$(command -v sf)"
elif [[ -x "${REPO_ROOT}/node_modules/.bin/sf" ]]; then
  SF="${REPO_ROOT}/node_modules/.bin/sf"
else
  echo "Salesforce CLI not found. Install sf globally or run: npm install @salesforce/cli@2 --no-save" >&2
  exit 1
fi

ensure_org_auth() {
  if "${SF}" org display --target-org "${ORG_ALIAS}" >/dev/null 2>&1; then
    return 0
  fi
  if [[ -z "${SFDX_AUTH_URL:-}" ]]; then
    echo "No org alias ${ORG_ALIAS} and SFDX_AUTH_URL is not set." >&2
    echo "Add production auth URL as a Cloud Agent runtime secret named SFDX_AUTH_URL, then start a new agent run." >&2
    exit 1
  fi
  echo "==> Authorizing ${ORG_ALIAS} from SFDX_AUTH_URL"
  printf '%s' "${SFDX_AUTH_URL}" | "${SF}" org login sfdx-url \
    --alias "${ORG_ALIAS}" \
    --sfdx-url-stdin \
    --set-default
}

ensure_org_auth

echo "==> Deploying visit plan inactive-rep hotfix to ${ORG_ALIAS}"
"${SF}" project deploy start \
  --target-org "${ORG_ALIAS}" \
  --manifest manifest/visitPlanInactiveRepHotfix.xml \
  --test-level RunSpecifiedTests \
  --tests VisitPlanApprovalVisitQueueableTest \
  --wait 30

echo "==> Done."