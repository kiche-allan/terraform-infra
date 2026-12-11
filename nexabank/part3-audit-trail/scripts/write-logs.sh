#!/bin/bash
# Writes 3 audit log batches and a hash-chained digest for each (CloudTrail-style).
source "$(dirname "$0")/env.sh"
set -e
mkdir -p .work && cd .work
prev="GENESIS"
for i in 1 2 3; do
  cat > log-$i.json <<JSON
{"batch":$i,"events":[{"time":"2026-12-08T10:0$i:00Z","actor":"ops-user-$i","action":"UpdateTransactionLimit","account":"KE-ACC-00$i","old":50000,"new":150000}]}
JSON
  vid=$(aws $EP s3api put-object --bucket $BUCKET --key logs/log-$i.json --body log-$i.json --query VersionId --output text)
  h=$(sha256sum log-$i.json | cut -d' ' -f1)
  printf '{"log":"logs/log-%s.json","version":"%s","sha256":"%s","previous_digest_sha256":"%s"}' "$i" "$vid" "$h" "$prev" > digest-$i.json
  aws $EP s3api put-object --bucket $BUCKET --key digests/digest-$i.json --body digest-$i.json >/dev/null
  prev=$(sha256sum digest-$i.json | cut -d' ' -f1)
  echo "Wrote log-$i (version $vid) + digest-$i"
done
echo
echo "Retention on log-1:"
aws $EP s3api get-object-retention --bucket $BUCKET --key logs/log-1.json --output text
