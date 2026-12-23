#!/usr/bin/env bash
# Tests the touched packages that build on Linux: lab/packages names them, one a line
set -uo pipefail
code=0
bash lab/pending.sh
for path in packages/Loom; do for try in 1 2 3; do git submodule update --init --depth 1 -- $path && break; sleep 10; done; done
while read -r name; do
  [ -n "$name" ] || continue
  echo "== $name"
  timeout 1500 swift test --package-path "packages/$name" > /tmp/$name.txt 2>&1 || { code=1; tail -30 /tmp/$name.txt; }
  grep -E "error|warning: |failed|passed \(|Executed" /tmp/$name.txt | sort -u | tail -60
done < lab/packages
exit $code
