#!/usr/bin/env bash
set -uo pipefail
mkdir -p result
result=$PWD/result
cd client
. ../lab/env.sh
products=$(swift build --show-bin-path)
command -v cygpath > /dev/null && { products=$(cygpath -u "$products"); cp host/gpui/target/release/loom_gpui.dll "$products/"; }
app=$products/ClientApp
ls -l "$products"/ClientApp*
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-$(mktemp -d)}
driver=$(ls /usr/share/vulkan/icd.d/lvp_icd*.json 2> /dev/null | head -1); [ -n "$driver" ] && export VK_DRIVER_FILES=$driver
shot() { name=$1; shift; timeout 180 "$app" --root "$PWD/../profile" --sample --size 900x640 --scale 1 "$@" --wait 6 --shot "$result/$name.png" > "$result/$name.txt" 2>&1; echo "$name exit $?"; tail -5 "$result/$name.txt"; }
shot day
shot night --theme Night
ls -l "$result"
