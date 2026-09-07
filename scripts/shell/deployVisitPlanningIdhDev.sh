#!/usr/bin/env bash
# Post-sandbox-refresh deploy for visit planning on idh-dev.
# Run after devm sandbox refresh completes and you re-authenticate.
#
# Usage:
#   sf org login web --alias idh-dev --instance-url https://idhcorp--devm.sandbox.my.salesforce.com
#   ./scripts/shell/deployVisitPlanningIdhDev.sh idh-dev
#
set -euo pipefail

ORG_ALIAS="${1:-idh-dev}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$REPO_ROOT"

echo "==> Deploying visit planning to ${ORG_ALIAS}"
sf project deploy start \
  --target-org "${ORG_ALIAS}" \
  --manifest manifest/visitMonthlyPlanning.xml \
  --wait 25

echo ""
echo "==> Verifying Assigned_User_Visits__c fields"
sf data query --target-org "${ORG_ALIAS}" \
  --query "SELECT QualifiedApiName FROM FieldDefinition WHERE EntityDefinition.QualifiedApiName = 'Assigned_User_Visits__c' AND QualifiedApiName LIKE '%__c'"

echo ""
echo "==> Verifying Visit_Plan__c fields"
sf data query --target-org "${ORG_ALIAS}" \
  --query "SELECT QualifiedApiName FROM FieldDefinition WHERE EntityDefinition.QualifiedApiName = 'Visit_Plan__c' AND QualifiedApiName LIKE '%__c'"

echo ""
echo "==> Running Apex tests"
sf apex run test \
  --target-org "${ORG_ALIAS}" \
  --tests VisitPlanMagoServiceTest,VisitMonthlyPlanningTest \
  --result-format human \
  --wait 10

echo ""
echo "==> Assign permission set to a rep (example - update user id):"
echo "sf org assign permset --name Visit_Monthly_Planning --target-org ${ORG_ALIAS} --on-behalf-of <USER_ID>"
