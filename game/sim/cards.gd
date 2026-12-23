extends RefCounted
## Upgrade cards: what may be offered to a build, and what taking one does.

const Data := preload("res://data.gd")

const COUNT := 3


static func empty_slot() -> Dictionary:
	return {"skill": -1, "level": 0, "runes": []}


## Every card that is valid for this build.
static func valid(slots: Array[Dictionary], passives: Dictionary, solo: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var owned := []
	var free := false
	for i in Data.SLOTS:
		var s := slots[i]
		if s.skill < 0:
			free = true
			continue
		owned.append(s.skill)
		if s.level < Data.MAX_LEVEL:
			out.append({"kind": Data.Card.LEVEL, "id": s.skill, "slot": i})
		if s.runes.size() < Data.MAX_RUNES:
			for r in Data.RUNES.size():
				if not s.runes.has(r) and Data.rune_fits(r, Data.SKILLS[s.skill].shape):
					out.append({"kind": Data.Card.RUNE, "id": r, "slot": i})
	if free:
		for k in Data.SKILLS.size():
			if not owned.has(k):
				out.append({"kind": Data.Card.SKILL, "id": k, "slot": -1})
	for p in Data.PASSIVES.size():
		if solo and p == Data.Passive.MEDIC:
			continue
		if passives.get(p, 0) < Data.PASSIVES[p].max:
			out.append({"kind": Data.Card.PASSIVE, "id": p, "slot": -1})
	return out


static func offer(slots: Array[Dictionary], passives: Dictionary, cls: int, first: bool, rng: RandomNumberGenerator, solo: bool = false) -> Array[Dictionary]:
	var pool := valid(slots, passives, solo)
	var owned_els := {}
	for s in slots:
		if s.skill >= 0:
			owned_els[Data.SKILLS[s.skill].el] = true
	var out: Array[Dictionary] = []
	while out.size() < COUNT and not pool.is_empty():
		var skills_only := first and out.size() < 2
		# Kinds are weighted first, so that eighteen skills do not crowd out everything else.
		var totals := [0.0, 0.0, 0.0, 0.0]
		var weights := PackedFloat32Array()
		for c in pool:
			var w := _weight(c, slots, cls, owned_els)
			if skills_only and c.kind != Data.Card.SKILL:
				w = 0.0
			weights.append(w)
			totals[c.kind] += w
		var share := [5.0 if owned_els.size() > 1 else 8.0, 3.0, 3.0, 3.0]
		var sum := 0.0
		for i in pool.size():
			if weights[i] > 0.0:
				weights[i] *= share[pool[i].kind] / totals[pool[i].kind]
			sum += weights[i]
		var roll := rng.randf() * sum
		var pick := -1
		for i in pool.size():
			if weights[i] <= 0.0:
				continue
			pick = i
			roll -= weights[i]
			if roll <= 0.0:
				break
		out.append(pool[pick])
		pool.remove_at(pick)
	# The guaranteed skills should not always sit on the left.
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := out[i]
		out[i] = out[j]
		out[j] = t
	return out


static func _weight(c: Dictionary, slots: Array[Dictionary], cls: int, owned_els: Dictionary) -> float:
	var el := -1
	if c.kind == Data.Card.SKILL:
		el = Data.SKILLS[c.id].el
	elif c.slot >= 0:
		el = Data.SKILLS[slots[c.slot].skill].el
	if el < 0:
		return 1.0
	var w := 2.5 if Data.CLASSES[cls].favours.has(el) else 1.0
	# A new element means new blends.
	if c.kind == Data.Card.SKILL and not owned_els.has(el):
		w *= 1.5
	return w


static func apply(c: Dictionary, slots: Array[Dictionary], passives: Dictionary) -> void:
	match c.kind:
		Data.Card.SKILL:
			for s in slots:
				if s.skill < 0:
					s.skill = c.id
					s.level = 1
					s.runes = []
					return
		Data.Card.LEVEL:
			slots[c.slot].level += 1
		Data.Card.RUNE:
			slots[c.slot].runes.append(c.id)
		Data.Card.PASSIVE:
			passives[c.id] = passives.get(c.id, 0) + 1
