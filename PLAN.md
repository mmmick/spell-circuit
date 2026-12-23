# Spell Circuit: prototype plan

Working title. Co-op ARPG for 1-4 players in a dark gothic dungeon. Loot is skill runes, and players' skills react to each other. Everything, including assets, is made with AI. The user judges feel and look.

Status: complete first version (2026-12-23): 12 waves, 6 classes, roguelike picks, co-op. README.md says how to build and play. CONTRACT.md describes the parts in detail and wins where the two differ. The user has not yet judged feel, readability and sound.

Dungeon mode added 2026-12-23. User decisions: connected rooms, the arena stays as a second mode, 3 floors, nothing carries over between runs. The original target was 25-30 minutes a run.

## Decisions

| Topic | Choice | Reason |
|---|---|---|
| Engine | Godot 4.8 standard build, GDScript | The standard build is the web target; the mono build is not needed |
| Platform | Browser first, GitHub Pages | Friends join by link, no install |
| Renderer | Compatibility (WebGL 2) | The only renderer Godot supports on web |
| Export | Single-threaded | Needs no COOP/COEP headers, which Pages does not let us set |
| Network | Peer to peer, host-authoritative, no rollback | PvE does not need rollback |
| Assets | Generated from scripts, baked to files at build time | Small, repeatable, cheap at runtime |
| Gear | Icons and stats only, not shown on the body | User decision |
| Animation | Skills only; everything else is procedural | User decision |

## Assets

"Math" is the source format. Ship baked results where evaluating the math every frame would cost performance.

| Asset | Made with | Shipped as |
|---|---|---|
| Characters, monsters, props | Sculta scripts; Blender for rigs and skill clips | Low-poly GLB |
| Textures | One shared palette plus small nearest-filtered textures; Krita for touch-up | Small PNG |
| Spell effects | Shaders and simple meshes | Shader code |
| Rune icons, UI | SVG | Rasterised by Godot on import |
| Sound effects | Synthesised by script offline | Short audio files |
| Music | Late; ACE-Step is available locally, check its licence first | OGG |

Rejected:
- SVG for characters or the world: wrong tool for lit 3D.
- Full-screen raymarched SDF scenes: tiny files, but heavy per-pixel cost on weak GPUs.
- Runtime audio synthesis: Godot's default web sample playback does not support procedural audio or audio effects. Bake reverb into the files.

The engine's WebAssembly file will probably dominate the download, so shrinking already-small assets has limited value. Measure it in step 0.

### Look
- Angled top-down camera: orthographic, fixed direction, tilted down at the room (user decision). Low-resolution viewport upscaled with nearest filtering.
- Camera snapped to the pixel grid to prevent shimmer.
- Dark rooms, few real lights. Spells supply most of the colour.
- Enemy danger always uses one reserved colour. Allied effects are dimmed.

### Animation
- Procedural idle, run, hit and death: bob, lean, squash, topple.
- One shared humanoid rig. Prototype clips: cast, slam, channel, throw.
- Settle skill timing and hit areas in grey-box before making any clip.
- Show several still concepts and let the user pick before animating.

## Core mechanic

**Chaotic skill blending is the basis of the game** (user decision). When two different spells touch, they turn into something new, whoever cast them. Every class is a projectile or magic class, so every class feeds the chaos.

### Classes

| Class | Elements | Feel | When |
|---|---|---|---|
| Sorceress | Frost, arcane | Fans, rings, prisms | Prototype |
| Warlock | Fire, shadow | Slow heavy shots, curses, walls | Prototype |
| Druid | Nature, lightning | Spores, storms, roots | Prototype |
| Arcane Archer | Any, taken from zones it shoots through | Fast precise shots | Later |
| Alchemist | Wet, poison | Lobbed flasks, puddles | Later |
| Chronomancer | Time | Slows, rewinds and repeats other spells | Later |

Grey-box: 3 skills per class (projectile, zone or object, big blend trigger), with 2 rune sockets each.
Runes: Split, Bounce, Chain, Explode, Linger, Soak.

### Blending rules
- Skills carry tags: a shape (`projectile`, `beam`, `zone`, `object`) and an element. Reactions read tags, never named skill pairs, so a new class works with all old ones.
- Every pair of different elements has a result. No pair does nothing.
- Results can blend again. A generation counter (maximum 3) and a host-side projectile cap end the chain, so chaos cannot become an infinite loop.
- Allied spells never damage players.
- Your own skills blend with each other, so solo is playable.
- Chaos must stay readable: enemy danger keeps its reserved colour and draws on top.

Prototype content: 1 dark room, 3 enemies (rusher, ranged, shielded), 3 classes, 6 runes. No town, story or procedural dungeon.

## Networking

- `slice em up` already uses Trystero with Nostr signalling, so no server of our own is needed. Reuse that approach.
- Trystero is JavaScript. Bundle it into the web export and pass byte arrays through Godot's `JavaScriptBridge`.
- Game code talks to one `Transport` interface: Trystero for web, ENet for local native tests.
- Clients send input and cast requests. The host validates cooldown, range, sockets and ownership.
- The host sends snapshots and reliable events for casts, reactions, deaths and loot. Clients predict only their own movement.
- Protocol version is checked on join. All packets are size-checked and validated.

Known limits:
- Some networks block direct connections. Fixing that needs a TURN relay, which Pages cannot host.
- Browsers throttle hidden tabs, so the game may stall when the host switches tab. Prototype: pause and show "host is away". Host migration is out of scope.
- If the host leaves, the run ends.
- Anyone with the invite link could pretend to be the host. Accepted for friends-only co-op.
- Blend flashes travel inside snapshots and can be skipped if one is dropped. Reliable events come in step 2.
- A browser host can cheat. Acceptable for friends-only co-op; no public economy.

## Build order

0. **Risk test.** Godot 4.8 web export on Pages, two browsers in one room exchanging bytes, one low-res scene with a moving camera, and a stand-in for spell blending at the projectile cap.
   Pass: joins by link, two-way messages, no visible shimmer, download size and frame time recorded.
   Result (local, Chrome, RTX 4070 Ti, 1280x720): 4 players, 400 shots and constant blending hold 60 fps with a wide margin; simulation about 0.7 ms per step; snapshots about 3 KB at 20 per second. Camera check: 1 of 214,656 pixels changed. Download 32.5 MB, 9.8 MB gzipped, almost all of it the engine. First visit takes about 7 s to start even locally, later visits under 1 s; cause not yet known. Weak GPUs, phones and real tab throttling are untested.
   Commands: `npm test`, `npm run build`, `npm run webtest`, `npm run serve`.
1. **Solo grey-box.** Movement, 3 classes, 6 runes, blending, 3 enemies made of boxes.
   Pass: the user finds combinations fun without art.
2. **Co-op.** Host authority, snapshots, join/leave, downed and revive.
   Pass: 2 players for 15 minutes without desync; then a 4-player load test at the projectile cap.
3. **Concepts.** Several stills for hero, enemies, room and spell effects. User picks.
4. **Art and sound.** Asset scripts, skill clips, shaders, icons, sound.
   Pass: 60 fps target on the user's machine in the browser, and effects stay readable with 4 players.
5. **Decision.** Continue, change or kill. Only now consider loot depth, procgen, bosses.

If step 0 networking fails, keep Godot and test a native build with a different transport. If web performance fails, go native before cutting the core mechanic.

## Tools

- Godot 4.8 standard: `C:\Program Files\Godot\Godot.exe`, on PATH as `godot`.
- Sculta: npm package `sculta-3d`. GPL-3.0-or-later, so use it as a build tool and do not bundle it into the game. Its MCP server is optional; the CLI is enough.
- Blender 4.2.23, run in the background by scripts.
- Krita: installed, optional touch-up.

## Open

- Dungeon length and difficulty rest on bots only.
- Never listened to: mix balance, repeated cast sounds, synthetic choir.
- Balance rests on bots only: solo bots win about 1 run in 9; Warlock looks weakest.
- Untested: weak GPUs, phones, real tab throttling, connections between different home networks.
- Ideas kept for later: more classes and bosses, unlocks between runs, more room types, reliable host migration.
