#!/usr/bin/env node
// Rendu de la vidéo de présentation : Chrome sans fenêtre capture chaque image de presentation.html,
// ffmpeg les assemble avec la musique. Aucune dépendance npm (WebSocket intégré à Node ≥ 22).
//
//   node docs/video/render.mjs --music ~/Downloads/LALABOB.m4a            → docs/video/out/lalabob.mp4
//   node docs/video/render.mjs --stills 3,17.5,40                         → images PNG de contrôle
//   options : --fps 30  --from 0  --to 83.8  --out chemin.mp4  --scale 1  --page intro.html (autre animation)
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const args = Object.fromEntries(process.argv.slice(2).reduce((acc, a, i, all) => {
  if (a.startsWith('--')) acc.push([a.slice(2), all[i + 1] && !all[i + 1].startsWith('--') ? all[i + 1] : true]);
  return acc;
}, []));
const fps = +(args.fps || 30);
const scale = +(args.scale || 1);
const outDir = path.join(here, 'out');
fs.mkdirSync(outDir, { recursive: true });

const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'lalabob-video-'));
const chrome = spawn(CHROME, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--hide-scrollbars',
  '--force-device-scale-factor=1', '--window-size=1080,1920', '--allow-file-access-from-files', '--no-first-run', 'about:blank'],
  { stdio: ['ignore', 'ignore', 'pipe'] });

const sleep = ms => new Promise(r => setTimeout(r, ms));
async function devtoolsPort() {
  const f = path.join(profile, 'DevToolsActivePort');
  for (let i = 0; i < 100; i++) { if (fs.existsSync(f)) return fs.readFileSync(f, 'utf8').split('\n')[0]; await sleep(100); }
  throw new Error('Chrome ne répond pas');
}

let ws, nextId = 1;
const pending = new Map(), waiters = [];
function send(method, params = {}) {
  const id = nextId++;
  ws.send(JSON.stringify({ id, method, params }));
  return new Promise((res, rej) => pending.set(id, { res, rej }));
}
const once = method => new Promise(res => waiters.push({ method, res }));

async function main() {
  const port = await devtoolsPort();
  const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  const page = targets.find(t => t.type === 'page');
  ws = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise(r => ws.addEventListener('open', r, { once: true }));
  ws.addEventListener('message', e => {
    const m = JSON.parse(e.data);
    if (m.id && pending.has(m.id)) { const p = pending.get(m.id); pending.delete(m.id); m.error ? p.rej(new Error(m.error.message)) : p.res(m.result); }
    else if (m.method) { for (let i = waiters.length - 1; i >= 0; i--) if (waiters[i].method === m.method) { waiters[i].res(m.params); waiters.splice(i, 1); } }
  });
  await send('Page.enable');
  await send('Emulation.setDeviceMetricsOverride', { width: 1080, height: 1920, deviceScaleFactor: scale, mobile: false });
  await send('Emulation.setDefaultBackgroundColorOverride', { color: { r: 0, g: 0, b: 0, a: 1 } });
  const loaded = once('Page.loadEventFired');
  await send('Page.navigate', { url: pathToFileURL(path.join(here, String(args.page || 'presentation.html'))).href });
  await loaded;
  await send('Runtime.evaluate', { expression: 'document.fonts.ready.then(() => true)', awaitPromise: true });
  const duration = (await send('Runtime.evaluate', { expression: 'window.DURATION', returnByValue: true })).result.value;

  const shot = async (t, format = 'png') => {
    await send('Runtime.evaluate', { expression: `render(${t})` });
    const r = await send('Page.captureScreenshot', format === 'png' ? { format } : { format, quality: 94 });
    return Buffer.from(r.data, 'base64');
  };

  if (args.stills) {
    for (const t of String(args.stills).split(',').map(Number)) {
      const f = path.join(outDir, `still-${t.toFixed(2)}.png`);
      fs.writeFileSync(f, await shot(t));
      console.log(f);
    }
    return;
  }

  const from = +(args.from || 0), to = Math.min(+(args.to || duration), duration);
  const music = args.music ? path.resolve(String(args.music).replace(/^~/, os.homedir())) : null;

  // Bande son : le fader et le potard de filtre de l'animation agissent sur la musique (window.audioAt).
  // Les valeurs sont lues 100 fois par seconde et envoyées à ffmpeg (asendcmd → volume et deux passe-bas,
  // 24 dB/octave). Seuls les changements sont écrits.
  let audioFilter = null;
  if (music) {
    const samples = (await send('Runtime.evaluate', {
      expression: `(() => { const a = []; for (let t = ${from}; t <= ${to} + .01; t += .01) { const v = audioAt(t); a.push([t, v.gain, v.cutoff]); } return a; })()`,
      returnByValue: true,
    })).result.value;
    let lines = [], lastG = 1, lastC = 20000;
    for (const [t, g, c] of samples) {
      const parts = [];
      if (Math.abs(g - lastG) > .002) { parts.push(`volume@v volume ${g.toFixed(4)}`); lastG = g; }
      if (Math.abs(Math.log(c / lastC)) > .005) { parts.push(`lowpass@a frequency ${Math.round(c)}`, `lowpass@b frequency ${Math.round(c)}`); lastC = c; }
      if (parts.length) lines.push(`${(t - from).toFixed(3)} ${parts.join(', ')};`);
    }
    const cmdFile = path.join(outDir, 'mixage.cmd');
    fs.writeFileSync(cmdFile, lines.join('\n') + '\n');
    audioFilter = lines.length ? `asendcmd=f='${cmdFile}',volume@v=volume=1:eval=frame,lowpass@a=f=20000,lowpass@b=f=20000` : 'anull';
    console.log(`Mixage : ${lines.length} réglages appliqués à la musique`);
  }

  // --audio-only : seulement la bande son traitée (pour l'écouter vite).
  if (args['audio-only']) {
    if (!music) throw new Error('--audio-only demande --music');
    const outA = args.out ? path.resolve(args.out) : path.join(outDir, 'bande-son.m4a');
    const a = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-ss', String(from), '-t', String(to - from), '-i', music, '-af', audioFilter, '-c:a', 'aac', '-b:a', '256k', outA], { stdio: 'inherit' });
    await new Promise(r => a.on('close', r));
    console.log(outA);
    return;
  }

  const out = args.out ? path.resolve(args.out) : path.join(outDir, 'lalabob.mp4');
  const ff = ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(fps), '-c:v', 'mjpeg', '-i', '-'];
  if (music) ff.push('-ss', String(from), '-i', music);
  ff.push('-map', '0:v');
  if (music) ff.push('-map', '1:a', '-af', audioFilter, '-c:a', 'aac', '-b:a', '256k', '-shortest');
  ff.push('-c:v', 'libx264', '-preset', 'slow', '-crf', '16', '-pix_fmt', 'yuv420p', '-profile:v', 'high', '-r', String(fps), '-movflags', '+faststart', out);
  const enc = spawn('ffmpeg', ff, { stdio: ['pipe', 'inherit', 'inherit'] });
  const frames = Math.round((to - from) * fps);
  const start = Date.now();
  for (let i = 0; i < frames; i++) {
    const buf = await shot(from + i / fps, 'jpeg');
    if (!enc.stdin.write(buf)) await new Promise(r => enc.stdin.once('drain', r));
    if (i % 60 === 0) process.stdout.write(`\r${i}/${frames} images (${((Date.now() - start) / 1000).toFixed(0)} s)`);
  }
  enc.stdin.end();
  await new Promise(r => enc.on('close', r));
  console.log(`\n${out}`);
}

main().catch(e => { console.error(e); process.exitCode = 1; }).finally(() => {
  try { ws?.close(); } catch {}
  chrome.kill();
  setTimeout(() => fs.rmSync(profile, { recursive: true, force: true }), 300);
});
