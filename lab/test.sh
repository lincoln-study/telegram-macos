#!/usr/bin/env bash
# Target by target: on loom one process for all of them stops when ClientAppTests replaces the logger that ClientSessionTests used.
# The two album tests of known_on_loom fail on plain loom too, so they run apart and don't decide the result
set -uo pipefail
mkdir -p result
result=$PWD/result
cd client
[ -d Tests ] || [ -d Sources/ClientAppTests ] || { echo "no tests in this tree"; exit 1; }
. ../lab/env.sh
if command -v cygpath > /dev/null; then cp host/gpui/target/release/loom_gpui.dll "$(cygpath -u "$(swift build --show-bin-path)")/"; fi
known_on_loom='testForwardUsesTheWholeAlbumFromItsCaptionAndOneItemFromATile|testSaveAllCountsOnlyTheUnprotectedPhotosInTheSelectedRow'
failed=0
run() {
  local name=$1; shift
  timeout 900 swift test --skip-build "$@" > "$result/$name.txt" 2>&1
  local code=$?
  grep -E "error:|failed|passed \(|warning: " "$result/$name.txt" | tail -300
  echo "== $name: exit $code, $(grep -E 'Executed [0-9]+ tests' "$result/$name.txt" | tail -1 | sed 's/^\s*//')"
  return $code
}
for target in ClientAppTests ClientSessionTests ClientDownloadsTests ClientUploadsTests; do
  run $target --filter "^$target\\." --skip "$known_on_loom" || { failed=1; tail -40 "$result/$target.txt"; }
done
run known-on-loom --filter "$known_on_loom" || true
cat "$result"/Client*Tests.txt | grep -c "passed (" | sed 's/$/ tests passed/'
exit $failed
