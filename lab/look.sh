#!/usr/bin/env bash
# Pictures of the sheets for invite and proxy links, day and night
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
shot warm --theme Day --wait 6
for look in Day Night; do
  shot invite-group-$look --theme $look "https://t.me/+sample-design-chat" --wait 6
  shot invite-channel-$look --theme $look "https://t.me/+sample-loom-news" --wait 6
  shot invite-scam-$look --theme $look "https://t.me/+sample-free-gifts" --wait 6
  shot proxy-socks-$look --theme $look "tg://socks?server=other.example.net&port=1080&user=guest&pass=hidden-word" --wait 6
  shot proxy-mtp-$look --theme $look "tg://proxy?server=proxy.example&port=443&secret=dd00112233445566778899aabbccddeeff" --wait 6
done
ls -l "$result"
