#!/usr/bin/env bash
# Tighten Mass Action Scheduler source query for monthly employee time card creation.
# Usage: ./scripts/shell/tightenMonthlyTimeCardMasSoql.sh [org-alias]
set -euo pipefail

ORG_ALIAS="${1:-IDHProd}"
CONFIG_NAME="Employee time tracking: Monthly Time Card Creation"
NEW_SOQL="select id, name from user where BusinessSegment__c != null and IsActive = true"

RECORD_ID="$(
  SF_DISABLE_LOG_FILE=true sf data query --target-org "$ORG_ALIAS" --json \
    --query "SELECT Id FROM dca_mass_action__Mass_Action_Configuration__c WHERE Name = '${CONFIG_NAME}' LIMIT 1" \
    | python3 -c "import sys,json; r=json.load(sys.stdin)['result']['records']; print(r[0]['Id'] if r else '')"
)"

if [[ -z "$RECORD_ID" ]]; then
  echo "No Mass Action Configuration named: ${CONFIG_NAME} in org ${ORG_ALIAS}" >&2
  exit 1
fi

SF_DISABLE_LOG_FILE=true sf data update record --target-org "$ORG_ALIAS" \
  --sobject dca_mass_action__Mass_Action_Configuration__c \
  --record-id "$RECORD_ID" \
  --values "dca_mass_action__Source_SOQL_Query__c='${NEW_SOQL}'"

echo "Updated ${CONFIG_NAME} (${RECORD_ID}) in ${ORG_ALIAS}"
