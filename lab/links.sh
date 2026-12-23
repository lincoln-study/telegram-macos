#!/usr/bin/env bash
# A Telegram link opened by Windows itself, once with the client open and once without it. The client registers itself at its first start
set -uo pipefail
mkdir -p result
result=$PWD/result
cd client
. ../lab/env.sh
products=$(cygpath -u "$(swift build --show-bin-path)")
cp host/gpui/target/release/loom_gpui.dll "$products/"
export MSYS2_ARG_CONV_EXCL='*'
link='tg://socks?server=other.example.net&port=1080&user=guest&pass=hidden-word'
clients() { echo "== $1: $(tasklist /fi 'imagename eq ClientApp.exe' /nh | grep -c ClientApp) running"; wmic process where "name='ClientApp.exe'" get ProcessId,ParentProcessId,CommandLine 2> /dev/null | tr -d '\r' | grep ClientApp; }
picture() { magick screenshot: "$(cygpath -w "$result/$1.png")" 2>&1 | tail -2; }
open_link() { powershell -NoProfile -Command "Start-Process '$1'"; echo "start: exit $?"; }
finish() { taskkill /f /im ClientApp.exe > /dev/null 2>&1; sleep 3; }
clients "before"
"$products/ClientApp.exe" > "$result/system-first.txt" 2>&1 &
sleep 25
clients "after a start without options"
reg query 'HKCU\Software\Classes\tg' /s
reg query 'HKCU\Software\org.telegram.LinkHandler' /s
reg query 'HKCU\Software\RegisteredApplications'
picture system-1-started
open_link "$link"
sleep 8
clients "after a link while the client is open"
picture system-2-link-while-open
finish
clients "after the end"
open_link "$link"
sleep 25
clients "after a link without a client"
picture system-3-link-starts-the-client
finish
cat "$result/system-first.txt" | tail -5
ls -l "$result" | grep system
exit 0
