#!/usr/bin/env bash
# aoe1-setup.sh: install Age of Empires Gold Edition from its disc, with the disc's own Setup, under Wine, headless.
# Runs in the aoe1-wine image (setup.sh's prep_aoe1):
#   docker run --rm --network none -v <disc folder>:/disc:ro -v <out>:/out aoe1-wine bash /aoe1-setup.sh
# /disc is the disc's files (7z-extracted, 8.3 names; a .windows-label file holding AOE, its volume label), /out an
# empty folder: the install ends up in /out/game, as Setup lays it out (long file names, languagex.dll, data2/...).
# Setup is what gives the files their long names (the disc has only 8.3 ones), and the scenario and campaign lists
# show those names: copying the disc would not do.
# Setup's choices: Full installation (the cinematics too), the default folder, no desktop shortcuts. Its licence
# (EULA.RTF on the disc) is accepted with "I Agree", as installing your copy by hand would.
set -euo pipefail
export HOME=/tmp/h WINEPREFIX=/tmp/h/wine DISPLAY=:99 WINEDEBUG=-all
mkdir -p "$HOME"
Xvfb :99 -screen 0 1024x768x24 >/dev/null 2>&1 & sleep 2
wineboot -i >/dev/null 2>&1
winecfg -v win98 >/dev/null 2>&1                         # Setup refuses newer Windows versions
ln -sfn /disc "$WINEPREFIX/dosdevices/d:"
wine reg add 'HKLM\Software\Wine\Drives' /v d: /t REG_SZ /d cdrom /f >/dev/null 2>&1
wineserver -w

# Setup's dialogs all have the one title ("Age of Empires Gold Setup"): each step waits as long as its dialog takes to
# come up, then presses at a point of the 1024x768 screen (Wine centres the dialogs). The points are those of the Gold
# Edition's Setup; the install is checked at the end. EXPLORE=1 logs the windows before each press.
names() { xdotool search --onlyvisible --name . getwindowname %@ 2>/dev/null | sort -u | tr '\n' '|'; }
click() { xdotool mousemove "$1" "$2"; sleep 0.3; xdotool mousedown 1; sleep 0.15; xdotool mouseup 1; }
cd /disc && { wine 'D:\AOESETUP.EXE' >/dev/null 2>&1 & }
while read -r wait x y what; do
  sleep "$wait"; [[ ${EXPLORE:-} ]] && echo "before $what ($x,$y): $(names)"
  echo "setup: $what"; click "$x" "$y"
done <<'STEPS'
20 371 466 Install
8 514 439 OK to the sound notice
8 390 514 Continue
8 300 582 I Agree (licence)
4 487 445 Full installation
8 388 518 Continue
40 479 426 Yes, create the folder
60 547 413 No desktop shortcuts
STEPS
G="$WINEPREFIX/drive_c/Program Files/Microsoft Games/Age of Empires"
last=""   # Setup's window stays up at the end: done when the folder has stopped growing
for ((i = 0; i < 60; i++)); do
  now=$( { du -sb "$G" 2>/dev/null || echo 0; } | cut -f1)
  [[ -f $G/EMPIRESX.EXE && $now == "$last" ]] && break; last=$now; sleep 5
done
wineserver -k 2>/dev/null || true
[[ -f $G/EMPIRESX.EXE ]] || { echo "setup: no EMPIRESX.EXE in the install folder (windows: $(names))" >&2; exit 1; }
cp -a "$G" /out/game
echo "setup: installed $(du -sh /out/game | cut -f1)"
