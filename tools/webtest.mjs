// Runs one part of the browser test in real Chrome. webtest-all.mjs runs every part.
import { mkdirSync } from 'node:fs';
import { chromium } from 'playwright-core';
import { server, port } from './serve.mjs';

const base = process.env.BASE ?? `http://localhost:${port}/`; // BASE tests a published copy
mkdirSync('dist-test', { recursive: true });
const browsers = [];
const failures = [];
const check = (ok, what) => { console.log(ok ? 'PASS' : 'FAIL', what); if (!ok) failures.push(what); };

async function open(url) {
  // Separate browser processes, so tabs do not throttle each other.
  const b = await chromium.launch({ channel: 'chrome', headless: true, args: ['--use-angle=d3d11', '--enable-gpu', '--ignore-gpu-blocklist'] });
  browsers.push(b);
  const page = await (await b.newContext({ viewport: { width: 1280, height: 720 } })).newPage();
  page.errors = [];
  page.on('pageerror', (e) => page.errors.push(String(e)));
  page.on('console', (m) => { if (m.type() === 'error') page.errors.push(m.text()); });
  const t = Date.now();
  await page.goto(url);
  await page.waitForFunction(() => window.SCNet?.stats, null, { timeout: 60000 });
  page.loadMs = Date.now() - t;
  return page;
}
const stats = (p) => p.evaluate(() => window.SCNet.stats);
const until = (p, fn, arg, ms = 45000) => p.waitForFunction(fn, arg, { timeout: ms }).then(() => true, () => false);
const frames = (p, ms = 5000) => p.evaluate((ms) => new Promise((done) => {
  const d = []; let last = performance.now(); const end = last + ms;
  requestAnimationFrame(function f(now) {
    d.push(now - last); last = now;
    if (now < end) return requestAnimationFrame(f);
    d.shift(); d.sort((a, b) => a - b);
    done({ avg: +(d.reduce((a, b) => a + b) / d.length).toFixed(2), p95: +d[Math.floor(d.length * 0.95)].toFixed(2), max: +d.at(-1).toFixed(2) });
  });
}), ms);

const play = async (host, guest) => {
  await host.mouse.move(900, 330); await host.mouse.down();
  await guest.mouse.move(400, 330); await guest.mouse.down({ button: 'right' }); await guest.mouse.down();
};
const PICK = 1, FIGHT = 2;
// Readies everybody and takes the first card of every offer until the fight starts.
const begin = async (...pages) => {
  for (const p of pages) await p.keyboard.press('Enter');
  if (!await until(pages[0], (n) => window.SCNet.stats.phase === n, PICK, 15000)) return false;
  for (let i = 0; i < 80; i++) {
    if ((await stats(pages[0])).phase === FIGHT) return true;
    for (const p of pages) if ((await stats(p)).picks > 0) await p.keyboard.press('Digit1');
    await pages[0].waitForTimeout(300);
  }
  return false;
};
// The room grows a bit from room to room, but its doors are always on the middle lines.
// Unseen rooms first, or the walk could go back and forth between the start and a dead end.
const walk = { at: [0, 0], seen: new Set(['0,0']), path: [] };
const leave = async (...pages) => {
  const { doors, room } = await stats(pages[0]);
  const next = (d) => [walk.at[0] + [0, 1, 0, -1][d], walk.at[1] + [-1, 0, 1, 0][d]];
  const open = [0, 1, 2, 3].filter((d) => doors & (1 << d));
  const d = open.find((o) => !walk.seen.has(String(next(o)))) ?? open[0];
  const key = ['KeyW', 'KeyD', 'KeyS', 'KeyA'][d];
  // The party starts below the middle line; side doors are reached from there too.
  await Promise.all(pages.map((p) => p.keyboard.down(key)));
  const ok = await until(pages[0], (r) => window.SCNet.stats.room !== r, room, 12000);
  await Promise.all(pages.map((p) => p.keyboard.up(key)));
  walk.path.push('NESW'[d] + (ok ? '' : ' (failed)'));
  if (ok) {
    walk.at = next(d);
    walk.seen.add(String(walk.at));
  }
  return ok;
};
const joined = (p) => until(p, () => window.SCNet.stats.slot >= 0 && window.SCNet.stats.seq > 0);

const parts = {
  async shimmer() {
    const page = await open(base + '?shimmer=1');
    await until(page, () => window.SCNet.stats.shimmer !== 'not run');
    const text = (await stats(page)).shimmer;
    const [bad, all] = text.match(/\d+/g).map(Number);
    console.log(text);
    check(all > 50000 && bad / all < 0.002, 'moving camera does not change the static image');
  },
  async join() {
    const host = await open(base);
    const guest = await open(await host.evaluate(() => window.SCNet.link));
    check((await stats(guest)).host === false, 'invite link opens as guest');
    check(await joined(guest), 'guest joined and receives snapshots');
    await guest.keyboard.press('Digit3');
    check(await begin(host, guest), 'lobby, card picks and fight start');
    const x = (await stats(guest)).x;
    await guest.keyboard.down('KeyD');
    await guest.waitForTimeout(700);
    await guest.keyboard.up('KeyD');
    check(await until(guest, (x) => window.SCNet.stats.x > x + 2, x, 3000), 'guest movement goes through host');
    await play(host, guest);
    check(await until(guest, () => window.SCNet.stats.blends > 5, null, 20000), 'spells of two players blend');
    // Simulated: Playwright cannot truly hide a tab, so this covers the notice, not browser throttling.
    const hide = (v) => host.evaluate((v) => {
      Object.defineProperty(document, 'hidden', { value: v, configurable: true });
      document.dispatchEvent(new Event('visibilitychange'));
    }, v);
    await hide(true);
    check(await until(guest, () => window.SCNet.stats.status === 'Host is away', null, 5000), 'guest sees "Host is away"');
    await hide(false);
    check(await until(guest, () => window.SCNet.stats.status === '', null, 5000), 'notice clears');
    // A copied tab carries the host marker but must not become a second host.
    const popup = host.context().waitForEvent('page');
    await host.evaluate(() => { window.open(location.href); });
    const copy = await popup;
    await copy.waitForFunction(() => window.SCNet?.ready, null, { timeout: 30000 });
    check(await copy.evaluate(() => window.SCNet.isHost) === false, 'duplicated host tab is not a second host');
    await copy.close();
    await host.bringToFront();
    const before = (await stats(guest)).blends;
    await host.reload();
    await until(host, () => window.SCNet?.stats);
    check((await stats(host)).host === true, 'reloaded host is still host');
    check(await until(host, () => window.SCNet.stats.players === 2), 'guest rejoins reloaded host');
    check(await until(guest, (b) => { const s = window.SCNet.stats; return s.slot === 1 && s.seq > 0 && s.players === 2 && s.status === '' && s.blends < b; }, before), 'guest plays on in the new run');
    const address = host.url();
    await host.close();
    const again = await host.context().newPage();
    await again.goto(address);
    await again.waitForFunction(() => window.SCNet?.stats, null, { timeout: 30000 });
    check((await stats(again)).host === true, 'closed host tab reopened from its address hosts again');
    check((await stats(guest)).bad === 0, 'no malformed packets');
  },
  async dungeon() {
    const host = await open(base);
    const guest = await open(await host.evaluate(() => window.SCNet.link));
    check(await joined(guest), 'guest joined');
    check((await stats(guest)).mode === 1, 'dungeon is the default, guest knows');
    await guest.keyboard.press('KeyM');
    await guest.waitForTimeout(300);
    check((await stats(host)).mode === 1, 'guest cannot change the mode');
    check(await begin(host, guest), 'run starts');
    check(await until(guest, () => window.SCNet.stats.cleared && window.SCNet.stats.doors > 0, null, 5000), 'first room is open');
    check(await leave(host, guest), 'both walk through a door');
    check(await until(guest, (r) => window.SCNet.stats.room === r, (await stats(host)).room, 5000), 'guest is in the same room');
    for (let i = 0; i < 6 && (await stats(host)).cleared; i++) {
      // A chest or font room: pick, go back out and try on.
      if ((await stats(host)).phase === PICK) await begin(host, guest);
      await leave(host, guest);
    }
    check(await until(guest, () => !window.SCNet.stats.cleared && window.SCNet.stats.foes > 0, null, 10000), 'a fight begins behind it, path ' + walk.path.join(' '));
    await play(host, guest);
    await host.waitForTimeout(4000);
    await guest.screenshot({ path: 'dist-test/dungeon.png' });
    console.log('dungeon frame ms: host', await frames(host, 3000), 'guest', await frames(guest, 3000));
    for (const p of [host, guest]) check((await stats(p)).bad === 0, 'no malformed packets');
    // Single relays and the favicon may fail; only errors of the game itself count.
    for (const p of [host, guest]) {
      const own = p.errors.filter((e) => !/WebSocket|Failed to load resource/.test(e));
      check(own.length === 0, 'no script errors ' + own.slice(0, 3).join(' | '));
    }
  },
  async room() {
    const host = await open(base);
    const link = await host.evaluate(() => window.SCNet.link);
    const guests = await Promise.all([1, 2, 3].map(() => open(link)));
    for (const p of guests) check(await joined(p), 'guest joined');
    const fifth = await open(link);
    check(await until(fifth, () => window.SCNet.stats.status === 'Room is full'), 'fifth player is refused');
    await guests[0].context().browser().close();
    check(await until(fifth, () => window.SCNet.stats.slot >= 0 && window.SCNet.stats.seq > 0), 'waiting player gets the slot of one who left');
  },
  async perf() {
    const host = await open(base + '?test=1');
    console.log('GPU:', await host.evaluate(() => {
      const g = document.createElement('canvas').getContext('webgl2');
      return g.getParameter(g.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL);
    }), '| local load ms', host.loadMs);
    const guest = await open(await host.evaluate(() => window.SCNet.link));
    check(await joined(guest), 'guest joined');
    await guest.keyboard.press('Digit3');
    await host.keyboard.press('KeyM'); // the arena, to stay comparable with older numbers
    check(await until(guest, () => window.SCNet.stats.mode === 0, null, 5000), 'host changes the mode for everybody');
    check(await begin(host, guest), 'fight starts');
    await play(host, guest);
    await host.waitForTimeout(3000);
    await host.screenshot({ path: 'dist-test/host.png' });
    console.log('normal frame ms:', await frames(host));
    await host.keyboard.press('F2');
    await host.waitForTimeout(1500);
    const f = await frames(host);
    console.log('stress frame ms: host', f, 'guest', await frames(guest));
    const s = await stats(host);
    console.log('shots', s.projectiles, 'step ms', s.stepMs.toFixed(2), 'snapshot bytes', s.snapBytes, 'guest ping', (await stats(guest)).rtt);
    check(f.p95 < 16.7, 'host holds 60 fps at the projectile cap');
    await host.screenshot({ path: 'dist-test/stress.png' });
  },
};

const part = process.argv[2];
try {
  if (!parts[part]) throw new Error('usage: webtest.mjs ' + Object.keys(parts).join('|'));
  await parts[part]();
} catch (e) {
  check(false, String(e));
} finally {
  await Promise.all(browsers.map((b) => b.close()));
  server.close();
}
console.log(part, failures.length ? `${failures.length} FAILED` : 'passed');
process.exit(failures.length ? 1 : 0);
