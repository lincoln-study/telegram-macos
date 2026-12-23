#!/usr/bin/env bash
# Makes the sources that telegram-ios leaves out of git: the FlatBuffers models and the C of the Lean sync core.
set -euo pipefail
ios=$PWD/submodules/telegram-ios
core=$ios/submodules/TelegramCore
folders=(TelegramCore/FlatSerialization/Sources TelegramCore/SyncCore/SwiftPMGenerated TelegramCore/Sources/State/Core/SwiftPMGenerated Postbox/Sources/SwiftPMGenerated)
if [ -f generated/done ]; then
  for folder in "${folders[@]}"; do mkdir -p "$ios/submodules/$folder"; cp -r "generated/$folder/." "$ios/submodules/$folder/"; done
  echo "generated sources from the cache"
  exit 0
fi
tools=$RUNNER_TEMP/generators
mkdir -p "$tools/bin"
curl -fsSL --retry 3 -o "$tools/flatc.zip" "https://github.com/google/flatbuffers/releases/download/v24.12.23/Linux.flatc.binary.g++-13.zip"
unzip -q -o "$tools/flatc.zip" -d "$tools/bin"
chmod +x "$tools/bin/flatc"
cp "$tools/bin/flatc" scripts/flatc
python3 -B scripts/prepare-flat-serialization.py
curl -fsSL --retry 3 -o "$tools/lean.tar.zst" https://github.com/leanprover/lean4/releases/download/v4.36.0/lean-4.36.0-linux.tar.zst
tar -C "$tools" --zstd -xf "$tools/lean.tar.zst"
rm "$tools/lean.tar.zst"
printf '#!/bin/sh\nnproc\n' > "$tools/bin/sysctl"
chmod +x "$tools/bin/sysctl"
date
PATH="$tools/bin:$PATH" LEAN_TOOLCHAIN=$tools/lean-4.36.0-linux python3 -B scripts/prepare-lean-sync-core.py > "$tools/lean.txt" 2>&1 || { tail -60 "$tools/lean.txt"; exit 1; }
tail -3 "$tools/lean.txt"
date
for folder in "${folders[@]}"; do mkdir -p "generated/$folder"; cp -r "$ios/submodules/$folder/." "generated/$folder/"; done
touch generated/done
du -sh generated
