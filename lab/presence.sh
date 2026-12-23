#!/usr/bin/env bash
# The real client in a window of its own: when does it count as used? The lines of the client and of the steps are sorted by time
set -uo pipefail
mkdir -p result
result=$PWD/result
lab=$PWD/lab
cd client
. ../lab/env.sh
products=$(cygpath -u "$(swift build --show-bin-path)")
cp host/gpui/target/release/loom_gpui.dll "$products/"
timeout 400 powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$lab/presence.ps1")" -App "$(cygpath -w "$products/ClientApp.exe")" -Result "$(cygpath -w "$result")" -Data "$(cygpath -w "$PWD/..")\\profile-presence"
echo "== presence: exit $?"
cat "$result/presence-steps.txt" "$result/presence-client.txt" | tr -d '\r' | grep -E '^[0-9]{2}:' | sort > "$result/presence.txt"
cat "$result/presence.txt"
echo "== other lines of the client"
grep -vE '^[0-9]{2}:' "$result/presence-client.txt" "$result/presence-out.txt" | tail -20
