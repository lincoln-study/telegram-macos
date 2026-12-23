#!/usr/bin/env bash
# Runs the lint job of the project on the change, compared with the loom commit it is based on
set -uo pipefail
base=$(cat lab/base)
git fetch -q --depth 1 https://github.com/TelegramMessenger/telegram-macos "$base"
git update-ref refs/remotes/origin/loom "$base"
cp lab/steps.py /tmp/steps.py
git checkout -q -- packages
git rm -r -q lab .github
git checkout -q "$base" -- .github
for try in 1 2 3; do git submodule update --init --depth 1 -- packages/Loom tools/agent-harness && break; sleep 10; done
git -c user.name=check -c user.email=check@localhost commit -q -m "The change alone"
git diff --stat origin/loom HEAD
python3 -c 'import yaml' 2> /dev/null || pip install -q --break-system-packages pyyaml
python3 /tmp/steps.py > /tmp/steps.sh || exit 1
cat /tmp/steps.sh
code=0
bash /tmp/steps.sh || code=1
[ -d ../loom-base ] || { git worktree add -q --detach ../loom-base origin/loom; for path in packages/Loom tools/agent-harness; do rm -rf ../loom-base/$path; cp -R $path ../loom-base/$path; done; }
for tool in "lint-portable --ci" "check-markdown-links.py"; do
  python3 -B tools/$tool > /tmp/new.txt 2>&1; new=$?
  (cd ../loom-base && python3 -B tools/$tool > /tmp/old.txt 2>&1); old=$?
  echo "== $tool: exit $new, on loom $old"
  diff /tmp/old.txt /tmp/new.txt || true
  tail -5 /tmp/new.txt
  [ $new -le $old ] || code=1
done
for test in tools/tests/test_lint_portable.py tools/tests/test_lint_deps.py tools/tests/test_lint_native_ui.py; do
  [ -f "$test" ] && { python3 -B "$test" > /tmp/test.txt 2>&1 && echo "ok $test" || { echo "FAILED $test"; tail -20 /tmp/test.txt; code=1; }; }
done
exit $code
