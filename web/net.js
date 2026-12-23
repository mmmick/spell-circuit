// Browser side of the network layer. Godot polls next() each frame and reads ev*.
import { joinRoom } from 'trystero';

// Packet types, as in game/protocol.gd.
const INPUT = 4, SNAP = 5, AWAY = 8, EVENTS = 9, BUILDS = 10, MAP = 12;
const MAX_QUEUE = 512;
const MAX_HIDDEN_EVENTS = 20; // a hidden tab shows nothing, so old effects are worthless
const MAX_PACKET = 4736; // the largest valid snapshot is 4697 bytes
// Storage throws when the browser blocks site data; the game must still start then.
const store = {
  get(area, key) { try { return window[area].getItem(key); } catch { return null; } },
  set(area, key, value) { try { window[area].setItem(key, value); } catch { /* works without */ } },
  drop(area, key) { try { window[area].removeItem(key); } catch { /* works without */ } },
};
const url = new URL(location.href);
const invited = url.searchParams.get('room');
let room = invited && /^[a-z0-9]{6,16}$/.test(invited) ? invited : '';
let fresh = false;
if (!room) {
  const abc = 'abcdefghjkmnpqrstuvwxyz23456789';
  room = [...crypto.getRandomValues(new Uint8Array(10))].map((b) => abc[b % abc.length]).join('');
  url.searchParams.set('room', room);
  history.replaceState(null, '', url);
  store.set('sessionStorage', 'sc-host', room); // survives a reload of the host tab
  store.set('localStorage', 'sc-host', room); // and reopening the room from history or a bookmark
  fresh = true;
}
const invite = new URL(url);
invite.search = '?room=' + room;

const queue = [];
let action = null;

function push(type, peer, data) {
  if (type === 'data') {
    if (data[0] === INPUT && document.hidden) return;
    const same = (e) => e.type === 'data' && e.peer === peer && e.data[0] === data[0];
    // Only the newest snapshot, builds and map matter; a slow or hidden tab must not build a backlog.
    if (data[0] === SNAP || data[0] === BUILDS || data[0] === MAP
        || (data[0] === EVENTS && document.hidden && queue.filter(same).length >= MAX_HIDDEN_EVENTS)) {
      const old = queue.findIndex(same);
      if (old >= 0) queue.splice(old, 1);
    }
    if (queue.length >= MAX_QUEUE) return;
  }
  queue.push({ type, peer, data });
}

const net = {
  room,
  link: invite.href,
  ready: false, // becomes true once isHost is final
  isHost: false,
  token: 0, // lets a guest who reloads get the same character back
  get hidden() { return document.hidden; },
  stress: url.searchParams.get('stress') === '1',
  testing: url.searchParams.get('test') === '1',
  shimmer: url.searchParams.get('shimmer') === '1',
  evType: '', evPeer: '', evData: null,
  stats: null,
  errors: [],

  start() {
    try {
      const r = joinRoom({ appId: 'spell-circuit.proto.v1', maxReceiveBytes: MAX_PACKET }, room);
      action = r.makeAction('p');
      action.onMessage((data, ctx) => {
        if (data instanceof Uint8Array && data.length && data.length <= MAX_PACKET) push('data', ctx.peerId, data);
      });
      r.onError((e) => { net.errors.push(e.code); console.warn('[net]', e.code, e.message); });
      r.onPeerJoin(({ peerId }) => push('join', peerId), { replay: true });
      r.onPeerLeave(({ peerId }) => push('leave', peerId));
    } catch (e) {
      net.errors.push(String(e));
      console.error('[net]', e);
    }
  },

  next() {
    const e = queue.shift();
    if (!e) return false;
    net.evType = e.type;
    net.evPeer = e.peer;
    // Copy: the received view may cover only part of a larger buffer.
    net.evData = e.data ? e.data.slice().buffer : null;
    return true;
  },

  send(peer, base64) {
    const text = atob(base64);
    const bytes = new Uint8Array(text.length);
    for (let i = 0; i < text.length; i++) bytes[i] = text.charCodeAt(i);
    action?.send(bytes, { target: peer }).catch(() => {});
  },

  copyLink() {
    navigator.clipboard?.writeText(net.link).catch(() => prompt('Invite link', net.link));
  },

  newRoom() { location.href = location.pathname; },

  report(json) { net.stats = JSON.parse(json); },
};

// Sent from here because the engine's frame loop stops while the tab is hidden.
document.addEventListener('visibilitychange', () => {
  if (net.isHost) action?.send(new Uint8Array([AWAY, document.hidden ? 1 : 0])).catch(() => {});
});

// Duplicating a tab copies sessionStorage, so a lock decides which tab an identity belongs to.
// The retries give a reloading tab time to release its old lock.
async function claim(name, tries = 5) {
  if (!navigator.locks) return true;
  for (let i = 0; i < tries; i++) {
    const got = await new Promise((done) => {
      navigator.locks.request(name, { ifAvailable: true }, (lock) => {
        done(!!lock);
        return lock ? new Promise(() => {}) : undefined; // held until the tab closes
      }).catch(() => done(false));
    });
    if (got) return true;
    await new Promise((r) => setTimeout(r, 100));
  }
  return false;
}

async function claimHost() {
  if (!fresh && store.get('sessionStorage', 'sc-host') !== room && store.get('localStorage', 'sc-host') !== room) return false;
  if (await claim('sc-host-' + room)) return true;
  store.drop('sessionStorage', 'sc-host');
  return false;
}

async function claimToken() {
  const old = Number(store.get('sessionStorage', 'sc-token'));
  if (Number.isInteger(old) && old > 0 && await claim('sc-token-' + old)) return old;
  const token = 1 + crypto.getRandomValues(new Uint32Array(1))[0] % 0x7ffffffe;
  store.set('sessionStorage', 'sc-token', token);
  claim('sc-token-' + token, 1);
  return token;
}

Promise.all([claimHost(), claimToken()]).then(([host, token]) => {
  net.isHost = host;
  net.token = token;
  net.ready = true;
});

window.SCNet = net;
