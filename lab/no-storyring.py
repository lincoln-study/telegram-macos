"""For checks only: makes the shared prelude readable for the older Loom of the portable client.

Since db07564a2 the shared prelude.loom holds `func storyRingModel`, and the Loom that the client
is pinned to (dfecb2b4f) knows no functions in a prelude, so the settings page doesn't open.
This writes the body of the function into `component StoryRing`, its only user, and changes nothing else.

Usage: python3 no-storyring.py STAGED_TREE
STAGED_TREE is the folder that holds Package.swift and app/, for example work/tree. No new build is needed.
"""
import re
import sys
from pathlib import Path

path = Path(sys.argv[1]) / "app/assets/prelude/prelude.loom"
text = path.read_text(encoding="utf-8")
if "func storyRingModel(" not in text:
    sys.exit("nothing to do: no func storyRingModel in " + str(path))
start = re.search(r"^func storyRingModel\((.*?)\) \{\n", text, re.M)
end = re.compile(r"^\}\n\n?", re.M).search(text, start.end())
names = [name.strip() for name in start[1].split(",")]
body = text[start.end():end.start()]
text = text[:start.start()] + text[end.end():]
call = re.search(r"^    let r = storyRingModel\((.*)\)\n", text, re.M)
palette = re.search(r"\[.*\]", call[1])[0]
given = call[1].replace(palette, "palette")
assert [value.strip() for value in given.split(",")] == names, (names, given)
assert body.count("    return [\n") == 1, "the function has another form now"
body = body.replace("    return [\n", "    let r = [\n")
text = text[:call.start()] + "    let palette = " + palette + "\n" + body + text[call.end():]
path.write_text(text, encoding="utf-8", newline="\n")
print("StoryRing holds its own model now:", path)
