#!/usr/bin/env bash
# Fetches the sources that staging needs. The pinned iOS commit is not public, so the public pin of the same branch stands in for it.
set -euo pipefail
take() {
  local folder=$1 url=$2 commit=$3
  shift 3
  rm -rf "$folder"
  git init -q "$folder"
  git -C "$folder" remote add origin "$url"
  if [ $# -gt 0 ]; then
    git -C "$folder" config remote.origin.promisor true
    git -C "$folder" config remote.origin.partialclonefilter blob:none
    git -C "$folder" sparse-checkout set --cone "$@"
    git -C "$folder" fetch -q --filter=blob:none --depth 1 origin "$commit"
  else
    git -C "$folder" fetch -q --depth 1 origin "$commit"
  fi
  git -C "$folder" checkout -q FETCH_HEAD
}
loom=$(git ls-tree HEAD packages/Loom | awk '{print $3}')
engine_loom=$(sed -n 's/^LOOM_COMMIT = "\(.*\)"$/\1/p' tools/portable-client/stage.py)
take packages/Loom https://github.com/TelegramMessenger/Loom.git "$loom"
git -C packages/Loom fetch -q --depth 1 origin "$engine_loom"
ios=submodules/telegram-ios
take "$ios" https://github.com/TelegramMessenger/telegram-ios.git "$IOS" \
  submodules/SSignalKit submodules/ManagedFile submodules/Utils/RangeSet submodules/Emoji submodules/MediaPreuploadRegistry submodules/SimBindRules \
  submodules/TelegramCore submodules/Postbox submodules/MTProtoRustEngine submodules/sqlcipher submodules/WebProxyTransport submodules/TelegramApi \
  third-party/lean-runtime third-party/libvpx build-system/lean
engine=$(git -C "$ios" ls-tree HEAD third-party/mtproto-engine | awk '{print $3}')
take "$ios/third-party/mtproto-engine" https://github.com/TelegramMessenger/mtproto-engine.git "$engine"
vpx=$(git -C "$ios" ls-tree HEAD third-party/libvpx/libvpx | awk '{print $3}')
take "$ios/third-party/libvpx/libvpx" https://github.com/webmproject/libvpx.git "$vpx"
git -C "$ios" fetch -q --filter=blob:none --depth 2 origin "$GENERATOR"
echo "loom $loom, staged loom $engine_loom, ios $IOS instead of $(git ls-tree HEAD $ios | awk '{print $3}'), engine $engine"
