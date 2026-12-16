#!/usr/bin/env bash
# The build, in aoe1-base (setup.sh): /src is the patched port, /game the install. make redoes only what changed.
set -eo pipefail
source "$EMSDK/emsdk_env.sh" >/dev/null 2>&1
export GHIDRA_CPUS=$(nproc)
if [[ ${CLEAN_FIRST:-0} == 1 ]]; then rm -rf build; fi
# With UPatch HD (setup.sh upatch_aoe1): its exe with up.dll inside, EMPIRESX.UPM, is the image; else the game's own.
# A copy, not a link: web.mk records its size with stat, and the page checks it. cp -p keeps its time for make.
x=/game/EMPIRESX.EXE; if [[ -f /game/EMPIRESX.UPM ]]; then x=/game/EMPIRESX.UPM; fi
mkdir -p orig && rm -f orig/empiresx.exe && cp -p "$x" orig/empiresx.exe
rm -f build/web/aoe2.json                     # always rewritten: its rule does not depend on the exe
# web.mk patches its copy of pcrecomp's runtime only when there is none; native.mk's rule also does when a patch in
# patches/pcrecomp is newer
make -f tools/native/native.mk build/native/pcrecomp/.patched
make web EXE=orig/empiresx.exe
