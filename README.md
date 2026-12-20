# aoe1-on-browser

Age of Empires: The Rise of Rome (1998) in the browser: the original program, recompiled to WebAssembly from your own
Gold Edition disc.

This is a set of patches and build scripts on top of
[aesaganda/aoe2-on-browser](https://github.com/aesaganda/aoe2-on-browser), which does the hard part for Age of Empires
II: The Conquerors: it translates the x86 program to C ahead of time (with
[pcrecomp](https://github.com/sp00nznet/pcrecomp)), provides Win32 and DirectX, and builds the result with Emscripten.
Both games share the Genie engine, so the same port can run the first game's `EMPIRESX.EXE`. The patches here make it
do so.

**No game files are here, and nothing made from them.** You need your own copy. Not affiliated with Microsoft or any of
the projects named here.

## What works

- Menus, random maps, scenarios, campaigns with their cinematics, the scenario builder, saving and loading
- The music, from the CD's audio tracks
- Widescreen up to 2560x1600 with your own copy of UPatch HD
- Zoom on the map and a scale for the interface, typed text that shows, click-to-lock mouse, right-drag map panning
- Computer players that no longer stall with no houses
- Autosave every 5 minutes of play in single-player games (with UPatch HD only)

Known gaps:

- Multiplayer: hosting a room through the relay works; a second player joining has not been tried
- The music volume slider most likely does nothing, and there is no MIDI music

## What you need

A Linux machine with Docker, git, 7z and python3, and in `iso/`:

| File | Needed? |
|---|---|
| Age of Empires **Gold Edition** disc image (`.iso`, raw `.img`/`.bin`, or zipped) | Yes |
| Bin/cue image of The Rise of Rome's disc, or the original Age of Empires disc | For the music |
| `UPatch_HD_*.zip`, as downloaded (made with 1.2 R4.1) | For widescreen and autosave |

The patches are made for one `EMPIRESX.EXE`, the Gold Edition's (1,513,984 bytes, SHA-256 `8e0e6d04…7215845`).
`setup.sh` stops if yours is another.

## Build and play

```bash
git clone https://github.com/jk464/aoe1-on-browser
cd aoe1-on-browser
mkdir iso          # put your files in it
./setup.sh         # about 10 minutes on 8 cores, plus building the Docker images (7 GB) the first time
./play.sh          # then open http://localhost:8642
```

In the page's address, `?res=2560x1440` picks a widescreen size and `?autosave=10` the minutes between autosaves
(0 turns it off).

`play.sh` listens on this computer only. **Keep it private:** the server hands your whole game install to any visitor, so
put a login in front before opening it to anyone else. Away from `localhost`, browsers also need HTTPS
(SharedArrayBuffer).

## What is here

- `setup.sh`: installs the game from the disc with its own Setup under Wine, rips the music, applies UPatch HD, clones
  aoe2-on-browser at the revision the patches are made against, patches it and builds it in Docker
- `patches/aoe1/`: the changes to aoe2-on-browser, each with its reason at the top
- `docker/`: the toolchain and Wine images, and the steps `setup.sh` runs in them
- `docs/notes.md`: how it works and what was found on the way; `docs/history.md`: the dated build log
- `tools/`: the headless test harness and Ghidra decompile script (`docs/qa.md`), and an `empires.dat` editor

## Licences

aoe2-on-browser has no licence at the time of writing, and the patches quote lines of it, so this repository gives no
licence either. UPatch HD's terms forbid including it in other software: nothing of it is here, and the scripts work on
the copy you downloaded.
