extends CompGame
## 🧗 Spirit Climb — your spirit bounces by itself; steer LEFT / RIGHT (the
## sides wrap round) to land on the next platform. The camera creeps
## up by itself and follows the LEADER (it never comes back down): drop off the bottom of the screen and
## you're out.
## Platforms: normal, drifting (purple), crumbling (grey — one bounce), spring
## (gold), cloud (soft), blink (switches on and off), rocket (red).
## Beside the real way up there are TRAPS (red with black spikes: a tiny hop
## and you can't steer for a moment).
## Everyone gets their own tiles, but the
## same number of each kind. 
## ATK = springs and rockets throw you higher, DEF = heavier: you fall faster,
## SPD = steers faster, HP = shakes off a trap sooner.

const JUMP_V := 640.0         # bounce speed (px/s; 24 px = 1 world unit)
const SPRING_V := 790.0        # about 1.5 normal jumps high
const ROCKET_V := 920.0        # about 2
const GRAVITY := 1200.0
const PLAT_W := 0.26          # platform width, as a fraction of the column
const REACH := 0.05           # how far past its edge you still land
const VIEW := 640.0           # px of height on screen
const U := 24.0
const PLAT_COLORS := {"normal": Color("4be0a8"), "move": Color("a978ff"), "crumble": Color("9a9ab0"),
	"spring": Color("ffd24d"), "cloud": Color("eef4ff"), "blink": Color("35c8ff"), "rocket": Color("ff6a3a"),
	"trap": Color("e5323c")}

var _floor := -80.0           # height of the bottom edge of the screen (px)
var _leader: Dictionary = {}
var _decks: Array = []       # the tiles for every 8 steps up: {kinds, gaps, traps}

func _init_game() -> void:
	record_key = "spirit_climb_2"
	uses = ["left", "right"]
	wall = true
	how_to = "Your spirit bounces by itself — steer it onto the next platform.\nThe leader moves the camera — fall off the screen and you're out!\nSpikes sting, and blue platforms switch on and off."
	for lane in lanes:
		var s: Dictionary = lane["spirit"]
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		lane.merge({
			"x": 0.5, "y": 0.0, "vy": 0.0, "best": 0.0,
			"jump": JUMP_V,
			"spring": 0.955 + int(s.get("atk", 3)) * 0.015,       # × the spring's power
			"heavy": 0.94 + int(s.get("def", 3)) * 0.03,       # × gravity on the way down
			"stun_time": 1.05 - int(s.get("hp_stat", 3)) * 0.1,
			"steer": 0.66 + int(s.get("spd", 3)) * 0.04,       # columns per second
			"stun": 0.0, "squash": Vector2.ONE, "plats": [], "next_y": 0.0, "deck": 0, "rng": rng, "face_r": false,
			"think": 0.0, "target_x": 0.5, "skill": randf_range(0.6, 0.95),
		})
		lane["hearts"] = 1
		_spawn_plats(lane, 900.0)
		lane["plats"][0]["x"] = 0.5   # always a platform under the start
		lane["plats"][0]["kind"] = "normal"

func status(lane: Dictionary) -> String:
	return "%d m" % int(lane["best"] / 10.0)

func score(lane: Dictionary) -> float:
	return lane["best"]

func keys_text(lane: Dictionary) -> String:
	return "hold  %s   %s" % [btn(lane, "left"), btn(lane, "right")]

# Fill platforms up to height `top`, a deck of 8 at a time. Everyone climbs
# through the same decks — the same tiles and gaps — but shuffled their own way.
func _spawn_plats(lane: Dictionary, top: float) -> void:
	var rng: RandomNumberGenerator = lane["rng"]
	while lane["next_y"] < top:
		if lane["deck"] >= _decks.size():
			_decks.append(_new_deck(_decks.size()))
		var deck: Dictionary = _decks[lane["deck"]]
		lane["deck"] += 1
		var kinds: Array = deck["kinds"].duplicate()
		var gaps: Array = deck["gaps"].duplicate()
		kinds.shuffle()
		gaps.shuffle()
		# traps stand across from a real platform (never a moving one: it would
		# slide underneath), so there's always a way up
		var by := range(kinds.size()).filter(func(k): return kinds[k] != "move")
		by.shuffle()
		by = by.slice(0, deck["traps"])
		for k in kinds.size():
			var y: float = lane["next_y"]
			lane["plats"].append({"x": rng.randf_range(0.15, 0.85), "y": y, "kind": kinds[k],
				"dx": rng.randf_range(0.12, 0.26) * (1.0 if rng.randf() < 0.5 else -1.0), "gone": false, "phase": rng.randf() * TAU})
			if by.has(k):
				var side := fposmod(lane["plats"][-1]["x"] + rng.randf_range(0.38, 0.62), 1.0)
				lane["plats"].append({"x": clampf(side, 0.14, 0.86), "y": y + rng.randf_range(-22.0, 34.0),
					"kind": "trap", "dx": 0.0, "gone": false, "phase": rng.randf() * TAU,
					"fooled": randf() > 0.62 + lane["skill"] * 0.35})      # does a CPU fall for it?
			lane["next_y"] = y + gaps[k]

# Deck n: higher up there are more kinds, more traps and wider gaps.
func _new_deck(n: int) -> Dictionary:
	var hard := clampf(n / 7.0, 0.0, 1.0)
	var kinds := ["spring", "move", "normal", "normal"]
	if n == 0:
		kinds.append_array(["move", "normal", "normal", "normal"])
	else:
		kinds.append_array(["blink", "crumble"])
		for k in 2:
			kinds.append(["cloud", "move", "blink", "crumble", "normal"].pick_random())
		if n >= 3:
			kinds[3] = "rocket" if n % 2 else "blink"
	return {"kinds": kinds, "gaps": range(8).map(func(_k): return randf_range(72.0, 98.0) + hard * 32.0),
		"traps": 0 if n == 0 else 1 + int(hard * 2.0)}

func _tick(delta: float) -> void:
	for lane in survivors():
		_step(lane, delta)
		result_value = maxf(result_value, floorf(lane["best"] / 10.0))
		if _leader.is_empty() or not alive(_leader) or lane["y"] > _leader["y"] + 20.0:
			_leader = lane
	# The camera creeps up all the time, a little faster as it goes on, and
	# gently follows the leader (it only hurries when they'd leave the top).
	# The leader sits lower on the screen later on: less room to fall behind.
	if t > 2.5:      # a moment to find your feet
		var ahead: float = _leader["y"] - VIEW * lerpf(0.66, 0.4, t / TIME_LIMIT) - _floor
		var rise := 22.0 + t * 0.6 + clampf(ahead * 0.8, 0.0, 75.0)
		_floor += (rise + maxf(0.0, _leader["y"] - _floor - VIEW * 0.82) * 4.0) * delta
	for lane in survivors():
		if lane["y"] < _floor - 30.0:
			knock_out(lane)

func name_tag(lane: Dictionary) -> String:
	return ("👑 " if running and alive(lane) and not _leader.is_empty() and _leader == lane else "") + super.name_tag(lane)

func _step(lane: Dictionary, delta: float) -> void:
	lane["squash"] = lane["squash"].lerp(Vector2.ONE, clampf(delta * 9.0, 0, 1))
	var dir := steer(lane) if lane["human"] else _cpu_steer(lane, delta)
	lane["stun"] = maxf(0.0, lane["stun"] - delta)
	if lane["stun"] > 0.0:
		dir = 0.0
	if dir != 0.0:
		lane["face_r"] = dir > 0.0
	lane["x"] = fposmod(lane["x"] + dir * lane["steer"] * delta, 1.0)
	var prev_y: float = lane["y"]
	lane["vy"] -= GRAVITY * (lane["heavy"] if lane["vy"] < 0.0 else 1.0) * delta
	lane["y"] += lane["vy"] * delta
	for p in lane["plats"]:
		if p["kind"] == "move":
			p["x"] += p["dx"] * delta
			if p["x"] < 0.14 or p["x"] > 0.86:
				p["x"] = clampf(p["x"], 0.14, 0.86)
				p["dx"] *= -1.0
	# landing: only while falling, crossing a platform's top
	if lane["vy"] < 0.0:
		for p in lane["plats"]:
			if p["gone"] or prev_y < p["y"] or lane["y"] > p["y"] or not _solid(p):
				continue
			if absf(_wrap_dx(lane["x"], p["x"])) < PLAT_W * 0.5 + REACH:
				lane["y"] = p["y"]
				_bounce(lane, p)
				break
	# the ground holds everyone up until it has scrolled away
	if lane["y"] < 0.0 and _floor < -20.0:
		lane["y"] = 0.0
		lane["vy"] = lane["jump"]
		lane["squash"] = Vector2(1.35, 0.7)
	lane["best"] = maxf(lane["best"], lane["y"])
	_spawn_plats(lane, maxf(_floor, 0.0) + VIEW * 1.6)
	lane["plats"] = lane["plats"].filter(func(p): return p["y"] > _floor - 60.0)

# A blink platform: on for 1.7 s, off for 1.1 s. You can only land while it's on.
func _blink(p: Dictionary) -> float:      # seconds until it goes off (< 0 = off)
	return 1.7 - fmod(t + p["phase"], 2.8)

func _solid(p: Dictionary) -> bool:
	return p["kind"] != "blink" or _blink(p) > 0.0

func _bounce(lane: Dictionary, p: Dictionary) -> void:
	var boost: bool = p["kind"] in ["spring", "rocket"]
	match p["kind"]:
		"trap":
			lane["vy"] = lane["jump"] * 0.5
			lane["stun"] = lane["stun_time"]
			lane["hurt"] = 0.5
			p["gone"] = true      # it only bites once
			stage.pop(lane["n3"], "OUCH!", Color("ff6a6a"), 3.4, 0.8, 22)
		"rocket": lane["vy"] = ROCKET_V * lane["spring"]
		"spring":
			lane["vy"] = SPRING_V * lane["spring"]
			p["boing"] = t
		"cloud": lane["vy"] = lane["jump"] * 0.88
		_: lane["vy"] = lane["jump"]
	lane["squash"] = Vector2(1.35, 0.7)
	if p["kind"] == "crumble":
		p["gone"] = true
	if lane.has("cx3"):
		stage.burst(_at(lane, p["x"], p["y"]), PLAT_COLORS[p["kind"]], 8 if boost or p["gone"] else 3, 5.0, -9999.0)
	if lane["human"]:
		Sfx.play("crash" if p["gone"] else ("collect" if boost else "jump"), 1.0 if boost else 1.2, -8.0)

# Shortest horizontal distance on the wrapping column.
func _wrap_dx(a: float, b: float) -> float:
	return fposmod(b - a + 0.5, 1.0) - 0.5

# CPU: pick the highest platform it can reach and steer towards it.
func _cpu_steer(lane: Dictionary, delta: float) -> float:
	lane["think"] -= delta
	if lane["think"] <= 0.0:
		lane["think"] = randf_range(0.1, 0.25) / lane["skill"]
		var reach: float = lane["y"] + lane["vy"] * lane["vy"] / (2.0 * GRAVITY) if lane["vy"] > 0.0 else lane["y"]
		var best = null
		for p in lane["plats"]:
			if p["gone"] or not _solid(p) or (p.has("fooled") and not p["fooled"]) or p["y"] > reach - 10.0 or p["y"] < lane["y"] - 170.0:
				continue
			if best == null or p["y"] > best["y"]:
				best = p
		if best != null:
			lane["target_x"] = fposmod(best["x"] + randf_range(-0.09, 0.09) / lane["skill"], 1.0)
	var dx := _wrap_dx(lane["x"], lane["target_x"])
	return 0.0 if absf(dx) < 0.03 else signf(dx)

# ── 3D ────────────────────────────────────────────────────────────────────────
# Seen from the side: the place's skyline at the bottom, then up through the
# clouds into the night.
var _cam_y := 12.0
var _col_w := 8.0
var _clouds: Array = []
var _stars: Array = []

func _build_3d(s) -> void:
	var g: Node3D = s.ground(place)
	g.position.z = -20.0   # everything stands behind the climbers
	_col_w = minf(43.0 / lanes.size(), 11.0) - 1.0
	for k in 12:
		var c := Node3D.new()
		c.position = Vector3(randf_range(-32, 32), 10.0 + k * 4.0, randf_range(-34, -16))
		s.world.add_child(c)
		for b in 4:
			var blob: MeshInstance3D = s.ball(randf_range(1.2, 2.2), Color(1, 1, 1, 1), Vector3((b - 1.5) * 1.9, randf_range(-0.3, 0.5), 0), true, c)
			blob.scale.z = 0.4
		_clouds.append(c)
	for k in 40:
		_stars.append(s.box(Vector3.ONE * randf_range(0.12, 0.28), Color(1, 1, 1, 0.0), Vector3(randf_range(-36, 36), 0, -40), true))
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		var cx: float = s.lane_x(i, lanes.size(), _col_w + 1.0)
		lane["cx3"] = cx
		lane["area"] = Rect2(cx - (_col_w + 1.0) * 0.5, -100, _col_w + 1.0, 100000)
		lane["back3"] = s.box(Vector3(_col_w, 60, 0.1), Color(Color(lane["color"]).darkened(0.5), 0.34), Vector3(cx, 0, -1.6), true)
		lane["rails3"] = []
		for side in [-1.0, 1.0]:
			lane["rails3"].append(s.box(Vector3(0.14, 60, 0.14), Color(1, 1, 1, 0.75), Vector3(cx + side * _col_w * 0.5, 0, -1.5), true))
		add_spirit(s, lane, _at(lane, 0.5, 0.0), clampf(_col_w / 10.0, 0.5, 0.72))
		lane["n3"].get_node("Shadow").visible = false
		lane["pl3"] = []
	_follow(s)

func _at(lane: Dictionary, x: float, y: float) -> Vector3:
	return Vector3(lane["cx3"] + (x - 0.5) * _col_w, y / U, 0)

func _follow(s) -> void:
	_cam_y = (_floor + VIEW * 0.5) / U
	s.aim(Vector3(0, _cam_y, 60), Vector3(0, _cam_y, 0))

func _update_3d(s, delta: float) -> void:
	_follow(s)
	var high := clampf(_cam_y / 190.0, 0.0, 1.0)
	s.env.background_color = Color("6fc3f2").lerp(Color("e58a6a"), clampf(high * 2.2, 0, 1)).lerp(Color("1b1440"), clampf(high * 2.0 - 0.9, 0, 1))
	for c in _clouds:
		c.position.x += delta * 0.5
		if c.position.x > 36.0:
			c.position.x = -36.0
		if c.position.y < _cam_y - 24.0:
			c.position.y += 50.0
	for k in _stars.size():
		_stars[k].position.y = _cam_y + fposmod(k * 7.3 - _cam_y * 0.25, 40.0) - 20.0
		_stars[k].material_override.albedo_color.a = clampf(high * 2.4 - 1.0, 0.0, 0.9)
	for lane in lanes:
		for n in [lane["back3"]] + lane["rails3"]:
			n.position.y = _cam_y
		var pairs: Array = lane["pl3"]
		if not ended:
			for p in lane["plats"]:
				if not p.has("n3"):
					p["n3"] = _plat_node(s, p["kind"])
					pairs.append([p, p["n3"]])
		for pr in pairs.duplicate():
			var p: Dictionary = pr[0]
			if p["gone"] or not lane["plats"].has(p) or not alive(lane):
				pr[1].queue_free()
				pairs.erase(pr)
				continue
			pr[1].position = _at(lane, p["x"], p["y"]) + Vector3(0, -0.25, 0)
			if p.has("boing"):
				var k: float = t - p["boing"]
				pr[1].scale.y = 1.0 - 0.45 * exp(-k * 6.0) * cos(k * 26.0)
			if p["kind"] == "blink":      # flickers just before it goes off
				var left := _blink(p)
				var on := left > 0.45 or (left > 0.0 and int(left * 14.0) % 2 == 0)
				for c in pr[1].get_child_count():
					pr[1].get_child(c).visible = on == (c > 0)
		var n: Node3D = lane["n3"]
		n.visible = alive(lane)
		n.position = _at(lane, lane["x"], lane["y"])
		s.squash(n, lane["squash"])
		s.sprite_of(n).flip_h = lane["face_r"]

func _plat_node(s, kind: String) -> Node3D:
	var n := Node3D.new()
	s.world.add_child(n)
	var w := _col_w * PLAT_W
	var col: Color = PLAT_COLORS[kind]
	if kind == "cloud":
		for k in 3:
			var b: MeshInstance3D = s.ball(w * 0.26, col, Vector3((k - 1) * w * 0.3, 0, 0), true, n)
			b.scale.y = 0.7
		return n
	if kind == "spring":      # a gold pad on a steel coil, on a little foot
		for part in [[w, 0.36, 0.07, col], [w * 0.7, 0.3, -1.5, col.darkened(0.3)]]:
			s.box(Vector3(part[0] + 0.24, part[1] + 0.24, 1.5), INK, Vector3(0, part[2], -0.1), true, n)
			s.box(Vector3(part[0], part[1], 1.5), part[3], Vector3(0, part[2], 0), true, n)
		for k in 5:
			var at := Vector3(0, -0.25 - k * 0.26, 0)
			var tilt := 0.3 if k % 2 else -0.3
			s.box(Vector3(w * 0.5 + 0.14, 0.32, 0.3), INK, at + Vector3(0, 0, -0.3), true, n).rotation.z = tilt
			s.box(Vector3(w * 0.5, 0.17, 0.3), Color("e8eef8"), at + Vector3(0, 0, 0.1), true, n).rotation.z = tilt
		return n
	if kind == "blink":       # what's left of it while it's off
		s.box(Vector3(w, 0.5, 0.2), Color(col, 0.22), Vector3.ZERO, true, n)
	s.box(Vector3(w + 0.24, 0.74, 1.5), INK, Vector3(0, -0.02, -0.1), true, n)
	s.box(Vector3(w, 0.5, 1.5), col.darkened(0.25), Vector3(0, 0, 0), true, n)
	s.box(Vector3(w, 0.22, 1.6), col.lightened(0.15), Vector3(0, 0.15, 0), true, n)
	match kind:
		"crumble":
			for x in [-0.22, 0.14]:
				s.box(Vector3(0.12, 0.5, 0.1), INK, Vector3(x * w, 0, 0.8), true, n)
		"trap":
			for k in 4:
				s.cone(0.26, 0.02, 0.75, Color("08070c"), Vector3((k - 1.5) * w * 0.24, 0.6, 0.2), n, true)
		"rocket":
			s.cone(0.4, 0.05, 1.0, Color.WHITE, Vector3(0, 0.75, 0), n, true)
		"move":
			for x in [-1, 1]:
				s.cone(0.2, 0.2, 0.2, Color.WHITE, Vector3(x * w * 0.35, 0, 0.8), n, true)
	return n

# A red edge under anyone about to drop off the screen.
func _draw_hud(c: Control) -> void:
	for lane in survivors():
		var near := 1.0 - clampf((lane["y"] - _floor) / 170.0, 0.0, 1.0)
		if near > 0.0:
			var a: Vector2 = stage.screen(Vector3(lane["cx3"] - _col_w * 0.5, _cam_y, 0))
			var b: Vector2 = stage.screen(Vector3(lane["cx3"] + _col_w * 0.5, _cam_y, 0))
			for k in 6:
				c.draw_rect(Rect2(a.x, size.y - (k + 1) * 9.0, b.x - a.x, (k + 1) * 9.0), Color(1.0, 0.15, 0.2, near * 0.16))
