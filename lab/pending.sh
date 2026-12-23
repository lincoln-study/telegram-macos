#!/usr/bin/env bash
# loom does not compile on Linux without the open pull request 2472 of another contributor, so its one line is applied for the check only
set -euo pipefail
python3 -B - <<'END'
import pathlib
file = pathlib.Path("packages/PlatformServices/Sources/PlatformLinux/LinuxThumbnailName.swift")
old = "(0..<4).reduce(UInt32(0)) { $0 | UInt32(message[start + word * 4 + $1]) << UInt32($1 * 8) }"
new = "message[(start + word * 4)..<(start + word * 4 + 4)].reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }"
text = file.read_text()
print("the line of 2472 is applied for this check" if old in text else "2472 is not needed any more")
file.write_text(text.replace(old, new))
END
