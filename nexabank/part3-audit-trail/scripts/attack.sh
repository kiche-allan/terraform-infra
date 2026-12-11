#!/bin/bash
# Tries to destroy or alter the evidence. Each attempt should fail or be detected.
source "$(dirname "$0")/env.sh"
V1=$(aws $EP s3api list-object-versions --bucket $BUCKET --prefix logs/log-1.json --query 'Versions[-1].VersionId' --output text)
try() { echo "== $1"; out=$(eval "$2" 2>&1) && echo "SUCCEEDED ${out:0:120}" || echo "REFUSED: $(echo "$out" | tail -1 | cut -c1-160)"; echo; }

try "A. Delete the locked version of log-1" \
  "aws $EP s3api delete-object --bucket $BUCKET --key logs/log-1.json --version-id $V1"
try "B. Delete it with --bypass-governance-retention" \
  "aws $EP s3api delete-object --bucket $BUCKET --key logs/log-1.json --version-id $V1 --bypass-governance-retention"
try "C. Shorten retention to expire now" \
  "aws $EP s3api put-object-retention --bucket $BUCKET --key logs/log-1.json --version-id $V1 --retention Mode=COMPLIANCE,RetainUntilDate=2026-12-08T00:00:00Z"
try "D. Downgrade the object to GOVERNANCE mode" \
  "aws $EP s3api put-object-retention --bucket $BUCKET --key logs/log-1.json --version-id $V1 --retention Mode=GOVERNANCE,RetainUntilDate=2030-01-01T00:00:00Z --bypass-governance-retention"
echo '{"batch":2,"events":[{"actor":"ops-user-2","action":"UpdateTransactionLimit","old":50000,"new":55000}]}' > .work/forged.json
try "E. Overwrite log-2 with a forged version (hide the real limit change)" \
  "aws $EP s3api put-object --bucket $BUCKET --key logs/log-2.json --body .work/forged.json"
