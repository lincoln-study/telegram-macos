#!/usr/bin/env bash
# Pictures of the sample: day, night, a link, the system turning dark while the client runs, a link handed over by a second start
set -uo pipefail
mkdir -p result
result=$PWD/result
lab=$PWD/lab
cd client
. ../lab/env.sh
products=$(swift build --show-bin-path)
command -v cygpath > /dev/null && { products=$(cygpath -u "$products"); cp host/gpui/target/release/loom_gpui.dll "$products/"; }
export result lab app=$products/ClientApp
export MSYS2_ARG_CONV_EXCL='tg:;https:'
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-$(mktemp -d)}
driver=$(ls /usr/share/vulkan/icd.d/lvp_icd*.json 2> /dev/null | head -1); [ -n "$driver" ] && export VK_DRIVER_FILES=$driver
shot() { name=$1; shift; timeout 180 "$app" --root "$PWD/../profile" --sample --size 900x640 --scale 1 "$@" --shot "$result/$name.png" > "$result/$name.txt" 2>&1; echo "$name exit $?"; tail -5 "$result/$name.txt"; }
export -f shot
appearance() { MSYS2_ARG_CONV_EXCL='*' reg add 'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' /v AppsUseLightTheme /t REG_DWORD /d "$1" /f; }
shot day --theme Day --wait 6
shot night --theme Night --wait 6
shot link --theme Day "tg://resolve?domain=mira" --wait 6
shot invite --theme Day "https://t.me/+expired" --wait 6
shot proxy --theme Day "tg://socks?server=other.example.net&port=1080&user=guest&pass=hidden-word" --wait 6
if command -v cygpath > /dev/null; then
  appearance 1
  shot system-light --wait 6
  (sleep 8; appearance 0) &
  shot system-turns-dark --wait 14
  wait
  appearance 1
else
  dbus-run-session -- bash -c 'python3 "$lab/portal.py" 600 & sleep 2; shot system-light --wait 6'
  dbus-run-session -- bash -c 'python3 "$lab/portal.py" 8 & sleep 2; shot system-turns-dark --wait 14'
  timeout 120 dbus-run-session -- xvfb-run -a -s "-screen 0 1100x760x24" bash "$lab/window.sh"
fi
ls -l "$result"
