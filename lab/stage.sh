#!/usr/bin/env bash
# Stages the tree. Hunks that do not fit the public iOS sources are listed instead of stopping the run.
set -euo pipefail
mkdir -p bin work result
printf '#!/bin/sh\n/usr/bin/patch "$@" || echo "patch left rejects"\n' > bin/patch
chmod +x bin/patch
# The public sources read the API credentials from the environment, the script expects literals. A sample run needs no real ones.
sed -i -E '/apiId:Int32/{n;s/return .*/return 9/};/apiHash:String/{n;s/return .*/return "0"/}' packages/ApiCredentials/Sources/ApiCredentials/Config.swift
grep -n -A1 'apiId:Int32\|apiHash:String' packages/ApiCredentials/Sources/ApiCredentials/Config.swift
PATH="$PWD/bin:$PATH" python3 -B tools/portable-client/stage.py work
rejected=$(find work/tree -name '*.rej' | sort)
if [ -n "$rejected" ]; then
  echo "::group::rejects"
  for file in $rejected; do echo "=== $file"; cat "$file"; done
  echo "::endgroup::"
  find work/tree \( -name '*.rej' -o -name '*.orig' \) -delete
fi
# The public printOpenFiles differs from the pinned one, whose body the patch removes.
python3 -B - <<'END'
import pathlib, re
file = pathlib.Path('work/tree/Sources/Postbox/TimeBasedCleanup.swift')
text, count = re.subn(r'(public func printOpenFiles\(\) \{\n).*?^\}\n', r'\1}\n', file.read_text(), flags=re.S | re.M)
assert count == 1
file.write_text(text)
END
du -sh work/tree
tar -C work -czf tree.tar.gz tree
ls -l tree.tar.gz
