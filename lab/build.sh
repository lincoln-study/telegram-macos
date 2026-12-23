#!/usr/bin/env bash
set -euo pipefail
mkdir -p result
result=$PWD/result
tar -C new -xzf new/tree.tar.gz
[ -f client/.build/names-2 ] || rm -rf client/.build
if command -v cygpath > /dev/null; then python=python; else python=python3; fi
$python lab/sync.py new/tree client
rm -rf new
cd client
df -h . | tail -1
. ../lab/env.sh
date
cargo build --release --manifest-path native/Cargo.toml 2>&1 | tail -4
cargo build --release --lib --manifest-path host/media/Cargo.toml 2>&1 | tail -4
cargo build --release --lib --manifest-path playback/Cargo.toml 2>&1 | tail -4
(cd host/gpui && cargo rustc --locked --release --lib --crate-type cdylib --features capture) 2>&1 | tail -4
if command -v cygpath > /dev/null; then cp host/gpui/target/release/loom_gpui.dll.lib host/gpui/target/release/loom_gpui.lib; fi
date
tests=(); [ -d Sources/ClientAppTests ] && tests=(--build-tests)
swift build ${tests[@]+"${tests[@]}"} > "$result/build.txt" 2>&1 || { grep -E "error:|undefined|unresolved" "$result/build.txt" | sort -u | head -80; tail -40 "$result/build.txt"; date; exit 1; }
tail -3 "$result/build.txt"
date
touch .build/names-2
du -sh .build native/target host/gpui/target host/media/target playback/target
