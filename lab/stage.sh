#!/usr/bin/env bash
# Stages the tree from the public sources, the way the README describes it
set -euo pipefail
mkdir -p work
python3 -B tools/portable-client/stage.py work
python3 -B lab/printing.py
du -sh work/tree
tar -C work -czf tree.tar.gz tree
ls -l tree.tar.gz
