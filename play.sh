#!/usr/bin/env bash
# Serves the built game at http://localhost:8642 (Ctrl+C stops it), with its multiplayer relay on 8643.
# Only this computer can reach it: the server hands out the whole install, your copy of the game, to any visitor, so
# put a login in front before opening it further. Browsers also need HTTPS for any address but localhost.
set -euo pipefail
cd "$(dirname "$0")"
[[ -f src/build/web/aoe2.wasm ]] || { echo "not built yet: run ./setup.sh" >&2; exit 1; }
t=(); if [[ -t 0 ]]; then t=(-it); fi
exec docker run --rm --init "${t[@]}" --name aoe1-on-browser -w /src -e PYTHONDONTWRITEBYTECODE=1 \
  -p 127.0.0.1:8642:8642 -p 127.0.0.1:8643:8643 -v "$PWD/src:/src:ro" -v "$PWD/iso/game:/game:ro" \
  aoe1-base:latest bash -c '
    PY=/opt/aoe2-recomp/venv/bin/python
    $PY -I tools/net/relay.py --host 0.0.0.0 --ws-port 8643 --tcp-port 8644 --no-watch &
    $PY -I tools/web/serve.py --host 0.0.0.0 --port 8642 --install /game --cache-dir /tmp/cache --no-watch &
    wait -n'
