// Age of Empires: The Rise of Rome inside WasmArch. The port's own page (web/index.html and page.js, patched:
// patches/aoe1/0024) runs in WasmArch's frame with its lobby hidden; this puts the options where that page reads
// them and hands leaving the game back to WasmArch. Nothing of the port is copied here.
//   ctx: options (by key, from game.json), user, launch ({host, join, room}), exit(message), log(line)
const HIDE = '#setup, #online-btn, #hud-saves-btn, #hud-invite-btn, #hud-room-pill, #retry-btn, .hud-brand { display: none !important; }';
const DIR = 'aoe1';

// the controller (WasmArch's rts-pad.js): the game's keys, and where its command buttons and minimap are
const PAD = {
  keys: { up: ['.', 'Period', 190], down: ['h', 'KeyH', 72], left: [',', 'Comma', 188], right: null, menu: ['F10', 'F10', 121] },
  commands: (w, h) => ({ x: 163, y: h - 92, dx: 54, dy: 58, cols: 6, rows: 2 }),
  minimap: (w, h) => ({ x: w - 119, y: h - 66 }),
  zoomReset: () => window.setZoom?.(1),
};

// ] does what F3 (pause) does: the key is handed on as F3, before the port and SDL hear it. F3 itself is untouched.
function bracketIsF3(e) {
  if (e.code !== 'BracketRight' || e.ctrlKey || e.altKey || e.metaKey) return;
  if (['INPUT', 'TEXTAREA', 'SELECT'].includes(e.target?.tagName)) return; // typed as text there
  e.preventDefault();
  e.stopImmediatePropagation();
  e.target.dispatchEvent(new KeyboardEvent(e.type, { key: 'F3', code: 'F3', keyCode: 114, which: 114,
    shiftKey: e.shiftKey, repeat: e.repeat, bubbles: true, cancelable: true }));
}

export async function start(ctx) {
  // before page.js and the game add their own listeners
  for (const type of ['keydown', 'keyup']) addEventListener(type, bracketIsF3, true);
  const o = ctx.options;
  const keep = (key, value) => localStorage.setItem(key, String(value));
  keep('aoe2.player', ctx.user);
  keep('aoe2.scale', o.scale);
  keep('aoe2.volume', o.volume / 100);
  keep('aoe1.zoom', o.zoom / 100);
  keep('aoe1.ui', o.ui);
  if (Number(o.debug)) sessionStorage.setItem('aoe2.debug', '1'); else sessionStorage.removeItem('aoe2.debug');

  // the page reads these from its address
  const q = new URLSearchParams();
  if (o.res) q.set('res', o.res);
  q.set('autosave', o.autosave);
  const { host, join, room } = ctx.launch;
  if (host) { q.set('host', '1'); q.set('room', room); }
  if (join) { q.set('join', join); q.set('room', room); }
  history.replaceState(null, '', 'frame.html?' + q);
  window.wasmarch = { dir: DIR, exit: (message) => ctx.exit(message === 'The game exited.' ? '' : message) };

  const page = new DOMParser().parseFromString(await (await fetch('index.html', { cache: 'no-cache' })).text(), 'text/html');
  for (const el of page.querySelectorAll('head style, head link[rel="stylesheet"]')) document.head.append(document.adoptNode(el));
  for (const el of page.querySelectorAll('script')) el.remove();
  document.body.replaceChildren(...[...page.body.childNodes].map((n) => document.adoptNode(n)));
  const hide = document.createElement('style');
  hide.textContent = HIDE;
  document.head.append(hide);
  const script = document.createElement('script');
  script.src = 'page.js';
  script.onerror = () => ctx.exit('Could not load the game’s page.');
  document.body.append(script);
  if (Number(o.controller ?? 1)) {
    const { rtsPad } = await import('/rts-pad.js');
    rtsPad(document.getElementById('canvas'), PAD, Number(o.padspeed) || 100);
  }

  const stored = (key) => Number(localStorage.getItem(key));
  return {
    setVolume: (v) => window.setVolume?.(v / 100),
    audioContexts: () => window._audioContexts || [],
    focus: () => document.getElementById('canvas')?.focus(),
    // zoom, sizes and volume can be changed from the game's own top bar: kept with the account
    options: () => ({ zoom: Math.round(stored('aoe1.zoom') * 100) || 100, ui: stored('aoe1.ui') || 0,
      scale: localStorage.getItem('aoe2.scale') || 'smooth', volume: Math.round(stored('aoe2.volume') * 100) }),
    quit: () => { try { activeModule?.closeRelay?.(); } catch {} },   // page.js's own global
  };
}
