#!/usr/bin/env bash
# Builds Age of Empires: The Rise of Rome for the browser from your own Gold Edition disc. Then: ./play.sh
#   ./setup.sh           lay out the game from the disc (first run), then build; safe to re-run
#   CLEAN=1 ./setup.sh   start the build over
# Your files go in iso/ (git-ignored, never commit them):
#   Age of Empires Gold Edition's disc image (.iso, a raw .img/.bin, or zipped): required. Installed into iso/game/ by
#     the disc's own Setup under Wine. Remove iso/game/ to install it again.
#   The music: a bin/cue image (zipped or not) of The Rise of Rome's disc, or the original Age of Empires disc.
#     Without one the game has no music.
#   Widescreen: your own UPatch_HD_*.zip, as downloaded. All 13 of its sizes and 2560x1600, picked in the page's address
#     (?res=2560x1440); AOE1_RES (WxH, default 1920x1080) is the one used when it names none. Without it: 800x600 or
#     1024x768.
# Needs docker, git, 7z and python3. The Docker images take about 7 GB of disk.
set -euo pipefail
cd "$(dirname "$0")"; HERE=$PWD

UPSTREAM=https://github.com/aesaganda/aoe2-on-browser.git
UPSTREAM_REV=353616655a0552378752694434877d0712278111   # what patches/aoe1 are made against

for t in git docker 7z python3; do command -v "$t" >/dev/null || { echo "missing: $t" >&2; exit 1; }; done

# A raw CD image (2352-byte sectors, as some rippers save .img/.bin) is unreadable to 7z: keep the 2048 data bytes
# of each sector (after a 16-byte header in MODE1, 24 in MODE2 form 1), which makes a plain .iso. Prints the file to
# extract (the original if it is not raw, e.g. an audio track).
iso_of() {
  local f=$1 t
  python3 -I - "$f" <<'PY' 2>/dev/null || { echo "$f"; return; }
import sys
with open(sys.argv[1], 'rb') as f: sys.exit(0 if f.read(12) == b'\x00' + b'\xff' * 10 + b'\x00' else 1)
PY
  t="$(dirname "$f")/.$(basename "${f%.*}").iso"   # hidden: the *.iso glob must not pick it up
  [[ -s $t ]] || python3 -I - "$f" "$t" <<'PY'
import os, sys
src, dst = sys.argv[1:3]
with open(src, 'rb') as f, open(dst + '.part', 'wb') as o:
    while (s := f.read(2352)) and len(s) == 2352:
        o.write(s[24:2072] if s[15] == 2 else s[16:2064])
os.replace(dst + '.part', dst)
PY
  echo "$t"
}

# aoe1: Age of Empires Gold Edition (Age of Empires + The Rise of Rome), from its disc image in iso/:
#   1. the disc's own Setup, under Wine (docker/aoe1-setup.sh in aoe1-wine): it gives the files their long names (the
#      disc has only 8.3 ones, and the scenario and campaign lists show them)
#   2. beside it, what the port reads: the disc's fonts in windows/fonts/ (Setup puts them in Windows' fonts folder), an
#      empty cdrom/ with the disc's label (the game checks only the label), and MPEG-1 copies of the cinematics (the
#      port's tools/transcode_videos.sh, in aoe1-base)
# The port runs EMPIRESX.EXE (The Rise of Rome) from the disc as it is; patches/aoe1 are made for that exe.
ROR_SHA256=8e0e6d047b2f90d0769fb5a1b16c1b1973582efdbe73a5d11395a43557215845   # GAME/EMPIRESX.EXE, 1,513,984 bytes
# The music: Age of Empires plays it from the audio tracks of its CD (the Gold Edition disc image has none: an .iso
# keeps only the data). Bin/cue images in iso/ (zipped or not) give them: The Rise of Rome's disc (15 tracks, its
# own music) is preferred, else the original Age of Empires disc (14). Ripped to MPEG-1 Layer II in game/cdaudio/
# (docker/aoe1-cdaudio.py, ~50 MB; again only when a better disc turns up), played by the port as the CD's tracks.
cdaudio_aoe1() {
  local d=iso i c cues=()
  shopt -s nullglob nocaseglob; local arcs=("$d"/*.zip "$d"/*.7z); shopt -u nullglob nocaseglob
  for i in "${arcs[@]}"; do                            # as prep_aoe1 unpacks them
    [[ -e $d/.discs/.from-${i##*/} ]] && continue
    7z l "$i" 2>/dev/null | grep -qi '\.cue$' || continue
    mkdir -p "$d/.discs" && 7z x -y -o"$d/.discs" "$i" >/dev/null && touch "$d/.discs/.from-${i##*/}"
  done
  shopt -s nullglob nocaseglob
  for c in "$d"/*.cue "$d"/.discs/*.cue; do grep -qi 'TRACK *[0-9]* *AUDIO' "$c" && cues+=("/disc/${c#"$d"/}"); done
  shopt -u nullglob nocaseglob
  if ((${#cues[@]} == 0)); then
    echo "no music (no bin/cue image of a disc with its audio tracks in $d/: The Rise of Rome's, or Age of Empires')"
    return 0
  fi
  docker run --rm --network none --user "$(id -u):$(id -g)" -v "$HERE/$d:/disc:ro" -v "$HERE/$d/game:/game" \
    -v "$HERE/docker/aoe1-cdaudio.py:/aoe1-cdaudio.py:ro" aoe1-base:latest python3 -I /aoe1-cdaudio.py /game "${cues[@]}" | tail -1 \
    || echo "could not rip the music; the game runs without it"
}
# Widescreen: UPatch HD (unofficial, for The Rise of Rome; its terms allow no copy of it in other software or sites,
# so nothing of it is in this repo: the player's own zip, iso/UPatch_HD_*.zip, is applied to their install).
# docker/aoe1-upatch.sh puts it into game/ as its installer and settings program would, and makes, for each of its
# 13 sizes, game/upatch/<WxH>/EMPIRESX.UPM: UPatch's exe with its up.dll inside (docker/aoe1-upatch-merge.py). The
# builds differ only in constants, so one lift (of AOE1_RES's, copied to game/) runs any; the page picks (?res=).
# Again only when the zip or AOE1_RES changes (game/.upatch). To go back to the plain game: remove iso/game/.
AOE1_RES=${AOE1_RES:-1920x1080}
# Sizes UPatch has no build for are made from its build of the same width (docker/aoe1-upatch-height.py): 16:10 has its
# own 1280x800, 1440x900, 1680x1050 and 1920x1200, and 2560x1600 from 2560x1440 (game/.upatch-taller).
AOE1_TALLER=2560x1600 AOE1_TALLER_FROM=2560x1440 AOE1_TALLER_RESNUM=12
upatch_aoe1() {
  local d=iso z want base=$AOE1_RES
  [[ $base == "$AOE1_TALLER" ]] && base=$AOE1_TALLER_FROM
  shopt -s nullglob nocaseglob; local zips=("$d"/UPatch_HD*.zip "$d"/UPatch*HD*.zip); shopt -u nullglob nocaseglob
  ((${#zips[@]})) || return 0
  z=${zips[0]}
  want="$(sha256sum "$z" | cut -d' ' -f1) $AOE1_RES all"   # all: every resolution in upatch/ (the page's ?res=)
  if [[ ! -f $d/game/.upatch || $(<"$d/game/.upatch") != "$want" || ! -f $d/game/EMPIRESX.UPM ]]; then
    echo "UPatch HD from ${z##*/} at $AOE1_RES"
    docker run --rm --network none --user "$(id -u):$(id -g)" -v "$HERE/$z:/upatch.zip:ro" -v "$HERE/$d/game:/game" \
      -v "$HERE/docker/aoe1-upatch.sh:/aoe1-upatch.sh:ro" -v "$HERE/docker/aoe1-upatch-merge.py:/aoe1-upatch-merge.py:ro" \
      aoe1-base:latest bash /aoe1-upatch.sh /upatch.zip /game "$base" | tail -1 || { echo "UPatch HD not applied"; return 1; }
    printf '%s' "$want" > "$d/game/.upatch"
  fi
  want="$want $(sha256sum docker/aoe1-upatch-height.py | cut -d' ' -f1)"
  [[ -f $d/game/.upatch-taller && $(<"$d/game/.upatch-taller") == "$want" ]] && return 0
  docker run --rm --network none --user "$(id -u):$(id -g)" -v "$HERE/$d/game:/game" \
    -v "$HERE/docker/aoe1-upatch-height.py:/aoe1-upatch-height.py:ro" aoe1-base:latest /opt/aoe2-recomp/venv/bin/python -I \
    /aoe1-upatch-height.py /game "$AOE1_TALLER" "$AOE1_TALLER_FROM" "$AOE1_TALLER_RESNUM" \
    || { echo "$AOE1_TALLER not made"; return 1; }
  [[ $AOE1_RES == "$AOE1_TALLER" ]] && cp "$d/game/upatch/$AOE1_TALLER/upatch.ini" "$d/game/upatch.ini"
  printf '%s' "$want" > "$d/game/.upatch-taller"
}
prep_aoe1() {
  local d=iso i img="" p t g
  [[ -d $d/game ]] && { cdaudio_aoe1; upatch_aoe1; return; }
  shopt -s nullglob nocaseglob; local arcs=("$d"/*.zip "$d"/*.7z); shopt -u nullglob nocaseglob
  for i in "${arcs[@]}"; do
    [[ ${i##*/} == [Uu][Pp]atch* ]] && continue         # UPatch HD: upatch_aoe1's
    [[ -e $d/.discs/.from-${i##*/} ]] && continue
    mkdir -p "$d/.discs" && 7z x -y -o"$d/.discs" "$i" >/dev/null && touch "$d/.discs/.from-${i##*/}"
  done
  shopt -s nullglob nocaseglob; local imgs=("$d"/*.iso "$d"/*.img "$d"/*.bin "$d"/.discs/*.iso "$d"/.discs/*.img "$d"/.discs/*.bin)
  shopt -u nullglob nocaseglob
  for i in "${imgs[@]}"; do
    i=$(iso_of "$i"); p=$(7z l "$i" 2>/dev/null || true)
    if grep -qi 'AOESETUP\.EXE' <<<"$p" && grep -qi 'EMPIRESX\.EXE' <<<"$p"; then img=$i; break; fi
  done
  [[ -n $img ]] || { echo "no Age of Empires Gold Edition disc image in $d/ (one with AOESETUP.EXE and GAME/EMPIRESX.EXE)"; return 1; }
  t=$d/.disc; g=$d/.game.part/game; rm -rf "$t" "$d/.game.part"; mkdir -p "$t" "$d/.game.part"
  7z x -y -o"$t" "$img" >/dev/null || { echo "could not extract ${img##*/}"; rm -rf "$t"; return 1; }
  printf AOE > "$t/.windows-label"                     # the volume label, as Wine reads it for D:
  echo "installing from ${img##*/} with its Setup under Wine (a few minutes)"
  docker image inspect aoe1-wine >/dev/null 2>&1 || docker build -q -f docker/Dockerfile.wine -t aoe1-wine docker >/dev/null
  docker run --rm --network none --user "$(id -u):$(id -g)" -v "$HERE/$t:/disc:ro" -v "$HERE/$d/.game.part:/out" \
    -v "$HERE/docker/aoe1-setup.sh:/aoe1-setup.sh:ro" aoe1-wine bash /aoe1-setup.sh | tail -1 || { rm -rf "$t"; return 1; }
  [[ -f $g/EMPIRESX.EXE ]] || { echo "Setup did not finish (docker/aoe1-setup.sh: EXPLORE=1 shows its windows)"; rm -rf "$t"; return 1; }
  rmdir "$g/GAME" 2>/dev/null || true                  # Setup leaves an empty GAME folder
  mkdir -p "$g/windows/fonts" "$g/cdrom"
  find "$t" -ipath '*/system/fonts/*.ttf' -exec cp {} "$g/windows/fonts/" \;
  printf AOE > "$g/cdrom.label"
  echo "MPEG-1 copies of the cinematics"
  docker run --rm --network none --user "$(id -u):$(id -g)" -v "$HERE/$g:/game" -v "$HERE/src/tools:/tools:ro" \
    aoe1-base:latest bash /tools/transcode_videos.sh /game | tail -1 || { rm -rf "$t"; return 1; }
  mv "$g" "$d/game"; rm -rf "$t" "$d/.game.part"
  cdaudio_aoe1
  upatch_aoe1
}
check_aoe1() {
  local g=$1 ok=1 f p
  for f in EMPIRESX.EXE languagex.dll language.dll data2/empires.dat data/graphics.drs windows/fonts/COPRGTL.TTF windows/fonts/ARIAL.TTF \
           avi/LOGO1.mpg cdrom cdrom.label; do
    [[ -e $g/$f ]] || { echo "missing game/$f (remove iso/game/ to install it again from the disc)"; ok=0; }
  done
  f=$g/EMPIRESX.EXE                                    # the game's own, kept as UPatch keeps it when UPatch is in
  [[ -f $g/EMPIRESX.UPM ]] && f=$g/gamex/backup/EMPIRESX.bak
  if [[ -f $f ]] && p=$(sha256sum "$f" | cut -d' ' -f1) && [[ $p != "$ROR_SHA256" ]]; then
    echo "game/${f#$g/} is not the Gold Edition's EMPIRESX.EXE (SHA-256 ${p:0:12}…, expected ${ROR_SHA256:0:12}…): patches/aoe1 are made for that one"; ok=0
  fi
  ((ok))
}

# ---- the toolchain image
docker build -f docker/Dockerfile.base -t aoe1-base:latest docker

# ---- the port, at the revision our patches are made against, with them applied (once: remove src/ to start over)
mkdir -p iso logs
# once per set of patches: when they change, the port goes back to UPSTREAM_REV and takes them again (what was built
# from unchanged files is kept)
want=$(cat patches/aoe1/*.patch | sha256sum)
if [[ ! -f src/.aoe1-patched || $(<src/.aoe1-patched) != "$want" ]]; then
  if [[ -f src/.aoe1-patched && $(git -C src rev-parse HEAD) == "$UPSTREAM_REV" ]]; then
    git -C src checkout -q . && git -C src clean -qfd -e build -e orig
  else
    rm -rf src; git init -q src
    git -C src remote add origin "$UPSTREAM"
    git -C src fetch -q --depth 1 origin "$UPSTREAM_REV"
    git -C src -c advice.detachedHead=false checkout -q FETCH_HEAD
    git -C src submodule update -q --init --recursive
  fi
  for p in patches/aoe1/*.patch; do
    git -C src apply "$HERE/$p" || { echo "${p##*/} does not apply" >&2; exit 1; }
  done
  echo "$want" > src/.aoe1-patched
fi

# ---- the game files
prep_aoe1 || { echo "could not prepare iso/game (see above)" >&2; exit 1; }
chmod -R u+w iso/game 2>/dev/null || true              # disc copies keep read-only flags
check_aoe1 iso/game || exit 1

# ---- the build, in a throwaway container: Ghidra's analysis, the lift to C, then Emscripten. As root (the toolchains
# are under /opt); src/ is handed back to you, also on failure.
echo "== building (log: logs/build.log); the first time takes tens of minutes"
docker run --rm -e CLEAN_FIRST="${CLEAN:-0}" -e OWNER="$(id -u):$(id -g)" -w /src \
  -v "$HERE/src:/src" -v "$HERE/iso/game:/game:ro" -v "$HERE/docker/build.sh:/build.sh:ro" \
  aoe1-base:latest bash -c 'trap "chown -R \$OWNER /src" EXIT; bash /build.sh' 2>&1 | tee logs/build.log \
  || { echo "!! build failed, see logs/build.log" >&2; exit 1; }
echo "built. Play it: ./play.sh"
