# Notes

Addresses are virtual addresses in the Gold Edition's `EMPIRESX.EXE` unless said otherwise.

## The exe

- Age of Empires and Age of Empires II share the Genie engine, down to the hand-written resumable inflate (0x527E2B
  here, 0x6074CB in `age2_x1.exe` 1.0; 0x525B0B in UPatch HD's exe) and the threaded-code sprite blitter (`THIS_COD`).
- The native debug build must use clang (`CC=clang`): `RECOMP_ITAIL` needs `musttail`. With gcc -O1 the stack overflows
  in the blitter on the Single Player screen.

## Checking it against the original

The original ran under Wine (`wine explorer /desktop=aoe,800x600 EMPIRESX.EXE NOMUSIC NOSTARTUP`; without a virtual
desktop Wine refuses the 8bpp mode). The same screens came from the native build with `AOE2_DUMP_SURFACES=1` and
`kill -USR1`, and were compared pixel by pixel. Terrain, fog, sprites and interface are identical. Text has the same
shapes, with some strings centred 0-2 px differently, because Wine rounds unhinted advances where Windows uses the
font's `hdmx` widths.

## Music

The game plays its CD's audio tracks through MCI's CD-audio device. `src/linux/cdaudio.c` (patch 0008) answers those
calls from `cdaudio/trackNN.mpg`. The menu plays track 2 once; a game plays from track 5 to the end of the disc. Track
15 is looped on one screen, only when the disc has exactly 15 tracks (0x47DD7E), as The Rise of Rome's does.
`AOE2_TRACE_CDAUDIO=1` traces it.

## The computer players had no build lists

They sat at three villagers in the Stone Age all game. The game loads the list's name with `LoadString` at ids
158000 + n, and Windows looks only at the low word of an id (26928 + n). The port's `LoadString` used the whole id and
found nothing. Fixed in patch 0013. The list is chosen when a game starts, so a game saved before the fix stays stuck.

## Long games ran out of memory

Each guest thread got a 4 MB stack that was never freed, and each multimedia timer is a thread: 2-4 a minute for
streamed sound. Patch 0014 frees them.

## Widescreen: UPatch HD

UPatch HD's `EMPIRESX.EXE` imports `Init1` to `Init64` from its `up.dll`: hooks with their own register conventions
and return-address checks. The port recompiles one image, so `docker/aoe1-upatch-merge.py` makes `up.dll` part of the
exe (`EMPIRESX.UPM`), and that is what gets recompiled.

The resolution is not a setting: UPatch's settings program holds 13 whole builds of the exe, and `ResNum` in the
registry must name the same one. The builds differ only in about 125 constants inside the same instructions. The merge
lists those places in a section, `.upvar`, and the lifter (patch 0012) makes those instructions read their constant
from the mapped image, so one recompiled program runs any of the 13.

`up.dll` hashes the running exe and checks its path and some neighbouring files, so UPatch's own `EMPIRESX.EXE` stays
beside the merged one (patch 0011).

## Autosave

The game never had one. Patch 0015 (`src/linux/autosave.c`) calls the world's own save method (vtable +0xD8, 0x51E0C0)
from the host's poll hook, always between frames, rather than the game's `save_game` (0x501250), which also closes
dialogs, unpauses and renames the game. These addresses are in UPatch HD's exe; with the plain exe it stays off. It is
off in multiplayer. The newest three are kept.
