#!/bin/bash
# Verifies every log against its digest, and the digest chain itself.
source "$(dirname "$0")/env.sh"
mkdir -p .work/verify && cd .work/verify
prev="GENESIS"; ok=1
for i in 1 2 3; do
  aws $EP s3api get-object --bucket $BUCKET --key digests/digest-$i.json d$i.json >/dev/null
  v=$(sed 's/.*"version":"\([^"]*\)".*/\1/' d$i.json)
  want=$(sed 's/.*"sha256":"\([^"]*\)".*/\1/' d$i.json)
  link=$(sed 's/.*"previous_digest_sha256":"\([^"]*\)".*/\1/' d$i.json)
  [ "$link" = "$prev" ] && c="chain OK" || { c="CHAIN BROKEN"; ok=0; }
  aws $EP s3api get-object --bucket $BUCKET --key logs/log-$i.json --version-id "$v" orig$i.json >/dev/null
  [ "$(sha256sum orig$i.json | cut -d' ' -f1)" = "$want" ] && o="original intact" || { o="ORIGINAL ALTERED"; ok=0; }
  aws $EP s3api get-object --bucket $BUCKET --key logs/log-$i.json cur$i.json >/dev/null
  [ "$(sha256sum cur$i.json | cut -d' ' -f1)" = "$want" ] && cur="current matches" || { cur="CURRENT VERSION DIFFERS (overwrite detected)"; ok=0; }
  printf 'log-%s: %s | %s | %s\n' "$i" "$c" "$o" "$cur"
  prev=$(sha256sum d$i.json | cut -d' ' -f1)
done
[ $ok = 1 ] && echo "RESULT: all evidence verified" || echo "RESULT: tampering detected"
