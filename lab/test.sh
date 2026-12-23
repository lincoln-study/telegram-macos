#!/usr/bin/env bash
set -uo pipefail
mkdir -p result
result=$PWD/result
cd client
[ -d Tests ] || { echo "no tests in this tree"; exit 0; }
. ../lab/env.sh
if command -v cygpath > /dev/null; then cp host/gpui/target/release/loom_gpui.dll "$(cygpath -u "$(swift build --show-bin-path)")/"; fi
timeout 600 swift test --skip-build > "$result/test.txt" 2>&1
code=$?
grep -E "error:|failed|Executed|passed \(|warning: " "$result/test.txt" | tail -80
[ $code -eq 0 ] || tail -40 "$result/test.txt"
echo "exit $code"
exit $code
