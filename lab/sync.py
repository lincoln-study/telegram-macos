import filecmp
import os
import shutil
import sys
import time
from pathlib import Path

source, target = (Path(value) for value in sys.argv[1:3])
KEEP = {".build", "target", "Package.resolved"}
stamp = int(time.time())
changed = removed = 0


def files(root):
    found = {}
    for folder, names, entries in os.walk(root):
        names[:] = [name for name in names if name not in KEEP]
        for name in entries:
            if name not in KEEP:
                path = Path(folder) / name
                found[path.relative_to(root)] = path
    return found


target.mkdir(parents=True, exist_ok=True)
wanted, present = files(source), files(target)
for name, path in present.items():
    if name not in wanted:
        path.unlink()
        removed += 1
for name, path in wanted.items():
    copy = target / name
    if copy.exists() and filecmp.cmp(path, copy, shallow=False):
        continue
    copy.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(path, copy)
    os.utime(copy, (stamp, stamp))
    changed += 1
    if len(present) > 0 and changed <= 60:
        print("changed", name)
print(f"{len(wanted)} files, {changed} copied, {removed} removed")
