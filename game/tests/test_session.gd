extends "res://tests/check.gd"
## Host and guests talking through a stand-in for web/net.js.

const Session := preload("res://session.gd")


class Net:
	static var all := {}
	var id := ""
	var ready := true
	var isHost := false
	var token := 0
	var hidden := false
	var stress := false
	var link := "test"
	var evType := ""
	var evPeer := ""
	var evData: Variant = null
	var drop_snaps := false
	var queue: Array[Array] = []

	func start() -> void:
		for other: String in all:
			all[other].queue.append(["join", id, null])
			queue.append(["join", other, null])
		all[id] = self

	func next() -> bool:
		if queue.is_empty():
			return false
		var e: Array = queue.pop_front()
		evType = e[0]
		evPeer = e[1]
		evData = e[2]
		return true

	func send(peer: String, text: String) -> void:
		var b := Marshalls.base64_to_raw(text)
		if all.has(peer) and not (all[peer].drop_snaps and b[0] == Protocol.SNAP):
			all[peer].queue.append(["data", id, b])

	func leave() -> void:
		all.erase(id)
		for other: String in all:
			all[other].queue.append(["leave", id, null])


const IDLE := {"move": Vector2.ZERO, "aim": Vector2.DOWN, "cursor": Vector2.ZERO, "buttons": 0}


func _make(id: String, host: bool, token: int, cls: int) -> Session:
	var s := Session.new()
	s.js = Net.new()
	s.js.id = id
	s.js.isHost = host
	s.js.token = token
	check(s.start(cls), "session starts")
	return s


func _run(list: Array, frames: int, input: Dictionary = IDLE) -> void:
	for i in frames:
		for s: Session in list:
			s.update(1.0 / 60.0, input)


func run() -> void:
	var solo := Session.new()
	check(solo.start(1) and solo.is_host and solo.my_slot == 0 and not solo.snap.is_empty() and solo.builds.has(0), "solo without a browser")
	solo.set_ready(true)
	check(solo.sim.phase == Data.Phase.PICK, "solo ready starts the run")
	_run([solo], 4)
	solo.pick(1)
	solo.pick(1)
	check(solo.sim.players[0].picks == 1, "double click takes one card")

	var host := _make("h", true, 1, 0)
	var a := _make("a", false, 11, 1)
	var b := _make("b", false, 12, 2)
	_run([host, a, b], 20)
	check(a.my_slot == 1 and b.my_slot == 2 and a.snap.players.size() == 3 and a.builds.size() == 3 and a.status == "", "guests join")
	a.choose_class(4)
	_run([host, a, b], 10)
	check(host.snap.players[1].cls == 4 and b.builds[1].slots[0].skill == Data.Skill.EMBER_FLASK, "class change reaches everybody")
	for s: Session in [host, a, b]:
		s.set_ready(true)
	_run([host, a, b], 10)
	check(b.snap.phase == Data.Phase.PICK and b.builds[2].offer.size() == 3 and b.snap.timer > 25.0, "guest sees an offer")
	a.pick(0)
	a.pick(0)
	_run([host, a, b], 10)
	check(host.sim.players[1].picks == 1 and host.sim.players[2].picks == 2, "guest picks once, for itself")
	a.reroll()
	_run([host, a, b], 10)
	check(a.builds[1].rerolls == 0, "guest rerolls")
	# A tap between two input packets still counts.
	var tap := IDLE.duplicate()
	tap.buttons = 16
	a.update(0.001, tap)
	_run([host, a, b], 6)
	check(host.sim.players[1].dash_cd > 0.0, "tap reaches the host")

	# Snapshots get lost, events and builds do not.
	a.take_events()
	b.take_events()
	a.js.drop_snaps = true
	var seq: int = a.snap.seq
	host.pick(0)
	host.pick(0)
	b.pick(0)
	_run([host, a, b], 10)
	host.pick(0)
	b.pick(0)
	_run([host, a, b], 30)
	check(a.snap.seq == seq and a.builds[0].picks == 0 and a.take_events().size() == b.take_events().size(), "lost snapshots lose no events or builds")
	a.js.drop_snaps = false
	_run([host, a, b], 10)
	check(a.snap.seq > seq, "snapshots continue")

	# Garbage and acting for others.
	var before: int = host._bad
	for raw: Array in [[4, 1], [11, 9, 9, 9, 9], [99], [1, 2], [5, 0, 0]]:
		a._send("h", PackedByteArray(raw))
	a.pick(0)
	_run([host, a, b], 200)
	check(host._bad == before + 5, "garbage is counted and ignored")
	check(host.sim.phase == Data.Phase.FIGHT and host.snap.wave == 1, "fight starts")

	# Hidden host pauses.
	host.js.hidden = true
	var tick: int = host.sim.tick
	_run([host, a, b], 130)
	check(host.sim.tick == tick and a.status == "Host is away", "hidden host pauses")
	host.js.hidden = false
	_run([host, a, b], 10)
	check(a.status == "" and host.sim.tick - tick < 12, "goes on without a jump")

	# A guest reloads before the host sees the old tab leave: same character, no second slot.
	var slots: Array = host.builds[1].slots.duplicate(true)
	var a2 := _make("a2", false, 11, 0)
	_run([host, a2, b], 20)
	check(a2.my_slot == 1 and host.sim.players.size() == 3 and a2.builds[1].slots == slots and a2.snap.players[1].cls == 4, "reloaded guest gets its character back")
	a.js.leave()
	_run([host, a2, b], 10)
	check(host.sim.players.size() == 3, "late farewell of the old tab changes nothing")
	# A connection that drops and comes back.
	a2.js.leave()
	a2.js.queue.append(["leave", "h", null])
	_run([host, a2, b], 5)
	check(host.sim.players.size() == 2 and a2.my_slot == -1 and a2.snap.is_empty(), "lost connection is noticed on both sides")
	a2.js.start()
	_run([host, a2, b], 20)
	check(a2.my_slot == 1 and a2.builds[1].slots == slots, "reconnected guest plays on")

	var c := _make("c", false, 13, 3)
	var full := _make("d", false, 14, 3)
	_run([host, a2, b, c, full], 80)
	check(c.my_slot == 3 and host.sim.players[3].picks == 2, "joins mid-run with pending picks")
	check(full.my_slot == -1 and full.status == "Room is full", "fifth player is refused")
	c._send("h", PackedByteArray([Protocol.HELLO, 1, 0]))
	_run([host, c], 3)
	check(host.sim.players.size() == 4, "old version cannot take a slot")

	# Host reloads: the new host appears under a new id.
	full.js.leave()
	host.js.leave()
	var host2 := _make("h2", true, 1, 0)
	_run([host2, a2, b, c], 90)
	check(host2.sim.players.size() == 4, "guests find the new host")
	check(a2.my_slot > 0 and a2.snap.phase == Data.Phase.LOBBY and a2.status == "", "guest plays on in the new run")
	host2.sim.phase = Data.Phase.LOST
	host2.restart()
	_run([host2, a2, b, c], 10)
	check(a2.snap.phase == Data.Phase.LOBBY, "host restarts")
	for s: Session in [host2, a2, b]:
		check(s._bad == 0, "no malformed packets")
	var s := a2.stats()
	for key: String in ["host", "slot", "rtt", "seq", "players", "projectiles", "blends", "kills", "stepMs", "snapBytes", "bad", "status"]:
		check(s.has(key), "stats has " + key)
	Net.all.clear()
