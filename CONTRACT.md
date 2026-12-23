# Contract between the parts

Read PLAN.md (goals) and game/data.gd (all ids and numbers) first. GDScript, Godot 4.8 (`godot` on PATH), Compatibility renderer, single-threaded web export. No C#, no `class_name` (use `preload`), typed code, tabs. Comments only where the reason is not obvious.

Fixed user decisions: angled top-down camera; gear is never visible on characters; only skills are animated (everything else procedural); spells blend chaotically across players; roguelike picks of new skills, passives or upgrades; chunky pixel-art 3D look. Red (`Data.DANGER`) belongs to enemies only.

## Ownership (edit nothing outside your part)
| Part | Files |
|---|---|
| SIM | game/sim.gd, protocol.gd, session.gd, tests/, web/net.js, numbers in data.gd |
| VIEW | game/main.gd, main.tscn, game/view/, tools/viewshot* |
| MODELS | tools/models/, game/assets/models/ |
| MEDIA | tools/audio/, tools/icons*, game/assets/audio/, game/assets/icons/ |

Nobody touches PLAN.md, this file, build/export settings, or other folders of the machine. Do not publish anything, use git, install global software or download assets. No bright idea outside the brief. Missing assets must never crash the game.

## Run
LOBBY (choose class, ready up) -> PICK -> FIGHT wave 1 -> PICK -> ... wave 12 -> WON. All players down -> LOST. Host restarts to LOBBY. Bosses on waves 6 and 12.
- PICK: each player gets 2 picks (3 after a boss), one offer of 3 cards at a time, 1 reroll per PICK phase plus `lucky`. 30 second limit per pick; when it runs out the first card is taken. When everybody is done, 3 seconds later the fight starts. Full heal is not given; heal 25% and revive the downed.
- Card kinds: SKILL (only while a slot is free, not owned), LEVEL (+1 to an owned skill, max 5: about +25% damage, and more count or radius), RUNE (new rune on an owned skill, max 2 each), PASSIVE. No duplicate cards in an offer, always 3 valid cards, elements favoured by the class more likely. First pick of a run always offers at least 2 skills.
- 4 skill slots: 0 = LMB, 1 = RMB, 2 = Q, 3 = E. Space = dash (0.18 s, 2.5 s cooldown, invulnerable). Held buttons keep casting.
- Joining mid-run: the player enters with their starter skill and as many picks as others have had, made in the next PICK.
- At 0 health: downed. An ally standing within 1.3 for 2.5 s revives at 40%. Solo: one free self-revive per run after 3 s.
- Enemy count and health scale with player count and wave. Waves last roughly 30 to 50 s; a full solo run about 12 to 15 minutes including picks.

## Dungeon
`Sim.mode` (Data.Mode) is set by the host in LOBBY. ARENA is the run above. DUNGEON: LOBBY -> PICK -> FIGHT for the whole run, interrupted by PICK after fights. In the dungeon `wave` is the floor, from 1.
- Only one room exists at a time, in the same coordinates as the arena, so all caps and packet sizes stay. `sim/dungeon.gd` generates a floor; `sim/layout.gd` holds walls (stop everything) and pits (stop walking, not shots) and is shared by host, guests and prediction.
- Every floor: one START, ELITE, TREASURE, SHRINE and BOSS room, the rest FIGHT. Special rooms are dead ends. Free tiles always form connected areas two units wide, and the middle lines stay free.
- Uncleared rooms lock their doors. Picks: fight 1, champion 2, chest 2, boss 3. After a clear the party heals and the downed stand up. Beating the boss opens the stairs in the middle.
- Leaving: 0.7 s (stairs 2 s) when all standing players are in one exit, else 6 s after the first. Idle players come along. An exit only counts for a player who has been outside all exits since the last picks (`may_leave`).
- Foe strength is `threat`, on the scale of arena waves: floor base + distance from the start + extra players.
- Element pools are ordinary zones without an owner (mask 0).
- MAP packet: tiles of the current room and the known part of the floor. It is sent before the first snapshot of a room. A snapshot whose `room` differs from `map.serial` is ignored.

## Blending
Every pair of different elements reacts, by any owners: projectile+projectile -> BLENDS volley; projectile+zone/wall -> becomes the blended element and forks once; projectile+prism -> splits; beam+projectile/zone/prism -> sets off a blend; zone+zone overlap -> periodic eruption. Generation limit 3 (+1 deep_chaos) and hard caps end every chain. Room is x -12..12, z -8..8, caps: 400 shots, 120 enemy shots, 24 zones, 60 foes, 8 beams, 4 players.

## Session API (VIEW reads only this)
`session.connect_browser()`, `start(cls) -> bool`, `update(delta, input)`, `link()`, `stats()`, `is_host`, `my_slot` (-1 until joined), `status` (text), `js` (null outside a browser), `snap`, `snap_age` seconds, `builds`, `take_events() -> Array`.
`input` = {move: Vector2, aim: Vector2 (direction), cursor: Vector2 (ground point), buttons: int bit 0-3 skill slots, bit 4 dash}.
Commands: `choose_class(cls)` (LOBBY only), `set_mode(mode)` (host, LOBBY), `set_ready(bool)`, `pick(index)`, `reroll()`, `restart()` (host, WON/LOST).

`snap` = {} until the first snapshot, else:
```
seq, phase, wave, timer (seconds left in pick, else 0), blends, kills, last_blend, boss_hp (0..1, -1 none), foes_left
players: slot -> {cls, pos, aim, hp, max_hp, downed: bool, revive 0..1, ready: bool, dash 0..1, cds: [4 floats, 0 ready .. 1 just cast]}
foes: Array of {id (stable per foe), kind, pos, angle, hp 0..1, windup 0..1 (attack about to land)}
zones: Array of {id, el, shape (ZONE, WALL, PRISM, METEOR), pos, angle, radius, life 0..1}   METEOR life 1 -> 0 at impact
beams: Array of {el, from, to, life 0..1}
pos, vel: PackedVector2Array; element, size: PackedByteArray   (player shots; size 0 small, 1 medium, 2 orb)
epos, evel: PackedVector2Array   (enemy shots)
```
`snap` also has room (serial), exit (-1, door 0-3 = N E S W, 4 stairs) and exit_left (seconds); foes also have elite and tell.
`map` = {mode, floor (from 0), serial, here (index in rooms, -1 in the arena), half, tiles, thing, used, cleared, rooms: Array of {at, kind, links (bit per door), visited, cleared}}; `layout`: the walls of that room.
`builds`: slot -> {slots: Array of 4 {skill (-1 empty), level, runes: Array[int]}, passives: Dictionary id -> stacks, offer: Array of cards, picks: int left, rerolls: int}
card = {kind: Card, id: skill id / passive id / rune id, slot: skill slot for LEVEL and RUNE, else -1}
event = {type: Ev, pos: Vector2, a: int, b: int}: CAST a=player slot b=skill; BLEND a=result element b=blend key; EXPLODE a=element (6 = enemy) b=radius*10; FOE_DIE a=kind; FOE_BLOCK; HURT/DOWN/REVIVE/PICKED a=player slot; WAVE a=wave; CLEAR; BOSS a=kind; WON; LOST.
All positions are Vector2(x, z).

## Assets (VIEW loads by path with ResourceLoader.exists)
- `res://assets/models/caster_<class id>.glb`: about 1.7 high, feet at origin, faces +Z, one shared skeleton, clips `cast`, `throw`, `slam`, `channel` (0.35 to 0.6 s, no root motion). Rest pose is a natural upright standing pose.
- `res://assets/models/foe_<foe id>.glb`: one mesh, one material (vertex colours or tiny palette texture), no skeleton, feet at origin, faces +Z, height near 2x radius plus 0.6.
- `res://assets/models/prop_<pillar|brazier|bell|rubble|coffin|banner|prism|chest|fountain|stairs|gate|portcullis|anvil|bookpile>.glb`: same rules as foes.
- `res://assets/icons/<skill_<id>|rune_<id>|passive_<id>|class_<id>|el_<0-5>>.svg`: 64x64.
- `res://assets/audio/<name>.wav` or music `.ogg`: cast_<0-5>, blend_<0-5>, explode, foe_die, foe_block, hurt, down, revive, wave, clear, boss, pick, reroll, hover, dash, won, lost, music_calm, music_fight, music_boss.
