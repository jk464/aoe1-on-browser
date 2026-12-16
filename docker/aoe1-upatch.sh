#!/bin/bash
# aoe1-upatch.sh <UPatch_HD zip> <game dir> <WxH>: puts UPatch HD (the player's own copy of the unofficial Rise of
# Rome patch) into the install, as its installer would, with all its resolutions, WxH the default. Runs in aoe1-base (innoextract, its
# venv's pefile). Nothing of UPatch is in this repo: everything comes from the zip given.
#
# The zip holds an Inno Setup installer. Its app/ is the patched game: EMPIRESX.EXE (imports Init1..64 from up.dll),
# up.dll, data2/empires_up.dat and inter_up.drs (the interfaces for each width), gamex/. The resolution is not a
# setting the exe reads: UPatch's settings program (app/gamex/Setup.exe, Inno Setup too) carries 13 builds of
# EMPIRESX.EXE, one a resolution, and copies the chosen one over the game's, with ResNum in the registry naming the
# same one (up.dll picks the interface from it). The build number n is ResNum: RES below, in its order.
#
# Into <game dir>:
#   upatch/<W>x<H>/EMPIRESX.EXE  UPatch's build for that resolution (what the game hashes and names itself: up.dll
#                       checks both; the host copies the one it runs to the root, patches/aoe1/0012)
#   upatch/<W>x<H>/EMPIRESX.UPM  the same with up.dll inside it (aoe1-upatch-merge.py), and .upvar: where the builds
#                       differ. One lift runs any of them; the page picks one (?res=WxH)
#   EMPIRESX.EXE, EMPIRESX.UPM   the default's (WxH): the UPM is what the build lifts
#   upatch.ini          ResNum=n, Res=WxH: the default, for the host's registry (patches/aoe1/0011)
#   gamex/backup/EMPIRESX.bak   the game's own EMPIRESX.EXE, as UPatch's installer keeps it (once)
#   up.dll, wndmode.dll, language_up.dll, gamex/Launcher.exe, gamex/up.ini: up.dll checks they are there and their
#     sizes (wndmode.dll is UPatch's windowed mode, loaded only with Wnd=1, which the port never sets)
#   data2/, ai/, campaign/, scenario/ as the installer lays them; an empty screenshots/ (up.dll checks for it)
# Left out: sound/*.mp3 (the MIDI music option as MP3; the port plays the CD tracks), Mods/, the launcher's language
# DLLs, .NET's installer.
set -euo pipefail
zip=$1 game=$2 res=$3
RES=(1024x768 1024x600 1280x720 1280x800 1280x1024 1360x768 1366x768 1440x900 1600x900 1680x1050 1920x1080 1920x1200 2560x1440)
n=-1
for i in "${!RES[@]}"; do [[ ${RES[$i]} == "$res" ]] && n=$i; done
(( n >= 0 )) || { echo "UPatch HD has no ${res} build; it has: ${RES[*]}" >&2; exit 2; }

t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
(cd "$t" && unzip -q "$zip")
setup=$(find "$t" -maxdepth 2 -iname '*setup*.exe' | head -1)
[[ -n $setup ]] || { echo "no installer in $zip" >&2; exit 2; }
innoextract -s -e -d "$t/x" "$setup" >/dev/null
app=$t/x/app
[[ -f $app/up.dll && -f $app/gamex/Setup.exe ]] || { echo "not UPatch HD: no app/up.dll in $setup" >&2; exit 2; }
innoextract -s --collisions=rename-all -e -d "$t/g" "$app/gamex/Setup.exe" >/dev/null
builds=()
for i in "${!RES[@]}"; do
  b=$t/g/app/EMPIRESX.EXE\$$i
  [[ -f $b ]] || { echo "UPatch's settings program has no build $i (${RES[$i]})" >&2; exit 2; }
  builds+=("$b")
done

[[ -f $game/gamex/backup/EMPIRESX.bak ]] || { mkdir -p "$game/gamex/backup"; cp -p "$game/EMPIRESX.EXE" "$game/gamex/backup/EMPIRESX.bak"; }
cp -r "$app/data2" "$app/ai" "$app/campaign" "$app/scenario" "$game/"
cp "$app/up.dll" "$app/wndmode.dll" "$app/language_up.dll" "$game/"
cp "$app/gamex/Launcher.exe" "$app/gamex/up.ini" "$game/gamex/"
mkdir -p "$game/screenshots"
rm -rf "$game/upatch"
for i in "${!RES[@]}"; do
  d=$t/upatch/${RES[$i]}; mkdir -p "$d"
  cp "${builds[$i]}" "$d/EMPIRESX.EXE"
  /opt/aoe2-recomp/venv/bin/python -I /aoe1-upatch-merge.py "${builds[$i]}" "$app/up.dll" "$d/EMPIRESX.UPM" \
    "${builds[@]:0:$i}" "${builds[@]:$((i + 1))}" | sed "s/^/${RES[$i]}: /"
done
mv "$t/upatch" "$game/upatch"
cp -p "$game/upatch/$res/EMPIRESX.EXE" "$game/upatch/$res/EMPIRESX.UPM" "$game/"
printf '[UPatch]\nResNum=%d\nRes=%s\n' "$n" "$res" > "$game/upatch.ini"
echo "UPatch HD at ${res} (ResNum ${n}): EMPIRESX.EXE $(sha256sum "$game/EMPIRESX.EXE" | cut -c1-12)…, EMPIRESX.UPM $(sha256sum "$game/EMPIRESX.UPM" | cut -c1-12)…"
