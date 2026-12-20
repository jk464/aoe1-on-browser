#!/bin/bash
# Headless test session for the aoe1 native build, inside a throwaway `aoe1-dev` container
# (docker build -f docker/Dockerfile.dev -t aoe1-dev docker; needs ./setup.sh done first).
#   qa.sh up                 container `aoe1-qa` (the repo's src/ at /src, work dir logs/qa at /qa), private copy of iso/game
#   qa.sh start [WxH]        game on Xvfb (default 1024x768: the 4:3 menus)
#   qa.sh to-game            menus -> random map, 4 players, you vs 2 computers -> in a game (about 30 s)
#   qa.sh click X Y          click at SCREEN pixel X Y (the picture sits at 160,120, scale 1.25 at 1024x768)
#   qa.sh shot NAME          screenshot to $QA/sess/NAME.png
#   qa.sh probe 'cmd' ...   send probe commands (see qaprobe.c), wait for the answer, print only the new [qa] lines
#   qa.sh log [n] | stop | sh CMD...   (sh: any command in the container)
# Menu positions below are screen pixels at 1024x768 with the picture at 160,120 (800x600 game coords = *0.625).
set -eu
# QA_NAME=x gives a separate container (aoe1-qa-x), work folder (logs/qa-x) and display: two sessions sharing one container kill each other's games (stop does pkill)
N=${QA_NAME:+-$QA_NAME}; CT=aoe1-qa$N; HERE=$(cd "$(dirname "$0")/../.." >/dev/null && pwd); QA=${QA:-$HERE/logs/qa$N}
dx() { docker exec -e AOE2_ACCEPT_EULA=1 -e AOE1_RES="${RES:-1024x768}" -e AOE1_AUTOSAVE="${AOE1_AUTOSAVE:-0}" -e AOE1_QA=/qa/probe.cmd ${AOE1_AI_NUDGE:+-e AOE1_AI_NUDGE=$AOE1_AI_NUDGE} ${AOE1_RDPAN:+-e AOE1_RDPAN=$AOE1_RDPAN} ${AOE1_FARM_TRACE:+-e AOE1_FARM_TRACE=1} ${AOE1_FARMS_BLOCK:+-e AOE1_FARMS_BLOCK=1} -e AOE2_SESSION_DIR=/qa/sess \
        -e XVFB_DISPLAY=${XVFB_DISPLAY:-78} -e AOE2_BIN="${BIN:-/src/build/native-clang/aoe2}" $CT "$@"; }
ses() { dx bash /src/tools/native/session.sh "$@"; }
clk() { ses click $(( ($1-160)*5/8 )) $(( ($2-120)*5/8 )) >/dev/null; }
case "$1" in
  up) mkdir -p "$QA"; [ -d "$QA/game" ] || cp -a "$HERE/iso/game" "$QA/game"
      docker rm -f $CT >/dev/null 2>&1 || true
      docker run -d --init --name $CT -v "$HERE/src":/src -v "$QA":/qa aoe1-dev sleep infinity >/dev/null; echo up;;
  start) [ -n "${2:-}" ] && RES=$2; ses start /qa/game; sleep 30;;
  to-game) clk 800 515; sleep 4; clk 800 395; sleep 4; clk 540 1030; sleep 25;;
  click) ses click $(( ($2-160)*5/8 )) $(( ($3-120)*5/8 ));;
  shot) ses shot /qa/sess/$2.png >/dev/null; echo "$QA/sess/$2.png";;
  probe) n0=$(docker exec $CT grep -c . /qa/sess/game.log); printf '%s\n' "${@:2}" > "$QA/probe.cmd"
         for i in $(seq 1 50); do sleep 0.3; [ -e "$QA/probe.cmd" ] || break; done; sleep 0.7
         docker exec $CT tail -n +$((n0 + 1)) /qa/sess/game.log | grep -a '^\[qa\]' || true;;
  log) ses log "${2:-20}";;
  stop) ses stop;;
  sh) shift; dx "$@";;
esac
