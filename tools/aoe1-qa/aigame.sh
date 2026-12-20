#!/bin/bash
# aigame.sh: start a fresh Gigantic 250x250, 2-player random map game with the AI log on (ai/aoeai.txt in the harness copy), nudge off.
# Prints the AI's build list choices and, every 60 s for 5 minutes, player 2's attributes (food wood stone gold headroom ... age ... pop).
# Menu clicks are for 1024x768 (see docs/qa.md); the first game after a harness start always has the same opponent.
Q=$(dirname "$0")/qa.sh; L=${QA:-$(dirname "$0")/../../logs/qa${QA_NAME:+-$QA_NAME}}/game/ai/aoeai.txt
$Q stop >/dev/null 2>&1; rm -f "$L"
BIN=/src/build/native-clang/aoe2.new AOE1_AI_NUDGE=0 $Q start >/dev/null; sleep 4; $Q probe "poke 0x580dd0 1" >/dev/null
$Q click 800 515 >/dev/null; sleep 4; $Q click 800 395 >/dev/null; sleep 4
$Q click 1210 250 >/dev/null; sleep 3; $Q click 540 614 >/dev/null; sleep 1; $Q click 285 787 >/dev/null; sleep 1
$Q click 343 787 >/dev/null; sleep 1; $Q click 234 827 >/dev/null; sleep 1; $Q click 520 1040 >/dev/null; sleep 3
$Q click 540 1030 >/dev/null; sleep 30
grep -E "water map|Selected a best|Trying to load|cannot do it|File open" "$L" | grep "^P#2" | cut -c1-120
for i in 1 2 3 4 5; do echo "t~$((i*60))s $($Q probe 'attrs 2' | grep attrs)"; sleep 60; done
