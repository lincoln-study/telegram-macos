#!/usr/bin/env bash
# A real window, before and after a second start hands it a link. The environment comes from look.sh
timeout 60 "$app" --root "$PWD/../window" --sample > "$result/window.txt" 2>&1 &
sleep 20
import -window root "$result/window-before.png"
timeout 20 "$app" --root "$PWD/../window" --sample "https://t.me/cloud_diary_sample"; echo "second start exit $?"
sleep 6
import -window root "$result/window-after.png"
wait
tail -5 "$result/window.txt"
