extends CompGame
## The quick stat contests. Everyone rolls a die; score = stat × 2 + stars +
## roll. Then the spirits perform and drop out one by one, weakest first, until
## one is left standing:
##   spd / hp_stat → a RACE ahead of the purple mist; it swallows the slowest
##   atk           → COFFIN LIFT: hold it up, rep after rep
##   def           → a STARE-DOWN with a ghost that grows and grows
##   beauty        → a PAGEANT: three judges (each loves one stat) vote, then
##                   the spirits leave the stage from the bottom up
## `stat` / `label` are set before setup().

const ROLL_TIME := 10.0           # then your die is rolled for you
const SHOW_TIME := 13.0           # how long the winner's performance takes
const PAGEANT_WALK := 0.6         # pageant: to the spotlight…
const PAGEANT_VOTE := 0.5         # …each judge's card…
const PAGEANT_HOLD := 0.6         # …then a beat before the next spirit
const CUT_GAP := 1.1              # between two spirits leaving the stage
# Pageant judges (portraits are placeholder trainer art; names are ours).
const JUDGES := [
	{"name": "Count Cobweb", "art": ["karen", "acetrainer"]},
	{"name": "Madame Murk", "art": ["sabrina", "acetrainer-gen1"]},
	{"name": "Old Hollow", "art": ["blaine", "acetrainer"]},
]
const JUDGE_STATS := {"atk": "ATK", "def": "DEF", "spd": "SPD", "hp_stat": "HP"}

var stat := "spd"
var label := "Speed"
var _phase := "roll"              # roll / perform / cut
var _phase_t := 0.0
var _count := 0.0                 # the performance's running score
var _best := 1.0
var _judges: Array = []           # pageant: {name, tex, likes}
var _cuts := 0

func _init_game() -> void:
	use_countdown = false
	action_name = "ROLL!"
	how_to = "Roll your die:  %s × 2 + stars + roll.\nThe weakest drop out until one is left!" % label
	if stat == "beauty":
		var likes: Array = JUDGE_STATS.keys()
		likes.shuffle()
		for k in JUDGES.size():
			_judges.append({"name": JUDGES[k]["name"], "tex": GameData.trainer_texture(JUDGES[k]["art"]), "likes": likes[k]})
		how_to = "Three judges love  %s.\nTheir votes + stars + your roll — the lowest leave first!" % ", ".join(_judges.map(func(j): return JUDGE_STATS[j["likes"]]))
	# a tiny hidden edge, so two spirits never tie
	var edge := range(lanes.size())
	edge.shuffle()
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		var s: Dictionary = lane["spirit"]
		var votes: Array = _judges.map(func(j): return int(s.get(j["likes"], 0)))
		var base := int(s.get(stat, 0)) * 2 + int(s.get("stars", 0))
		if stat == "beauty":
			base = votes.reduce(func(a, v): return a + v, 0) + int(s.get("stars", 0))
		lane.merge({"base": base, "votes": votes, "roll": 0, "rolled": false, "rolling": false,
			"edge": edge[i] * 0.1, "show": 0.0, "cpu_wait": randf_range(0.4, 1.4)})
		lane["hearts"] = 1

func score(lane: Dictionary) -> float:
	return float(lane["base"]) + float(lane["roll"]) + float(lane["edge"])

func status(lane: Dictionary) -> String:
	if _phase == "roll":
		return "%d + 🎲" % lane["base"] if not lane["rolled"] else "%d + %d" % [lane["base"], lane["roll"]]
	return str(int(lane["show"]))

func _on_action(lane: Dictionary, _action: String) -> void:
	if _phase == "roll":
		_roll(lane)

func _roll(lane: Dictionary) -> void:
	if lane["rolled"] or lane["rolling"]:
		return
	lane["rolling"] = true
	lane["roll"] = randi_range(1, 6)
	await lane["die"].roll(lane["roll"], 0.9)
	lane["rolling"] = false
	lane["rolled"] = true

func _tick(delta: float) -> void:
	_phase_t += delta
	match _phase:
		"roll":
			for lane in lanes:
				lane["cpu_wait"] -= delta
				if (not lane["human"] and lane["cpu_wait"] <= 0.0) or _phase_t > ROLL_TIME:
					_roll(lane)
			if lanes.all(func(l): return l["rolled"]):
				_best = lanes.map(score).max()
				_phase = "perform"
				_phase_t = -0.4
				for lane in lanes:
					lane["die"].visible = false
				Sfx.play("go")
		"perform":
			if stat == "beauty":
				_tick_pageant()
				return
			# starts at a jog, then slows down towards the finale
			var k := clampf(_phase_t / SHOW_TIME, 0.0, 1.0)
			var was := int(_count)
			_count = _best * 1.05 * (1.0 - pow(1.0 - k, 1.5))
			if int(_count) != was:
				Sfx.play("tick", 0.8 + k, -10.0)
			for lane in survivors():
				lane["show"] = minf(_count, score(lane))
				if _count > score(lane):
					knock_out(lane)
		"cut":
			if _phase_t >= CUT_GAP * (_cuts + 1):
				_cuts += 1
				var worst: Dictionary = {}
				for lane in survivors():
					if worst.is_empty() or score(lane) < score(worst):
						worst = lane
				knock_out(worst)

# Pageant: whose turn it is (-1 = all done) and how many votes are shown.
func _pageant_at() -> Vector2i:
	if _phase != "perform" or _phase_t < 0.0:
		return Vector2i(-1, 0)
	var per := PAGEANT_WALK + JUDGES.size() * PAGEANT_VOTE + PAGEANT_HOLD
	var who := int(_phase_t / per)
	if who >= lanes.size():
		return Vector2i(-1, 0)
	var into := _phase_t - who * per - PAGEANT_WALK
	return Vector2i(who, clampi(int(into / PAGEANT_VOTE) + 1, 0, JUDGES.size()) if into > 0.0 else 0)

func _tick_pageant() -> void:
	var at := _pageant_at()
	if at.x >= 0:
		var lane: Dictionary = lanes[at.x]
		var sum: float = lane["votes"].slice(0, at.y).reduce(func(a, v): return a + v, 0)
		if sum != lane["show"]:
			lane["show"] = sum
			Sfx.play("points", 0.9 + 0.1 * at.y)
		return
	if _phase_t > 1.0:
		for lane in lanes:      # the die and the stars join the total
			lane["show"] = floorf(score(lane))
		_phase = "cut"
		_phase_t = -0.6

# ── 3D ────────────────────────────────────────────────────────────────────────
const RUN_X := -13.0
const RUN := 29.0
var _ghost: Node3D
var _mist: Node3D
var _spot: MeshInstance3D
var _votes_seen := Vector2i(-1, 0)
var _band := 4.0

func _build_3d(s) -> void:
	var n := lanes.size()
	var race := stat in ["spd", "hp_stat"]
	var gap := minf(38.0 / n, 9.0)
	s.ground(place, {"spd": 0.0, "hp_stat": 0.75, "atk": 0.3, "def": 0.8, "beauty": 0.6}[stat])
	if not race:
		s.aim(s.LOW_FROM, s.LOW_AT)
	match stat:
		"spd", "hp_stat": _build_race(s)
		"atk":
			s.patch(Vector2(n * gap + 1, 12), Color("3b3350"), Vector3(0, 0, 2))
			s.frame(Vector2(n * gap + 1, 12), Color.WHITE, Vector3(0, 0, 2))
		"def":
			s.glow(16.0, Color("6a3fb0"), Vector3(0, 0.1, -4))
			_ghost = s.spirit("Haunty", Color("f3e6ff"), Vector3(0, 0, -5), 2.2)
		"beauty": _build_pageant(s)
	for i in n:
		var lane: Dictionary = lanes[i]
		var x: float = s.lane_x(i, n, gap)
		var at := Vector3(x, 0, 5.0)
		var size := clampf(gap / 9.0, 0.6, 1.0) * 0.8
		if race:
			at = Vector3(RUN_X, 0, s.lane_x(i, n, _band) + 1.6 + _band * 0.2)
			size = clampf(_band / 7.0, 0.42, 0.7)
		lane["home3"] = at
		lane["area"] = Rect2(x - gap * 0.5, -16, gap, 30) if not race else Rect2(-24, at.z - _band * 0.7, 48, _band)
		add_spirit(s, lane, at, size, race, {"spd": 4.5, "hp_stat": 4.5, "atk": 9.5}.get(stat, 5.4) * size)
		if not race:
			s.glow(3.0, Color(lane["color"]).darkened(0.35), at + Vector3(0, 0.08, 0))
		if stat == "atk":
			lane["cof3"] = _coffin(s, size / 0.8)
		var die := DiceView.new(60)
		lane["die"] = die
		add_child(die)

func _build_race(s) -> void:
	var n := lanes.size()
	_band = minf(19.0 / n, 5.0)
	for i in n:
		var z: float = s.lane_x(i, n, _band) + 1.6
		s.patch(Vector2(40, _band - 0.2), Color("a8604a") if i % 2 else Color("b56a52"), Vector3(0, 0, z))
		s.patch(Vector2(40, 0.14), Color.WHITE, Vector3(0, 0, z - _band * 0.5), 2)
		s.patch(Vector2(1.6, _band - 0.2), Color(lanes[i]["color"], 0.8), Vector3(-19.0, 0, z), 2)
	s.patch(Vector2(40, 0.14), Color.WHITE, Vector3(0, 0, 1.6 + n * _band * 0.5), 2)
	for k in int(n * _band):       # chequered finish
		for c in 2:
			s.patch(Vector2(0.8, 0.8), Color.WHITE if (k + c) % 2 else INK, Vector3(RUN_X + RUN + 1.6 + c * 0.8, 0, 1.6 - n * _band * 0.5 + 0.5 + k), 3)
	_mist = Node3D.new()
	s.world.add_child(_mist)
	for k in 110:     # behind its front it fills the whole track
		var puff: MeshInstance3D = s.ball(randf_range(1.2, 2.4), Color("7a4fc4").lerp(Color("a67df0"), randf()), Vector3(-6.0 - randf() * 34.0, 0.9, 1.6 + randf_range(-0.5, 0.5) * n * _band), true, _mist)
		puff.scale.y = 0.5
	for k in 34:
		var b: MeshInstance3D = s.ball(randf_range(1.3, 2.2), Color("7a4fc4") if k % 2 else Color("9a6be0"), Vector3(-randf() * 7.0, randf_range(0.3, 1.0), 1.6 + randf_range(-0.55, 0.55) * n * _band), true, _mist)
		b.scale.y = 0.7
	s.box(Vector3(40, 0.6, n * _band + 3.0), Color("7a4fc4"), Vector3(-22.5, 0.5, 1.6), true, _mist)

func _coffin(s, size: float) -> Node3D:
	var n := Node3D.new()
	n.scale = Vector3.ONE * size
	s.world.add_child(n)
	s.box(Vector3(4.6, 0.9, 1.7), Color("6b4226"), Vector3.ZERO, false, n)
	s.box(Vector3(4.9, 0.25, 1.95), Color("8a5a36"), Vector3(0, 0.5, 0), true, n)
	s.box(Vector3(0.3, 0.12, 1.3), Color("ffd24d"), Vector3(-0.8, 0.68, 0), true, n)
	s.box(Vector3(1.2, 0.12, 0.3), Color("ffd24d"), Vector3(-0.9, 0.68, 0), true, n)
	return n

func _build_pageant(s) -> void:
	s.patch(Vector2(38, 9.5), Color("6a2748"), Vector3(0, 0, 3.6))
	s.frame(Vector2(38, 9.5), Color("ffd24d"), Vector3(0, 0, 3.6))
	s.patch(Vector2(5, 14), Color("c0283c"), Vector3(0, 0, 1.4), 1)       # red carpet
	s.box(Vector3(17, 1.9, 1.4), Color("5a2d1a"), Vector3(0, 0.95, -5.2))
	s.box(Vector3(17.6, 0.25, 1.8), Color("c9893a"), Vector3(0, 1.95, -5.2), true)
	for k in _judges.size():
		var j: Dictionary = _judges[k]
		var x := (k - 1) * 5.8
		var n: Node3D = s.figure(j["tex"], "judge %s" % j["name"], Color("ffe9a8"), Vector3(x, 0.9, -6.3), 0.5)
		n.get_node("Shadow").visible = false
		s.tag(Vector3(x, 0, -4.2), "♥ %s" % JUDGE_STATS[j["likes"]], Color("ffb0c8"), 0.0, 17)
	_spot = s.glow(4.5, Color("ffe6a0"), Vector3(0, 0.15, 1.5))
	_spot.visible = false

func _process(delta: float) -> void:
	super._process(delta)
	for lane in lanes:      # each die lies in front of its spirit
		lane["die"].position = stage.screen(lane["home3"] + Vector3(0, 0, 3.0)) - Vector2(30, 30) \
			if stat not in ["spd", "hp_stat"] else stage.screen(lane["home3"] + Vector3(5.5, 0, -1.0)) - Vector2(30, 30)

func _update_3d(s, delta: float) -> void:
	var on := _phase == "perform" and _phase_t > 0.0 and not ended
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		var n: Node3D = lane["n3"]
		var ok := alive(lane)
		match stat:
			"spd", "hp_stat":
				if ok or not ended:
					n.position.x = lane["home3"].x + lane["show"] / _best * RUN
				if ok:
					s.set_height(n, absf(sin(t * 13.0 + i * 1.7)) * 0.7 if on else 0.0)
			"atk":
				var rep := 0.5 - 0.5 * cos(_count * TAU)
				# over its head, as seen from the camera; dropped once it gives up
				var up: float = (4.4 + rep * 1.5) * lane["cof3"].scale.x if ok else 1.0
				lane["up3"] = lerpf(lane.get("up3", up), up, minf(1.0, delta * 14.0))
				if ok and on and score(lane) - _count < 1.5:
					n.position.x = lane["home3"].x + sin(t * 45.0) * 0.12      # arms shaking
				lane["cof3"].position = n.position + s.cam.transform.basis.y * lane["up3"]
				lane["cof3"].rotation.z = 0.0 if ok else 0.12
				if ok:
					s.squash(n, Vector2(1.1 - rep * 0.1, 0.9 + rep * 0.1))
			"def":
				if ok and on:
					n.position.x = lane["home3"].x + sin(t * 40.0) * 0.1 * clampf(2.5 - (score(lane) - _count), 0.0, 2.0)
				elif not ok:
					n.position.z = minf(8.5, n.position.z + delta * 8.0)        # backs away
			"beauty":
				var star: bool = _pageant_at().x == i
				var to: Vector3 = Vector3(0, 0, 1.2) if star else lane["home3"]
				n.position = n.position.lerp(to, minf(1.0, delta * 7.0))
				if ok:
					s.set_height(n, absf(sin(t * 5.0)) * 0.7 if star else 0.0)
	if _mist:
		_mist.position.x = lerpf(_mist.position.x, RUN_X - 3.4 + (_count / _best * RUN if _phase == "perform" else 0.0), minf(1.0, delta * 6.0)) if _phase_t != 0.0 else -24.0
	if _ghost:
		var grow := 0.55 + 0.65 * _count / _best
		_ghost.scale = _ghost.scale.lerp(Vector3.ONE * grow, minf(1.0, delta * 4.0))
		s.set_height(_ghost, 0.4 + sin(t * 3.0) * 0.4)
	if _spot:
		var at := _pageant_at()
		_spot.visible = at.x >= 0
		if at != _votes_seen:
			_votes_seen = at
			if at.x >= 0 and at.y > 0:
				s.pop(Vector3((at.y - 2) * 5.8, 0.9, -6.3), "+%d" % lanes[at.x]["votes"][at.y - 1], Color("ffd24d"), 4.6, 1.0, 34)

func _draw_hud(_c: Control) -> void:
	var msg := ""
	match _phase:
		"roll": msg = "ROLL YOUR DICE!"
		"cut": msg = "WHO STAYS ON STAGE?"
		_: msg = "JUDGES ARE VOTING…" if stat == "beauty" else "%s  %d" % [label.to_upper(), int(_count)]
	_plate(msg, Vector2(size.x * 0.5, size.y - 26), 20, Color.WHITE, GOLD)
