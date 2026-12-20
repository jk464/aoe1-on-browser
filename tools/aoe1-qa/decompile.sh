#!/bin/bash
# decompile.sh <out-name> <addr>...   C-like decompilation of functions of UPatch's exe (orig/empiresx.exe, = EMPIRESX.UPM)
# First run imports and analyses the exe into the project logs/ghidra (minutes); later runs reuse it.
# Output: logs/dec/<out-name>.c. Runs in a throwaway aoe1-base container (Ghidra 12.2 + JDK 25 are in it).
set -eu
unset CDPATH; HERE=$(cd "$(dirname "$0")/../.." >/dev/null && pwd); OUT=$1; shift
P=$HERE/logs/ghidra; D=$HERE/logs/dec; mkdir -p "$P" "$D"
if [ -f "$P/empiresx.gpr" ]; then MODE="-process empiresx.exe -noanalysis"; else MODE="-import /src/orig/empiresx.exe -max-cpu 8"; fi
docker run --rm -v "$HERE/src":/src:ro -v "$P":/proj -v "$HERE/tools/aoe1-qa":/scripts:ro -v "$D":/out aoe1-base:latest bash -c '
  export JAVA_HOME=$(ls -d /usr/lib/jvm/java-2[5-9]-* | head -1)
  /opt/aoe2-recomp/ghidra_12.2_PUBLIC/support/analyzeHeadless /proj empiresx '"$MODE"' -scriptPath /scripts \
    -postScript DecompileFuncs.java /out/'"$OUT"'.c '"$*"'; chmod -R a+rwX /out /proj' > "$D/$OUT.log" 2>&1
tail -3 "$D/$OUT.log"; ls -la "$D/$OUT.c"
