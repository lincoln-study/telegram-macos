"""unpack.py REPOSITORY FOLDER BASE TREE: the opposite of pack.py"""
import json, pathlib, shutil, sys, tarfile

repository, folder, base, tree = map(pathlib.Path, sys.argv[1:5])
known = json.loads((folder / "known.json").read_text(encoding="utf-8"))
for source, files in ((repository, known["repository"]), (base, known["base"])):
    for where, path in files.items():
        file = tree / where
        file.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / path, file)
with tarfile.open(folder / "rest.tar.xz") as tar: tar.extractall(tree)
print(len(known["repository"]), "files from the repository,", len(known["base"]), "from the older tree, the rest from the archive")
