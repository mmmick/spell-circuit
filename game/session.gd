extends RefCounted
## Room logic on top of the browser transport (web/net.js). Without a browser it runs as solo host.
## The host draws from the same decoded packets as its guests. See CONTRACT.md for what may be read.

const Data := preload("res://data.gd")
const Sim := preload("res://sim.gd")
const Protocol := preload("res://protocol.gd")
const Layout := preload("res://sim/layout.gd")

const SNAP_TIME := 0.05
const INPUT_TIME := 1.0 / 30.0
## Builds are also repeated now and then, in case one was sent before the channel was open.
const BUILDS_TIME := 2.0
const MAX_KEPT_EVENTS := 400

var js: Variant  # window.SCNet in a browser, a stand-in in tests, else null
var is_host := true
var sim: Sim
var snap := {}
var snap_age := 0.0
var builds := {}
var map := {}
var layout := Layout.new()  # walls of the room in "map"
var my_slot := 0
var rtt := -1
var status := ""
var host_away := false
var waiting := 0.0  # seconds without any host
var step_ms := 0.0
var snap_bytes := 0
var _events: Array[Dictionary] = []
var _cls := 0
var _token := 0
var _host_peer := ""
var _slots := {}  # peer id -> slot
var _peers := {}  # every connected peer id
var _pressed := 0  # buttons since the last input packet, so a quick tap is not lost
var _acc := 0.0
var _send_acc := 0.0
var _ping_acc := 0.0
var _hello_acc := 0.0
var _builds_acc := 0.0
var _seq := 0
var _bad := 0


func connect_browser() -> void:
	if OS.has_feature("web"):
		js = JavaScriptBridge.get_interface("SCNet")


## Returns false while the browser is still deciding whether this tab is the host.
func start(cls: int) -> bool:
	if js and not js.ready:
		return false
	_cls = clampi(cls, 0, Data.CLASSES.size() - 1)
	if js:
		is_host = js.isHost
		_token = int(js.token) & 0xffffffff
		js.start()
	if is_host:
		sim = Sim.new()
		sim.add_player(0, _cls)
		if js:
			sim.stress = js.stress
		_publish()
	else:
		my_slot = -1
		status = "Looking for host..."
	return true


func link() -> String:
	return str(js.link) if js else ""


## input: move, aim (direction), cursor (ground point), buttons (bit 0-3 skills, bit 4 dash).
func update(delta: float, input: Dictionary) -> void:
	_receive()
	var move: Vector2 = input.get("move", Vector2.ZERO)
	var aim: Vector2 = input.get("aim", Vector2.ZERO)
	var cursor: Vector2 = input.get("cursor", Vector2.ZERO)
	_pressed |= int(input.get("buttons", 0)) & 31
	if is_host:
		if sim == null or (js and js.hidden):
			return  # paused; net.js has told the guests
		snap_age += delta
		sim.set_input(0, move, aim, cursor, _pressed)
		_pressed = 0
		# After a stall, drop time instead of running a burst of catch-up steps.
		_acc = minf(_acc + delta, 0.1)
		while _acc >= Sim.DT:
			_acc -= Sim.DT
			var t := Time.get_ticks_usec()
			sim.step()
			step_ms = lerpf(step_ms, (Time.get_ticks_usec() - t) / 1000.0, 0.05)
		_send_acc += delta
		_builds_acc += delta
		if _send_acc >= SNAP_TIME:
			_send_acc = fmod(_send_acc, SNAP_TIME)
			_publish()
		return
	snap_age += delta
	if _host_peer != "" and my_slot >= 0:
		_send_acc += delta
		if _send_acc >= INPUT_TIME:
			_send_acc = fmod(_send_acc, INPUT_TIME)
			_send(_host_peer, Protocol.input(move, aim, cursor, _pressed))
			_pressed = 0
		_ping_acc += delta
		if _ping_acc >= 1.0:
			_ping_acc = 0.0
			_send(_host_peer, Protocol.ping(Protocol.PING, Time.get_ticks_msec()))
		status = "Host is away" if host_away or snap_age > 2.0 else ""
		if snap_age > 3.0:
			# The host may have dropped us without this side noticing.
			_greet_all(delta)
	else:
		waiting += delta
		# Repeat the greeting, in case it or the answer was lost.
		_greet_all(delta)


func _greet_all(delta: float) -> void:
	_hello_acc += delta
	if _hello_acc >= 1.0:
		_hello_acc = 0.0
		for peer: String in _peers:
			_send(peer, Protocol.hello(_cls, _token))


func take_events() -> Array[Dictionary]:
	var out := _events
	_events = []
	return out


func choose_class(cls: int) -> void:
	_cls = clampi(cls, 0, Data.CLASSES.size() - 1)
	_command(Protocol.CMD_CLASS, _cls)


func set_ready(ready: bool) -> void:
	_command(Protocol.CMD_READY, int(ready))


func set_mode(mode: int) -> void:
	_command(Protocol.CMD_MODE, mode)


func pick(index: int) -> void:
	_command(Protocol.CMD_PICK, index)


func reroll() -> void:
	_command(Protocol.CMD_REROLL, 0)


func restart() -> void:
	if is_host and sim:
		sim.restart()


func stats() -> Dictionary:
	return {"host": is_host, "slot": my_slot, "rtt": rtt, "seq": snap.get("seq", 0), "phase": snap.get("phase", 0),
		"wave": snap.get("wave", 0), "players": snap.get("players", {}).size(), "foes": snap.get("foes", []).size(),
		"projectiles": snap.get("pos", []).size(), "blends": snap.get("blends", 0), "kills": snap.get("kills", 0),
		"mode": map.get("mode", 0), "room": map.get("serial", 0), "stepMs": step_ms, "snapBytes": snap_bytes, "bad": _bad, "status": status}


## Every command goes through the same packet and checks, whoever gives it.
func _command(kind: int, value: int) -> void:
	if my_slot < 0 or value < 0:
		return
	var serial: int = builds[my_slot].serial if builds.has(my_slot) else 0
	var b := Protocol.command(kind, value, serial)
	if is_host:
		_run_command(0, b)
	elif _host_peer != "":
		_send(_host_peer, b)


func _run_command(slot: int, b: PackedByteArray) -> void:
	var c := Protocol.decode_command(b)
	if c.is_empty() or sim == null:
		_bad += 1
		return
	# A refused command is not an error: the click may have crossed a change of phase or offer.
	match c.kind:
		Protocol.CMD_CLASS:
			sim.choose_class(slot, c.value)
		Protocol.CMD_READY:
			sim.set_ready(slot, c.value == 1)
		Protocol.CMD_PICK:
			sim.pick(slot, c.value, c.serial)
		Protocol.CMD_REROLL:
			sim.reroll(slot, c.serial)
		Protocol.CMD_MODE:
			sim.set_mode(slot, c.value)


## Host: sends the state to everybody, including itself.
func _publish() -> void:
	_seq += 1
	if sim.builds_dirty or _builds_acc >= BUILDS_TIME:
		sim.builds_dirty = false
		_builds_acc = 0.0
		_broadcast(Protocol.builds(sim))
		sim.map_dirty = true
	if sim.map_dirty:  # always ahead of the first snapshot from a new room
		sim.map_dirty = false
		_broadcast(Protocol.map(sim))
	var from := 0
	while from < sim.events.size():
		_broadcast(Protocol.events(sim.events, from))
		from += Protocol.MAX_EVENTS
	sim.clear_events()
	var b := Protocol.snapshot(sim, _seq)
	snap_bytes = b.size()
	_broadcast(b)


func _broadcast(b: PackedByteArray) -> void:
	if not _slots.is_empty():
		var text := Marshalls.raw_to_base64(b)
		for peer: String in _slots:
			js.send(peer, text)
	_state_packet(b)


## The part of the stream that host and guests read alike. Returns false for other packet types.
func _state_packet(b: PackedByteArray) -> bool:
	match b[0]:
		Protocol.SNAP:
			var s := Protocol.decode_snapshot(b, my_slot)
			if s.is_empty():
				_bad += 1
			elif s.seq > snap.get("seq", 0) and s.room == map.get("serial", -1):
				snap = s
				snap_age = 0.0
		Protocol.EVENTS:
			var list := Protocol.decode_events(b)
			if list.is_empty():
				_bad += 1
			_events.append_array(list)
			if _events.size() > MAX_KEPT_EVENTS:  # nobody has been looking
				_events = _events.slice(-MAX_KEPT_EVENTS)
		Protocol.BUILDS:
			var d := Protocol.decode_builds(b)
			if d.is_empty():
				_bad += 1
			else:
				builds = d
		Protocol.MAP:
			var m := Protocol.decode_map(b)
			if m.is_empty():
				_bad += 1
			else:
				if m.serial != map.get("serial", -1):
					layout = Layout.new()
					layout.setup(m.half, m.tiles)
				map = m
		_:
			return false
	return true


func _send(peer: String, data: PackedByteArray) -> void:
	js.send(peer, Marshalls.raw_to_base64(data))


func _receive() -> void:
	if not js:
		return
	for i in 128:  # bounded, so a flooding peer cannot stall a frame
		if not js.next():
			return
		var peer := str(js.evPeer)
		match str(js.evType):
			"join":
				_peers[peer] = true
				if not is_host:
					_send(peer, Protocol.hello(_cls, _token))
			"leave":
				_peers.erase(peer)
				_peer_left(peer)
			"data":
				var raw: Variant = js.evData
				_packet(peer, raw if raw is PackedByteArray else JavaScriptBridge.js_buffer_to_packed_byte_array(raw))


func _peer_left(peer: String) -> void:
	if is_host and _slots.has(peer):
		sim.remove_player(_slots[peer])
		_slots.erase(peer)
	elif peer == _host_peer:
		_host_peer = ""
		my_slot = -1
		snap = {}
		builds = {}
		map = {}
		status = "Host left. Waiting for them to come back..."
		# A reloaded host may have connected before the old one was seen leaving.
		for other: String in _peers:
			_send(other, Protocol.hello(_cls, _token))


func _packet(peer: String, b: PackedByteArray) -> void:
	if b.is_empty():
		_bad += 1
	elif is_host:
		_host_packet(peer, b)
	else:
		_client_packet(peer, b)


func _host_packet(peer: String, b: PackedByteArray) -> void:
	if sim == null:
		return
	if b[0] == Protocol.HELLO and b.size() >= 3 and b[1] != Protocol.VERSION:
		_send(peer, Protocol.reject(1))
	elif b[0] == Protocol.HELLO and b.size() == 7:
		_greet(peer, b[2], b.decode_u32(3))
	elif b[0] == Protocol.PING and b.size() == 5 and _slots.has(peer):
		_send(peer, Protocol.ping(Protocol.PONG, b.decode_u32(1)))
	elif b[0] == Protocol.INPUT and _slots.has(peer):
		var i := Protocol.decode_input(b)
		if i.is_empty():
			_bad += 1
		else:
			sim.set_input(_slots[peer], i.move, i.aim, i.cursor, i.buttons)
	elif b[0] == Protocol.COMMAND and _slots.has(peer):
		_run_command(_slots[peer], b)
	else:
		_bad += 1


func _greet(peer: String, cls: int, token: int) -> void:
	if not _slots.has(peer):
		# A reloaded guest often returns before the old connection is seen leaving.
		for old: String in _slots.keys():
			if token != 0 and sim.players[_slots[old]].token == token:
				_peer_left(old)
		var slot := 0
		while sim.players.has(slot):
			slot += 1
		if slot >= Sim.MAX_PLAYERS:
			_send(peer, Protocol.reject(2))
			return
		_slots[peer] = slot
		sim.add_player(slot, clampi(cls, 0, Data.CLASSES.size() - 1), token)
	_send(peer, Protocol.welcome(_slots[peer]))
	_send(peer, Protocol.builds(sim))
	_send(peer, Protocol.map(sim))


func _client_packet(peer: String, b: PackedByteArray) -> void:
	if b[0] == Protocol.WELCOME and b.size() == 3 and (_host_peer == "" or (peer != _host_peer and snap_age > 3.0)):
		if b[1] != Protocol.VERSION or b[2] >= Sim.MAX_PLAYERS:
			status = "Version mismatch: reload the page"
			return
		_host_peer = peer
		my_slot = b[2]
		snap = {}
		builds = {}
		map = {}
		snap_age = 0.0
		host_away = false
		waiting = 0.0
		status = ""
	elif b[0] == Protocol.REJECT and b.size() == 2 and _host_peer == "":
		status = "Room is full" if b[1] == 2 else "Version mismatch: reload the page"
	elif peer != _host_peer:
		return  # other guests, or a new host while the old one still counts as connected
	elif b[0] == Protocol.WELCOME and b.size() == 3 and b[2] < Sim.MAX_PLAYERS:
		my_slot = b[2]
	elif b[0] == Protocol.PONG and b.size() == 5:
		rtt = maxi(0, (Time.get_ticks_msec() & 0xffffffff) - b.decode_u32(1))
	elif b[0] == Protocol.AWAY and b.size() == 2:
		host_away = b[1] == 1
	elif b[0] == Protocol.SNAP:
		snap_bytes = b.size()
		_state_packet(b)
	elif not _state_packet(b):
		_bad += 1
