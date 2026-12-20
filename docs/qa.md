# Test harness, decompiling and unfinished work

As of 2026-12-17. Scripts are in `tools/aoe1-qa/`.

## aoe1 QoL work and the headless test harness (2026-12-16, not yet patches)

Goal: Definitive-Edition-style QoL in the aoe1 port. Wanted: walkable farms, farm reseed (DE: right-click an exhausted
farm; also wanted: automatic reseed), auto-gather after a villager builds a drop-off (Storage Pit etc: nearest wood/stone/gold),
gates, auto-explore, rally points (unit and villager), attack-move (A + right-click), Shift+click queues 5, Ctrl+click multi-building
queue, right-drag pan, Backspace to last event, pop cap above 50. (Alt+Enter needs nothing: pcrecomp's `win32hle/screen.c` already toggles
full screen on Alt+Enter and F11, and the page's help lists it. The population limit is shown on the Single Player Game screen ("Population Limit: 50")
but Scenario Settings has no control for it; it needs the settings field found and overridden, an engine item.) Dropped: rebindable hotkeys. Order of attack
: page-only items, then input/selection hooks, rally points, farms, new logic (auto-explore, gates last).
- What DE adds is from Microsoft's own "What's new in Age of Empires: Definitive Edition" (ageofempires.com/news/whats-new-age-empires-definitive-edition-2/).
  DE has walkable farms, but only manual reseed, no gates, no auto-scout. Base game / UPatch HD already give `.` (idle villager, base)
  and `,` (idle military, UPatch HD 1.1 R3); no mod found for walkable farms/reseed/gates/auto-explore (Rome Returns, 5thLegacy and the AoE1 QoL
  mod were only skimmed): they are total conversions on AoC's engine and won't run on our UPatch-exe lift.
- **Harness**: `tools/aoe1-qa/qa.sh` (`up`, `start`, `to-game`, `click` (SCREEN px; 1024x768 picture sits at 160,120, scale 1.25), `shot`,
  `log`, `stop`) and `load-save.sh` (loads the first saved game). It runs the native clang build in the `aoe1-dev` image (`docker/Dockerfile.dev`) (has gdb, clang,
  xdotool, Xvfb; no strace; gdb needs `--cap-add SYS_PTRACE` which the container lacks) as container `aoe1-qa`, with a PRIVATE copy of
  the install in `logs/qa/game` (never the live `iso/game`). Rebuild in 30 s: in /src (= src/)
  `make -j8 -f tools/native/native.mk CC=clang OBJ=build/native-clang/obj BIN=build/native-clang/aoe2.new` (first run
  `make -f tools/native/native.mk build/native/pcrecomp/.patched`). Use `BIN=/src/build/native-clang/aoe2.new`. Menu clicks at 1024x768 are
  not `session.sh to-game`'s 800x600 ones: Single Player (800,515), Random Map (800,395), Start (540,1030), Saved Game (800,795),
  list entry (240,266), OK (400,1030). Natively the game uses UPatch's exe (`orig/empiresx.exe` = the UPM).
- **Probe** `src/src/linux/qaprobe.c` (`patches/aoe1/0019-qa-probe.patch`: the file plus its lines in native.mk, web.mk and main.c; inert unless `AOE1_QA` is set): with
  `AOE1_QA=<file>` it runs commands from the file at each poll, answers on stderr (`[qa] ...` in game.log): `type N`, `types`, `objs [T]`,
  `mem A N`, `ch A o1 o2..` (follow pointers), `dump A LEN FILE`. Write the command file, wait 3 s, read `qa.sh log`.
- **Test save**: a Tool Age game with farms, walls and 4 villagers (type 4 near (30.7,52.3)), farms at (40.5,46.5) and
  (39.5,52.5), Granary (39.5,49.5), Town Center (34.5,43.5). Save your own like it and copy it only into the harness copy.
  Farms cannot be built in a fresh game (Tool Age needed).
- **UPatch-exe addresses** (`autosave.c` has more): game pointer 0x580E38 (plain exe: 0x585E88), world = game+0x3F4, map = world+0x28, player i =
  U(U(world+0x40)+4*i) (me = 1 in single player), its unit types U(p+0x24)[j] (count S(p+0x22)), objects in lists +0x28 active / +0x2C sleeping
  (node: +4 next, +0 object). Object: +4 id, +8 type, +0x38 x, +0x3C y, +0x48 state, +0x4E kind byte (80 building, 70 unit, 25 doppelganger). Type:
  +4 kind, +0x10 id, +0x14 class (all buildings 3 incl. the Farm; walls 27; villagers 0), +0x26 hp, +0x28 los, +0x30/+0x34 size radius,
  +0x65 fog. Map: +4 tile array (144x144 on Large; 24-byte records, word0 is the tile's screen position (+32,-16 per x), word1 terrain; building
  footprints are NOT marked there), +8 width, +0xC height. The plain exe's addresses (botstate.c, bot/replay diff) are different: re-find, don't reuse.
- **Walkable farms, so far**: the DAT has no obstruction field for the Farm (unit 50, type 80 at record+0, name at +159; size radius at
  record+25/+29 floats; `tools/aoe1-datpatch.py` edits fields by unit id). Zeroing the size radius reaches the game (type +0x30 reads 0.000)
  but farms still block. Farm differs from other buildings only in a 1.6 radius pair at type +0xAC/+0xB0 and +0xDC; AoC's Farm record has
  class 49 and three zero flag bytes at about +107..+109 (vs 6,2,3 on other buildings), not yet decoded or tried. Static search for `kind == 80`
  checks finds almost none (the engine uses virtual methods): needs Ghidra's decompiler (in aoe1-base) on the building-placement and pathing code, or a
  pathing watch in the running harness. Probably an exe patch, like autosave.
- **Orders (working, 2026-12-17)**: the probe's `move X Y ID..` walks player 1's units through the game's own order builder
  `0x42B730` (UPatch exe): thiscall, ecx = the command issuer = `U(world+0x58)` (vtable 0x549904, +8/+0xC last command cache, +0x14 comm
  object = `game+0x18C`), stack args (unit pointer array, count, target object or 0, x, y as raw f32) `ret 0x14`. It builds the UPatch-format command and
  goes `0x42B6E0` -> `0x41EB10` -> `0x41EB30` (the "new command" entry: single player queues it through `0x41EAA0`/`0x428090` into the
  comm's queue, multiplayer sends via `0x422680`). The replays' older buffer layout (below) is the plain exe's and is not what this exe's
  entry takes. Only caller is `0x45E430` (the game's own right-click). Two traps: `hle_call_guest` at depth 0 reloads the saved
  registers (`mach_enter`), so set ecx AFTER `mach_enter()` and wrap the call; and `world` is not at a fixed address between runs.
  The older notes: a command is, after the 12-byte `>` message header, u32 command, i32 target object id (-1 = ground), u32 count, f32 x,
  f32 y, count x u32 unit ids: move = command 3, order on an object = 0, build = 0x66 (`66 type 1 x y ...`), train = 0x77, research 0x65.
- **Walkable farms, status 2026-12-17 (unsolved, parked)**: control `tools/aoe1-qa/walk.sh` (after `ROW=1 load-save.sh`; QA_NAME=x for a private
  container). Ruled out, each tried alone and together on the loaded test save, the villager still stops at the farm's edge (+0.5):
  the Farm type's size radii at +0x30/+0x34 (also +0x58..+0x60, +0xAC/+0xB0) zeroed live; the farm object moved to (100.5,100.5); its tile-list
  node cleared (tile = `U(U(map+0x8D8C)+4y)+0x18x`, list at +0x10); its type pointer swapped for a villager's; `empires_up.dat` zeroed (a loaded save
  keeps its own types: the type printed 1.5 after the DAT patch, so a DAT test needs a fresh game); and the footprint stamp skipped. That stamp
  is `0x4AAA10` (unstamp `0x4AAB20`): virtual methods of the unit (this = ecx = the object, this+8 = type), they call `0x517860`/`0x517b50`
  (`0x517a40`/`0x517d10` unstamp) which add 1 to a per-player byte grid and OR bits into the global mask grid `DAT_007d205c` (row pointers at
  0x7D205C, one dword a tile) and set tile byte +9 to 0xF; skipping them for unit id 50 worked (the trace saw the farm) and the masks then show no farm
  footprint, yet the walk was unchanged (experiment kept in `tools/aoe1-qa/experiments/walkfarm.c`: weak host functions + two lines of
  overrides.txt with `sig=5356578b7c241085ff8bf10f84ed0000` / `...84cb0000`; no re-lift needed, the rename is done on the generated C).
  The masks are terrain-like (bits 0x2/0x3), not objects. Per-player obstruction objects (`this[0]` row table, `[1]` world, `[2]` player,
  `[5]`/`[6]` = 144) are at e.g. 0x1dd41220 for player 1 (heap addresses move per run). Also: `0x449280` is the unit-vs-object
  overlap test (needs the other type's radii > 0 and a z overlap by type +0x38) and `0x50A600` kills/pushes objects in an area. The unit
  moving to the farm's centre stops 0.5 short of its edge from every side; moving to 47,52.5 stops at 45.5,54.5 (something else there). Not found:
  the planner. Next idea: trace which lifted functions run during a move (a build with RECOMP trace, `make native-trace`), or
  decompile what `0x41F780` dispatches for command 3 (move) and follow it to the unit's path/step code.
  Control result: a villager sent (30.7,51.4) to (46.5,52.5) goes round along y = 55.5.
- **Decompiling**: `tools/aoe1-qa/decompile.sh <name> <addr>..` runs Ghidra 12.2 headless in aoe1-base on `src/orig/empiresx.exe`
  (project `logs/ghidra`, first run ~3 min), C-like output in `logs/dec/<name>.c`. Much better than capstone.
- **Two sessions, one harness**: `qa.sh stop` kills every game in its container. Set `QA_NAME=x` for your own container (`aoe1-qa-x`),
  work folder (`logs/qa-x`, needs `game/` copied in). `qa.sh probe 'cmd'..` sends commands and prints only the new `[qa]` lines;
  `ROW=n load-save.sh` picks the nth saved game. A crash in the probe build prints the fault and a host stack (`addr2line -f -e aoe2.new`).

- **Right-drag pan (0022, 2026-12-17, confirmed working in a browser)**: `src/linux/rdpan.c`, via the linker's `--wrap=hle_input_mouse` (no pcrecomp patch). The camera is the
  player's struct +0x118/+0x11C (floats, tile coordinates; `U(U(world+0x40)+4*S(world+0x7C))`), the view follows each frame (it copies them to its
  +0x138/+0x13C); writing them scrolls. Iso tile 64x32 px: X = (x-y)*32, Y = (x+y)*16. A right press over the view (panel at
  `U(0x5830F4)+0x4B8`, x/y/w/h at +0xC/+0x10/+0x14/+0x18) is held back until it is a click or a drag. `AOE1_RDPAN=0` off. Checked natively
  (drag moves the camera as the maths says; a right click still orders units). Backspace-to-event can use the same two floats.

- **AI stall, solved (0023, 2026-12-17)**: a computer player builds nothing until the explored share of the map reaches its threshold
  (UPatch exe `0x4E1CB0`, AI+0x430 = 2 %; Gigantic = 1250 tiles); a start whose villagers keep home sits at 1.8 % for ever (stuck at pop 4, no
  House). `src/linux/aigate.c` passes the gate after `AOE1_AI_GATE` s (120). It supersedes 0021's nudge (`ainudge.c`, still in). The AI's own log:
  poke guest `0x580DD0` = 1 before a game loads, then read `game/ai/aoeai.txt` (`tools/aoe1-qa/aigame.sh`). Method: rename a lifted body
  `sub_X_lifted` in `build/lift/gen/*.c` and wrap it in a host file to log args/returns.
