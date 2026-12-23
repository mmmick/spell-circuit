extends RefCounted
## Binary packets. Every decoder checks size, counts, ids and ranges, and returns {} (or an empty
## array) for anything invalid. Numbers are packed as whole numbers, so nothing decodes to NaN.
## The type numbers of INPUT, SNAP, AWAY, EVENTS, BUILDS and MAP are repeated in web/net.js.

const Data := preload("res://data.gd")
const Sim := preload("res://sim.gd")
const Layout := preload("res://sim/layout.gd")

const VERSION := 3
enum { HELLO = 1, WELCOME, REJECT, INPUT, SNAP, PING, PONG, AWAY, EVENTS, BUILDS, COMMAND, MAP }
enum { CMD_CLASS, CMD_READY, CMD_PICK, CMD_REROLL, CMD_MODE }

const SNAP_HEADER := 29
const MAP_HEADER := 11
const MAP_TILES := Layout.W * Layout.H / 4
const ROOM_SIZE := 3
const MAX_ROOMS := 16
const ELITE := 128  # added to the kind of a foe
const PLAYER_SIZE := 21
const FOE_SIZE := 12
const ZONE_SIZE := 11
const BEAM_SIZE := 10
const SHOT_SIZE := 7
const ENEMY_SHOT_SIZE := 6
const EVENT_SIZE := 7
const MAX_EVENTS := 200  # per packet
const MAX_SNAPSHOT := SNAP_HEADER + Sim.MAX_PLAYERS * PLAYER_SIZE + Sim.MAX_FOES * FOE_SIZE + Sim.MAX_ZONES * ZONE_SIZE \
	+ Sim.MAX_BEAMS * BEAM_SIZE + Sim.MAX_PROJECTILES * SHOT_SIZE + Sim.MAX_ENEMY_SHOTS * ENEMY_SHOT_SIZE
const BUILD_SIZE := 1 + Data.SLOTS * 4 + 12 + 5
const CARD_SIZE := 3
const MAX_CARDS := 3
const POS := 100.0
const VEL := 6.0
const ZONE_SHAPES: Array[int] = [Data.Shape.ZONE, Data.Shape.WALL, Data.Shape.PRISM, Data.Shape.METEOR]
const TELL_SCALE := 1000.0  # size takes 14 bits, the shape the 2 above
const MAX_TELL := 13.0
const MARGIN := 1.0  # how far outside the room a position may lie


static func hello(cls: int, token: int) -> PackedByteArray:
	var b := PackedByteArray([HELLO, VERSION, cls, 0, 0, 0, 0])
	b.encode_u32(3, token & 0xffffffff)
	return b


static func welcome(slot: int) -> PackedByteArray:
	return PackedByteArray([WELCOME, VERSION, slot])


static func reject(reason: int) -> PackedByteArray:
	return PackedByteArray([REJECT, reason])


static func ping(type: int, stamp: int) -> PackedByteArray:
	var b := PackedByteArray([type, 0, 0, 0, 0])
	b.encode_u32(1, stamp & 0xffffffff)
	return b


static func input(move: Vector2, aim: Vector2, cursor: Vector2, buttons: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(10)
	b[0] = INPUT
	_put_dir(b, 1, move)
	_put_dir(b, 3, aim)
	_put(b, 5, cursor if cursor.is_finite() else Vector2.ZERO)
	b[9] = buttons & 31
	return b


static func decode_input(b: PackedByteArray) -> Dictionary:
	if b.size() != 10 or b[0] != INPUT or b[9] > 31 or not _in_room(b, 5):
		return {}
	return {"move": _dir(b, 1), "aim": _dir(b, 3), "cursor": _v(b, 5), "buttons": b[9]}


static func command(kind: int, value: int, serial: int = 0) -> PackedByteArray:
	var b := PackedByteArray([COMMAND, kind, clampi(value, 0, 255), 0, 0])
	b.encode_u16(3, serial & 0xffff)
	return b


static func decode_command(b: PackedByteArray) -> Dictionary:
	if b.size() != 5 or b[0] != COMMAND or b[1] > CMD_MODE:
		return {}
	var top: int = [Data.CLASSES.size() - 1, 1, MAX_CARDS - 1, 0, Data.Mode.size() - 1][b[1]]
	if b[2] > top:
		return {}
	return {"kind": b[1], "value": b[2], "serial": b.decode_u16(3)}


# Snapshot: the moving world, sent often. Only the newest one matters. --------------------------

static func snapshot(sim: Sim, seq: int) -> PackedByteArray:
	var zone_count := Sim.MAX_ZONES - sim.zones.count(null)
	var n := sim.pos.size()
	var m := sim.epos.size()
	var b := PackedByteArray()
	b.resize(SNAP_HEADER + sim.players.size() * PLAYER_SIZE + sim.foes.size() * FOE_SIZE + zone_count * ZONE_SIZE
		+ sim.beams.size() * BEAM_SIZE + n * SHOT_SIZE + m * ENEMY_SHOT_SIZE)
	b[0] = SNAP
	b.encode_u32(1, seq)
	b[5] = sim.phase
	b[6] = sim.wave
	b.encode_u32(7, sim.blends)
	b.encode_u32(11, sim.kills)
	b[15] = sim.last_blend
	var boss := sim.boss_hp()
	b[16] = 255 if boss < 0.0 else ceili(boss * 254.0)
	b.encode_u16(17, mini(sim.foes_left(), 65535))
	b[19] = sim.players.size()
	b[20] = sim.foes.size()
	b[21] = zone_count
	b[22] = sim.beams.size()
	b.encode_u16(23, n)
	b[25] = m
	b[26] = sim.room_serial
	b[27] = sim.exit_vote + 1
	b[28] = clampi(ceili(sim.exit_left * 20.0), 0, 255)
	var o := SNAP_HEADER
	for slot: int in sim.players:
		var p: Sim.Player = sim.players[slot]
		b[o] = slot
		b[o + 1] = p.cls
		_put(b, o + 2, p.pos)
		_put_dir(b, o + 6, p.aim)
		b.encode_u16(o + 8, ceili(maxf(p.hp, 0.0) * 10.0))
		b.encode_u16(o + 10, roundi(p.max_hp * 10.0))
		b[o + 12] = int(p.downed) | int(p.ready) << 1
		b[o + 13] = _unit(p.revive)
		b[o + 14] = _unit(p.dash_cd / Sim.DASH_COOLDOWN)
		for i in Data.SLOTS:
			b[o + 15 + i] = _unit(p.cd[i] / p.cd_max[i])
		b.encode_u16(o + 19, roundi(sim.pick_timer(slot) * 10.0))
		o += PLAYER_SIZE
	for f in sim.foes:
		b.encode_u16(o, f.id)
		b[o + 2] = f.kind | (ELITE if f.elite else 0)
		_put(b, o + 3, f.pos)
		b[o + 7] = _angle(f.angle)
		b[o + 8] = _unit(f.hp / f.max_hp)
		b[o + 9] = _unit(1.0 - f.time / f.wind) if f.state == Sim.WINDUP else 0
		b.encode_u16(o + 10, f.tell << 14 | mini(roundi(f.tell_size * TELL_SCALE), 16383) if b[o + 9] > 0 else 0)
		o += FOE_SIZE
	for z in sim.zones:
		if z == null:
			continue
		b.encode_u16(o, z.id)
		b[o + 2] = z.el
		b[o + 3] = z.shape
		_put(b, o + 4, z.pos)
		b[o + 8] = _angle(z.angle)
		b[o + 9] = clampi(roundi(z.radius * 25.0), 1, 255)
		b[o + 10] = _unit(z.life / z.max_life)
		o += ZONE_SIZE
	for a in sim.beams:
		b[o] = a.el
		_put(b, o + 1, a.from)
		_put(b, o + 5, a.to)
		b[o + 9] = _unit(a.life / a.max_life)
		o += BEAM_SIZE
	var pos := sim.pos
	var vel := sim.vel
	var element := sim.element
	var size := sim.size
	for i in n:
		var p := pos[i]
		var v := vel[i]
		b.encode_s16(o, int(p.x * POS))
		b.encode_s16(o + 2, int(p.y * POS))
		b.encode_s8(o + 4, clampi(int(v.x * VEL), -127, 127))
		b.encode_s8(o + 5, clampi(int(v.y * VEL), -127, 127))
		b[o + 6] = element[i] | size[i] << 4
		o += SHOT_SIZE
	for i in m:
		_put(b, o, sim.epos[i])
		b.encode_s8(o + 4, clampi(int(sim.evel[i].x * VEL), -127, 127))
		b.encode_s8(o + 5, clampi(int(sim.evel[i].y * VEL), -127, 127))
		o += ENEMY_SHOT_SIZE
	return b


## my_slot decides whose pick timer becomes "timer".
static func decode_snapshot(b: PackedByteArray, my_slot: int = 0) -> Dictionary:
	if b.size() < SNAP_HEADER or b.size() > MAX_SNAPSHOT or b[0] != SNAP:
		return {}
	var np := b[19]
	var nf := b[20]
	var nz := b[21]
	var nb := b[22]
	var n := b.decode_u16(23)
	var m := b[25]
	if np > Sim.MAX_PLAYERS or nf > Sim.MAX_FOES or nz > Sim.MAX_ZONES or nb > Sim.MAX_BEAMS \
			or n > Sim.MAX_PROJECTILES or m > Sim.MAX_ENEMY_SHOTS:
		return {}
	if b.size() != SNAP_HEADER + np * PLAYER_SIZE + nf * FOE_SIZE + nz * ZONE_SIZE + nb * BEAM_SIZE + n * SHOT_SIZE \
			+ m * ENEMY_SHOT_SIZE:
		return {}
	if b[5] > Data.Phase.LOST or b[6] > Data.LAST_WAVE or (b[15] != 0 and not Data.BLENDS.has(b[15])) or b[27] > 5:
		return {}
	var players := {}
	var timer := 0.0
	var o := SNAP_HEADER
	for i in np:
		var slot := b[o]
		if slot >= Sim.MAX_PLAYERS or players.has(slot) or b[o + 1] >= Data.CLASSES.size() or not _in_room(b, o + 2) \
				or b[o + 12] > 3 or b.decode_u16(o + 10) == 0 or b.decode_u16(o + 8) > b.decode_u16(o + 10) + 1:
			return {}
		var cds: Array[float] = []
		for k in Data.SLOTS:
			cds.append(b[o + 15 + k] / 255.0)
		var max_hp := b.decode_u16(o + 10) / 10.0
		players[slot] = {"cls": b[o + 1], "pos": _v(b, o + 2), "aim": _dir(b, o + 6),
			"hp": minf(b.decode_u16(o + 8) / 10.0, max_hp), "max_hp": max_hp, "downed": b[o + 12] & 1 != 0,
			"ready": b[o + 12] & 2 != 0, "revive": b[o + 13] / 255.0, "dash": b[o + 14] / 255.0, "cds": cds}
		if slot == my_slot:
			timer = b.decode_u16(o + 19) / 10.0
		o += PLAYER_SIZE
	var foes: Array[Dictionary] = []
	for i in nf:
		if b[o + 2] & 127 >= Data.FOES.size() or not _in_room(b, o + 3):
			return {}
		var shape := b.decode_u16(o + 10) >> 14
		var reach := (b.decode_u16(o + 10) & 16383) / TELL_SCALE
		if (shape == Sim.TELL_NONE) != (b[o + 9] == 0) or (shape == Sim.TELL_NONE and reach > 0.0) \
				or reach > (TAU + 0.001 if shape == Sim.TELL_FAN else MAX_TELL):
			return {}
		foes.append({"id": b.decode_u16(o), "kind": b[o + 2] & 127, "elite": b[o + 2] >= ELITE,
			"pos": _v(b, o + 3), "angle": b[o + 7] / 256.0 * TAU,
			"hp": b[o + 8] / 255.0, "windup": b[o + 9] / 255.0,
			"tell": {"shape": shape, "size": reach, "angle": b[o + 7] / 256.0 * TAU}})
		o += FOE_SIZE
	var zones: Array[Dictionary] = []
	for i in nz:
		if b[o + 2] >= Data.COLORS.size() or not b[o + 3] in ZONE_SHAPES or not _in_room(b, o + 4) or b[o + 9] == 0:
			return {}
		zones.append({"id": b.decode_u16(o), "el": b[o + 2], "shape": b[o + 3], "pos": _v(b, o + 4),
			"angle": b[o + 8] / 256.0 * TAU, "radius": b[o + 9] / 25.0, "life": b[o + 10] / 255.0})
		o += ZONE_SIZE
	var beams: Array[Dictionary] = []
	for i in nb:
		if b[o] >= Data.COLORS.size() or not _in_room(b, o + 1) or not _in_room(b, o + 5):
			return {}
		beams.append({"el": b[o], "from": _v(b, o + 1), "to": _v(b, o + 5), "life": b[o + 9] / 255.0})
		o += BEAM_SIZE
	var pos := PackedVector2Array()
	var vel := PackedVector2Array()
	var element := PackedByteArray()
	var size := PackedByteArray()
	pos.resize(n)
	vel.resize(n)
	element.resize(n)
	size.resize(n)
	var edge_x := int((Sim.HALF_X + MARGIN) * POS)
	var edge_z := int((Sim.HALF_Z + MARGIN) * POS)
	for i in n:
		var x := b.decode_s16(o)
		var y := b.decode_s16(o + 2)
		var kind := b[o + 6]
		if kind & 15 > 5 or kind >> 4 > 2 or absi(x) > edge_x or absi(y) > edge_z:
			return {}
		pos[i] = Vector2(x, y) / POS
		vel[i] = Vector2(b.decode_s8(o + 4), b.decode_s8(o + 5)) / VEL
		element[i] = kind & 15
		size[i] = kind >> 4
		o += SHOT_SIZE
	var epos := PackedVector2Array()
	var evel := PackedVector2Array()
	for i in m:
		if not _in_room(b, o):
			return {}
		epos.append(_v(b, o))
		evel.append(Vector2(b.decode_s8(o + 4), b.decode_s8(o + 5)) / VEL)
		o += ENEMY_SHOT_SIZE
	return {"room": b[26], "exit": b[27] - 1, "exit_left": b[28] / 20.0, "seq": b.decode_u32(1), "phase": b[5], "wave": b[6], "timer": timer, "blends": b.decode_u32(7),
		"kills": b.decode_u32(11), "last_blend": b[15], "boss_hp": -1.0 if b[16] == 255 else b[16] / 254.0,
		"foes_left": b.decode_u16(17), "players": players, "foes": foes, "zones": zones, "beams": beams,
		"pos": pos, "vel": vel, "element": element, "size": size, "epos": epos, "evel": evel}


# Events: things that happened once. Never dropped. ---------------------------------------------

## Packs events from index "from" on. Call again for the next part if there are more.
static func events(list: Array[Array], from: int = 0) -> PackedByteArray:
	var n := mini(list.size() - from, MAX_EVENTS)
	var b := PackedByteArray()
	b.resize(2 + n * EVENT_SIZE)
	b[0] = EVENTS
	b[1] = n
	var o := 2
	for i in n:
		var e := list[from + i]
		b[o] = e[0]
		_put(b, o + 1, e[1])
		b[o + 5] = clampi(e[2], 0, 255)
		b[o + 6] = clampi(e[3], 0, 255)
		o += EVENT_SIZE
	return b


static func decode_events(b: PackedByteArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if b.size() < 2 or b[0] != EVENTS or b[1] > MAX_EVENTS or b.size() != 2 + b[1] * EVENT_SIZE:
		return out
	var o := 2
	for i in b[1]:
		if b[o] > Data.Ev.LOST or not _in_room(b, o + 1) or not _event_ids_ok(b[o], b[o + 5], b[o + 6]):
			out.clear()
			return out
		out.append({"type": b[o], "pos": _v(b, o + 1), "a": b[o + 5], "b": b[o + 6]})
		o += EVENT_SIZE
	return out


static func _event_ids_ok(type: int, a: int, b: int) -> bool:
	match type:
		Data.Ev.CAST:
			return a < Sim.MAX_PLAYERS and b < Data.SKILLS.size()
		Data.Ev.BLEND:
			return a < Data.COLORS.size() and Data.BLENDS.has(b)
		Data.Ev.EXPLODE:
			return a <= Data.COLORS.size()  # one past the elements means "by an enemy"
		Data.Ev.FOE_DIE, Data.Ev.BOSS:
			return a < Data.FOES.size()
		Data.Ev.HURT, Data.Ev.DOWN, Data.Ev.REVIVE, Data.Ev.PICKED:
			return a < Sim.MAX_PLAYERS
		Data.Ev.WAVE:
			return a <= Data.LAST_WAVE
	return true


# Builds: skills, passives and offers of everybody. Sent on change; the newest one is complete. ---

static func builds(sim: Sim) -> PackedByteArray:
	var b := PackedByteArray([BUILDS, sim.players.size()])
	for slot: int in sim.players:
		var p: Sim.Player = sim.players[slot]
		b.append(slot)
		for s in p.slots:
			b.append(s.skill + 1)
			b.append(s.level)
			for k in Data.MAX_RUNES:
				b.append(s.runes[k] + 1 if k < s.runes.size() else 0)
		for k in Data.PASSIVES.size():
			b.append(p.stacks(k))
		b.append(mini(p.picks, 255))
		b.append(mini(p.rerolls, 255))
		b.append(p.serial & 255)
		b.append(p.serial >> 8)
		b.append(p.offer.size())
		for c in p.offer:
			b.append(c.kind)
			b.append(c.id)
			b.append(c.slot + 1)
	return b


static func decode_builds(b: PackedByteArray) -> Dictionary:
	if b.size() < 2 or b[0] != BUILDS or b[1] > Sim.MAX_PLAYERS:
		return {}
	var out := {}
	var o := 2
	for i in b[1]:
		if b.size() < o + BUILD_SIZE or b[o] >= Sim.MAX_PLAYERS or out.has(b[o]):
			return {}
		var slot := b[o]
		o += 1
		var slots: Array[Dictionary] = []
		for k in Data.SLOTS:
			var skill := b[o] - 1
			var runes: Array[int] = []
			for r in Data.MAX_RUNES:
				var rune := b[o + 2 + r] - 1
				if rune >= 0:
					if rune >= Data.RUNES.size() or runes.has(rune) or skill < 0:
						return {}
					runes.append(rune)
			if skill >= Data.SKILLS.size() or b[o + 1] > Data.MAX_LEVEL or (skill >= 0) != (b[o + 1] > 0):
				return {}
			slots.append({"skill": skill, "level": b[o + 1], "runes": runes})
			o += 4
		var passives := {}
		for k in Data.PASSIVES.size():
			if b[o + k] > Data.PASSIVES[k].max:
				return {}
			if b[o + k] > 0:
				passives[k] = b[o + k]
		o += Data.PASSIVES.size()
		var picks := b[o]
		var rerolls := b[o + 1]
		var serial := b.decode_u16(o + 2)
		var cards := b[o + 4]
		o += 5
		if cards > MAX_CARDS or b.size() < o + cards * CARD_SIZE:
			return {}
		var offer: Array[Dictionary] = []
		for k in cards:
			var c := {"kind": b[o], "id": b[o + 1], "slot": b[o + 2] - 1}
			if not _card_ok(c, slots):
				return {}
			offer.append(c)
			o += CARD_SIZE
		out[slot] = {"slots": slots, "passives": passives, "offer": offer, "picks": picks, "rerolls": rerolls,
			"serial": serial}
	return out if o == b.size() else {}


static func _card_ok(c: Dictionary, slots: Array[Dictionary]) -> bool:
	match c.kind:
		Data.Card.SKILL:
			return c.id < Data.SKILLS.size() and c.slot == -1
		Data.Card.PASSIVE:
			return c.id < Data.PASSIVES.size() and c.slot == -1
		Data.Card.LEVEL:
			return c.slot >= 0 and c.slot < Data.SLOTS and slots[c.slot].skill == c.id
		Data.Card.RUNE:
			return c.id < Data.RUNES.size() and c.slot >= 0 and c.slot < Data.SLOTS and slots[c.slot].skill >= 0
	return false


# Map: the room everybody is in and what is known of the floor. Sent on change. -------------------

static func map(sim: Sim) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(MAP_HEADER + MAP_TILES)
	b[0] = MAP
	b[1] = sim.mode
	b[2] = maxi(sim.wave - 1, 0) if sim.mode == Data.Mode.DUNGEON else 0
	b[3] = sim.room_serial
	b[4] = 255
	b[6] = int(sim.layout.half.x)
	b[7] = int(sim.layout.half.y)
	b[10] = 1
	for i in sim.layout.tiles.size():
		b[MAP_HEADER + i / 4] |= sim.layout.tiles[i] << (i % 4 * 2)
	if sim.rooms.is_empty():
		return b
	var now := sim.rooms[sim.here]
	b[8] = now.thing
	b[9] = int(now.used)
	b[10] = int(now.cleared)
	for i in sim.rooms.size():
		var r := sim.rooms[i]
		# Rooms next to a visited one are known. Their own doors stay secret.
		var known := r.visited
		for o in sim.rooms:
			for d in 4:
				known = known or (o.visited and o.links & (1 << d) and o.at + Sim.Dungeon.DIRS[d] == r.at)
		if not known:
			continue
		if i == sim.here:
			b[4] = b[5]
		b[5] += 1
		b.append((r.at.x + 8) << 4 | (r.at.y + 8))
		b.append(r.kind)
		b.append((r.links if r.visited else 0) | int(r.visited) << 4 | int(r.visited and r.cleared) << 5)
	return b


static func decode_map(b: PackedByteArray) -> Dictionary:
	if b.size() < MAP_HEADER + MAP_TILES or b[0] != MAP or b[1] >= Data.Mode.size() or b[2] >= Data.FLOORS.size() \
			or b[5] > MAX_ROOMS or b.size() != MAP_HEADER + MAP_TILES + b[5] * ROOM_SIZE or (b[4] >= b[5] and b[4] != 255) \
			or b[6] < 5 or b[6] > Sim.HALF_X or b[7] < 5 or b[7] > Sim.HALF_Z or b[8] >= Data.Thing.size() or b[9] > 1 or b[10] > 1:
		return {}
	var tiles := PackedByteArray()
	tiles.resize(Layout.W * Layout.H)
	for i in tiles.size():
		tiles[i] = b[MAP_HEADER + i / 4] >> (i % 4 * 2) & 3
		if tiles[i] > Layout.PIT:
			return {}
	var rooms: Array[Dictionary] = []
	var o := MAP_HEADER + MAP_TILES
	for i in b[5]:
		if b[o + 1] >= Data.Room.size() or b[o + 2] > 63:
			return {}
		rooms.append({"at": Vector2i((b[o] >> 4) - 8, (b[o] & 15) - 8), "kind": b[o + 1], "links": b[o + 2] & 15,
			"visited": b[o + 2] & 16 != 0, "cleared": b[o + 2] & 32 != 0})
		o += ROOM_SIZE
	return {"mode": b[1], "floor": b[2], "serial": b[3], "here": -1 if b[4] == 255 else b[4],
		"half": Vector2(b[6], b[7]), "thing": b[8], "used": b[9] == 1, "cleared": b[10] == 1, "tiles": tiles, "rooms": rooms}


# Helpers ---------------------------------------------------------------------------------------

static func _put(b: PackedByteArray, o: int, v: Vector2) -> void:
	b.encode_s16(o, clampi(roundi(v.x * POS), -int(Sim.HALF_X * POS), int(Sim.HALF_X * POS)))
	b.encode_s16(o + 2, clampi(roundi(v.y * POS), -int(Sim.HALF_Z * POS), int(Sim.HALF_Z * POS)))


static func _v(b: PackedByteArray, o: int) -> Vector2:
	return Vector2(b.decode_s16(o), b.decode_s16(o + 2)) / POS


static func _in_room(b: PackedByteArray, o: int) -> bool:
	return absi(b.decode_s16(o)) <= (Sim.HALF_X + MARGIN) * POS and absi(b.decode_s16(o + 2)) <= (Sim.HALF_Z + MARGIN) * POS


static func _put_dir(b: PackedByteArray, o: int, v: Vector2) -> void:
	if not v.is_finite():
		v = Vector2.ZERO
	b.encode_s8(o, roundi(clampf(v.x, -1, 1) * 127))
	b.encode_s8(o + 1, roundi(clampf(v.y, -1, 1) * 127))


static func _dir(b: PackedByteArray, o: int) -> Vector2:
	return Vector2(maxi(b.decode_s8(o), -127), maxi(b.decode_s8(o + 1), -127)) / 127.0


static func _unit(v: float) -> int:
	return ceili(clampf(v, 0.0, 1.0) * 255.0)


static func _angle(a: float) -> int:
	return roundi(fposmod(a, TAU) / TAU * 256.0) & 255
