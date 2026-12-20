#!/bin/bash
# load-save.sh: start the session and load a single-player saved game from the harness copy; ROW=n picks the nth entry (0 = first, rows are 26 px apart; the list is sorted by name, row order is by name)
Q=$(dirname "$0")/qa.sh
BIN=${BIN:-/src/build/native-clang/aoe2.new} $Q start >/dev/null
$Q click 800 515 >/dev/null; sleep 4; $Q click 800 795 >/dev/null; sleep 4
$Q click 240 $((266 + 26 * ${ROW:-0})) >/dev/null; sleep 1; $Q click 400 1030 >/dev/null; sleep 20
