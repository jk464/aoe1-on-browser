# Build history and checks

Dated log of how the patches were made and checked. [notes.md](notes.md) is the short version; the test harness and
what is unfinished are in [qa.md](qa.md). Image names and paths that no longer exist (`aoe-wine`, `build_aoe1`, `aoc`)
are from the larger setup this was split from.

## aoe1 runs The Rise of Rome on aoc's port (2026-12-14)

The Genie engine is shared: EMPIRESX.EXE has the same hand-written resumable inflate (0x527E2B; age2_x1 1.0's 0x6074CB)
and threaded-code sprite blitter (THIS_COD). There is no UserPatch for AoE1; UPatch HD (unofficial, RoR only) gives widescreen, from the player's own zip
(below). `patches/aoe1/` against aoe2-on-browser 3536166, each with a header:
0001/0002 copies of aoc's 0003 (lifter) and 0006 (function names); 0003 widescreen inert (AoE1 has its own 640/800/1024);
0004 the host (registry values Setup writes, exe at the install root, the disc's fonts registered, inflate address,
no TMousePointer global: the host arrow shows only when the game draws no cursor); 0005 Indeo 4/3 accepted (iv41/iv32;
the AVIs are transcoded to MPEG-1 like aoc's); 0006 the page (EMPIRESX.EXE, disc label AOE, titles; the resolution
choice hidden); 0007 pcrecomp 0012-0015 (applied to win32hle's copy by native.mk/web.mk; FreeType added to both):
fonts registered by the host, GDI's tmHeight/ascent (VDMX, else OS/2 win metrics), no smoothing on an 8bpp DC,
glyphs at their hdmx/hinted advances and synthetic bold as GDI makes it (FT_Outline_Embolden ppem/24, +1 px a glyph);
0008 the music: MCI's CD-audio device (`src/linux/cdaudio.c`) playing `cdaudio/trackNN.mpg` with pl_mpeg into a
win32hle audio stream. The game opens it by type id, plays track 2 once on the menu (to 3, not looped: the game's
choice), in a game from track 5 to the end of the disc with MCI_NOTIFY, track 15 looped on one screen only when the disc has exactly 15 tracks (0x47DD7E; RoR's track 15 is its 1:28 credits theme), and on MM_MCINOTIFY starts over when its
play/notify count balances (handler 0x451AA4). `AOE2_TRACE_CDAUDIO=1` traces it; `SDL_AUDIODRIVER=disk` records
the native build's output to check levels. 0009 the page updates a cached install: upstream's never looks again once
`.complete` is in OPFS (so the music never reached a browser that had played before); it now keeps the bundle's tag
in `.install-tag` and, when the server's differs, fetches the manifest's missing or resized files (the game's own
writes only when missing). aoc's page has the same gap (no patch there yet). 0010 the page's Alt+L/M/H by key place (`e.code`):
on a Mac Option+L types `¬`, so `e.key` never matched; the page says Option there. aoc's page has the same bug.
- 0013 (2026-12-15, pcrecomp 0016): `LoadString` uses an id's low word only, as Windows does. The game asks for the AI's
  build lists at 158000 + n (they are at 26928 + n), so every computer player had none: 3 villagers, Stone Age all game.
  Chosen at game start, so a game saved before the fix stays stuck. 0014 (pcrecomp 0017): a guest thread's 4 MB stack is freed when it ends
  (a multimedia timer is a thread, 2-4 a minute for streamed sound: long games ran out of memory). aoc's win32hle has both
  faults, not patched or tried there. Checked natively with the clock sped up (LD_PRELOAD on clock_gettime) and player stats read from
  guest memory (floats 102,103,101,10 at attributes 23-26; 0-3 food/wood/stone/gold, 6 age, 11 population), and in Chromium.
  `build_aoe1` runs native.mk's `.patched` rule first: web.mk alone ignores a new pcrecomp patch when a copy exists.
- 0015 (2026-12-15): autosave, which the game never had (`src/linux/autosave.c`): every 5 minutes of play (`?autosave=N`
  minutes, 0 = off; `AOE1_AUTOSAVE` natively) a single-player game goes to `savegame/Autosave <date> <time>.gmx`, newest 3
  kept. From the host's poll hook (the game pumps messages in one place, its main loop, so always between frames) it calls
  the world's own save (vtable +0xD8, 0x51E0C0), not the game's `save_game` (0x501250: that also closes dialogs, unpauses,
  renames the game). Addresses are UPatch's exe's; with the plain exe it stays off. Useful globals: game 0x580E38 (+0x1B0
  mode, 4 = playing; +0x3F4 world, whose +4 is the clock; +0x97D single player), current panel 0x5830F4 (+0x1C name).
  Off in multiplayer: a restore needs the same file from every player. Each autosave also makes cloud sync upload, so
  its 10 newest automatic copies cover about 50 minutes of play (plus one a day). About 100-160 ms a save early in a
  game; not timed late in a big one.
- 0016 (2026-12-16, pcrecomp 0018): zoom on the map and a scale for the interface (`src/linux/zoom.c`, its header has the how).
  In a game the picture is put together from layers: the map (the game's own view panel, resized to picture / zoom), the
  bars cut in three, the texts over the map, dialogs and pointer at the scale; the mouse is mapped back the same way. Below
  100% the game is asked for a bigger screen (its own `set_screen_size` 0x41BE20, up to 3840x2160) after moving the
  layout constants patch 0012 reads from the image; every whole screen's constructor (0x468150, the one function hooked by
  `widescreen_hooks.h`) puts the size back first. Useful: the open dialog 0x5830F0 (the current panel 0x5830F4 stays
  "Game Screen"), a panel's children list +0x58 `{panel, prev, next}`. The score's lines each hang on the one below and the
  game's resize goes over them only twice: `settle_children`. Page: wheel, Alt+Plus/Minus/0, top bar; "UI" Auto is 100%
  to 720 rows, 150% at 1080, 200% at 1440; localStorage `aoe1.zoom`, `aoe1.ui`. The game sends a picture only when the page
  has drawn the last (`g_layers_busy`): without it a slow page queued them without end. Natively `AOE1_ZOOM`,
  `AOE1_UI_SCALE`, `AOE1_LAYERS=0` off. Menus and whole screens are not scaled; multiplayer not tried with it.
- 0017 (2026-12-16): typed text shows as it is typed. `edit_overlay.c` drew the EDIT controls into the primary when that
  changed, and on the Save Game screen nothing changes it while one types. Now over each shown frame, from
  `hle_screen_rgb_hook`. aoc's copy of `edit_overlay.c` still draws the old way (not checked or patched there).
- 0018 (2026-12-16): a click on the game locks the mouse (pointer lock; Esc or Alt+L lets go, the next click takes it
  again). Page only, no rebuild. That click's press and release both go in by `web_input_button`: SDL would see the press
  but not the release, and drop its next click. Checked in Chromium and Firefox in the menus. aoc's page is as before.
- 0020 (2026-12-16): 2560x1600 (`?res=2560x1600`), so 16:10 goes 1280x800, 1440x900, 1680x1050, 1920x1200 (UPatch's own)
  and 2560x1600. `docker/aoe1-upatch-height.py` (setup's `upatch_aoe1`, marker `game/.upatch-taller`) makes it from UPatch's
  2560x1440: the constants that differ between 1920x1080 and 1920x1200 moved by the rows; its EMPIRESX.EXE unchanged
  (up.dll's hash), ResNum 12 in `upatch/2560x1600/upatch.ini`; and its own pictures file `data2/int_1600.drs` (62 MB), which
  its UPM names instead of `Inter_up.drs`: the 8 pictures behind the menus (54000 + 100 * ResNum + 1..9) with rows shown
  twice, the briefing's table (n07) moved down instead. Another height of a width UPatch has would work the same way; a
  wider one than 2560 not (the bars' art and columns go by width). Checked natively (menus, game, zoom, achievements,
  briefing) and in Chromium (menus, game). Built from a build without the then unfinished qaprobe (0019).
- How it was checked: the original under Wine (`wine explorer /desktop=aoe,800x600 EMPIRESX.EXE NOMUSIC NOSTARTUP`;
  without a virtual desktop Wine refuses the 8bpp mode; installer needs `winecfg -v win98`), the same screens natively
  with `AOE2_DUMP_SURFACES=1` + `kill -USR1` (the raw 800x600 primary in `/tmp/aoe2-dump/`), compared pixel by pixel:
  terrain, fog, sprites, interface identical; text identical in shape, 0-2 px off in centring on some strings because
  Wine rounds unhinted advances where Windows (and we) use the font's hdmx widths (a mingw-built GDI probe under Wine
  printed Wine's widths: Arial Bold 13 px `e` = 7, hdmx says 8). Then the web build in Playwright Chromium.
- The native debug build must be clang (`CC=clang`): RECOMP_ITAIL needs `musttail`; gcc -O1 overflows the stack in
  the THIS_COD blitter (Single Player screen).
- **UPatch HD 1.2 R4 (widescreen), 2026-12-14.** Its terms forbid including it in other software or websites
  without its author's permission: each player uses their own copy, so nothing of it is in this repo and setup
  applies `iso/UPatch_HD_*.zip` (as downloaded) to `iso/game/`
  (`upatch_aoe1`, `docker/aoe1-upatch.sh`, marker `game/.upatch`; to undo, remove `game/` and re-run).
  How it works: its EMPIRESX.EXE imports `Init1..64` from `up.dll` (hooks with their own register conventions and
  return-address checks). The resolution is not a setting: UPatch's settings program (`app/gamex/Setup.exe`, Inno
  Setup) holds 13 whole EMPIRESX.EXE builds, `EMPIRESX.EXE$N` for ResNum N (0 1024x768, 1 1024x600, 2 1280x720,
  3 1280x800, 4 1280x1024, 5 1360x768, 6 1366x768, 7 1440x900, 8 1600x900, 9 1680x1050, 10 1920x1080,
  11 1920x1200, 12 2560x1440; MD5s in its script match), and ResNum in `HKLM\...\Age of Empires Expansion\1.1`
  must name the same one (`up.dll` picks the interface art from it; a mismatch starts at 800x600). The 13 builds
  differ only in ~125 constants inside the same instructions (86 imm32, 37 imm8, one disp8: widths, heights,
  layout), so setup makes all 13 in `game/upatch/<WxH>/` (EMPIRESX.EXE + .UPM, 38 MB), each UPM with a `.upvar`
  section listing where the builds differ, and the lifter (patch 0012, `lift_image.py`) makes those instructions
  read their constant from the mapped image: one lift runs any build. The page's `?res=WxH` sets `AOE1_RES` in the
  game, which maps `upatch/<WxH>/EMPIRESX.UPM`, copies that build's EMPIRESX.EXE to the root (up.dll hashes it) and
  sets ResNum; setup's `AOE1_RES` (default 1920x1080) is the default and the build lifted (copied to `iso/game/`).
  Checked: 1280x720 natively against UPatch's own 1280x720 exe under Wine (same layout), 2560x1440 boots.
  `aoe1-upatch-merge.py` makes each `EMPIRESX.UPM`:
  `up.dll` relocated to 0x7F0000 as sections `.upcode/.uprdata/.updata`, its imports joined to the exe's
  (`.upimp`), the exe's up.dll slots bound in place, an aligned table of the exports (the slots are unaligned in
  `.rsrc`, and the lifter seeds only aligned dwords), code sections' VirtualSize up to their raw size (hooks jump
  into `.text` padding, 0x536795-0x537000), and an entry stub calling DllMain then 0x528F78. The build lifts the
  UPM; `EMPIRESX.EXE` beside it stays UPatch's own, because `up.dll` hashes the running exe (MD5, must be one of
  its builds, else "Unsupported mod") and checks it is `<EXE Path>\EMPIRESX.EXE` by length (EXE Path `C:`).
  Patch 0011 (`src/linux/upatch.c`): that registry, GetFileAttributesExA, DisableThreadLibraryCalls, CryptoAPI MD5;
  the module named EMPIRESX.EXE; the inflate override also at 0x525B0B (`overrides.txt` `sig=`); the page checks
  the UPM; the manifest carries mtimes so cached installs refetch same-size changed files. `up.dll` also checks
  that `up.dll`, `wndmode.dll` (never loaded: Wnd=0), `gamex/Launcher.exe`, `gamex/up.ini`, `screenshots/` exist
  (the host makes `screenshots/` at start: empty, it is not in the page's manifest).
  UPatch's MIDI-music option plays `sound/xmusic*.mp3` (not copied); the CD tracks still play. Checked natively
  and against UPatch's own exe + `up.dll` under Wine at 1920x1080 (layout identical), then menus and a random-map
  game in Playwright Chromium (headless software GL at 1920x1080 is slow: screenshots need minutes). Wine notes: its installer
  needs .NET 4 (registry check) and its terms ticked; the settings program needs a newer Windows version than
  the prefix's win98.
- Gaps: `MIDIMUSIC` (the MIDI files in sound/) has no synth, so only the CD tracks play. The music volume most likely goes
  through the mixer's CD line (winmm mixer* imports; the CD open calls 0x450D90 after it), which win32hle does not
  have: the music plays at its recorded level. The AoE1 TMousePointer global is not
  known (the game draws its own cursor anyway). Multiplayer: hosting through aoe1-relay works
  (room created, lobby up, 2026-12-14); a second player joining is not tried yet.
