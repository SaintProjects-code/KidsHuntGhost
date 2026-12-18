extends CompGame
## 👻 Haunted Floor — a floor of square tiles over a pit, and a ghost floating
## above it. The ghost picks some tiles (they glow red), then sweeps them away:
## anyone standing on one falls and is out. Holes can't be walked over, so you
## can get trapped on a little island. It grabs more, and quicker, as it goes.
## SPD = walk speed, DEF = a bigger last-moment hop off a falling tile,
## ATK = shove again sooner, HP = shaken off a shove sooner.

const SIZES := [Vector2i(7, 5), Vector2i(7, 5), Vector2i(8, 5), Vector2i(8, 6), Vector2i(9, 6), Vector2i(10, 6)]
const SPACE := Vector2(34.0, 16.6)       # what the floor fills, in world units
const MID := Vector3(0, 0.7, 1.4)      # (the floor stands a little off the ground)
const KEYS := ["action", "left", "middle", "right"]
const DIRS4 := [Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0)]   # same order as KEYS
const SHOVE_TIME := 0.35
const NEAR := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)]

var COLS := 9
var ROWS := 6
var R := 1.3                    # half a tile
var _zoom := 1.0
var _tile: Array = []           # per tile: 0 = there, 1 = marked, 2 = gone
var _fall: Array = []           # seconds since it went (for the drop)
var _marked: Array = []         # the tiles the ghost is about to take
var _phase := "rest"            # rest → warn → sweep
var _clock := 2.2
var _ghost_at := Vector2.ZERO   # world x/z
var _ghost_to := Vector2.ZERO
var _waves := 0

func _init_game() -> void:
	record_key = "haunted_floor"
	uses = KEYS + ["attack"]
	pad_names = {"action": "▲", "left": "◀", "middle": "▼", "right": "▶"}
	how_to = "Tiles that glow red are about to vanish — get off them!\nHoles can't be crossed, so don't get trapped. ATTACK shoves whoever is in front."
	var grid: Vector2i = SIZES[clampi(lanes.size(), 1, 6) - 1]
	COLS = grid.x
	ROWS = grid.y
	R = minf(SPACE.x / COLS, SPACE.y / ROWS) * 0.5
	_zoom = R / 1.3
	_tile.resize(COLS * ROWS)
	_tile.fill(0)
	_fall.resize(COLS * ROWS)
	_fall.fill(0.0)
	_ghost_at = Vector2(0, -(ROWS + 1.5) * R)
	_ghost_to = _ghost_at
	var starts := _starts()
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		var s: Dictionary = lane["spirit"]
		lane.merge({"p": _center(starts[i]), "look": Vector2(0, 1), "kick": Vector2.ZERO, "moving": false,
			"speed": (4.6 + int(s.get("spd", 3)) * 0.12) * _zoom,
			"hop": (0.12 + int(s.get("def", 3)) * 0.04) * R,     # how far you can scramble when your tile goes
			"rest_time": 4.0 - int(s.get("atk", 3)) * 0.15,     # seconds between shoves
			"tough": 1.15 - int(s.get("hp_stat", 3)) * 0.08,    # × how long a shove shakes you
			"rest": 1.5, "swing": 0.0, "stun": 0.0, "face_r": false,
			"think": 0.0, "react": randf_range(0.12, 0.4), "goal": starts[i]})
		lane["hearts"] = 1
		lane["max_hearts"] = 1

# Corners first, then the middles of the long sides.
func _starts() -> Array:
	var r := ROWS - 1
	var c := COLS - 1
	return [Vector2i(1, 1), Vector2i(c - 1, r - 1), Vector2i(c - 1, 1), Vector2i(1, r - 1),
		Vector2i(c / 2, 0), Vector2i(c / 2, r)]

func status(lane: Dictionary) -> String:
	return "SAFE" if alive(lane) else "OUT"

func keys_text(lane: Dictionary) -> String:
	return "hold  %s    shove  %s" % [" ".join(KEYS.map(func(a): return btn(lane, a))), btn(lane, "attack").trim_suffix(" ATTACK")]

# ── the tiles ─────────────────────────────────────────────────────────────────

func _id(c: Vector2i) -> int:
	return c.y * COLS + c.x

func _inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS

func _solid(c: Vector2i) -> bool:
	return _inside(c) and _tile[_id(c)] != 2

func _near(c: Vector2i) -> Array:
	return NEAR.map(func(d): return c + d)

# Tile → its middle (world x/z, from MID).
func _center(c: Vector2i) -> Vector2:
	return Vector2((c.x - (COLS - 1) * 0.5) * 2.0 * R, (c.y - (ROWS - 1) * 0.5) * 2.0 * R)

# World x/z → the tile it's on.
func _hex_at(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / (2.0 * R) + COLS * 0.5), floori(p.y / (2.0 * R) + ROWS * 0.5))

func _on(lane: Dictionary) -> Vector2i:
	return _hex_at(lane["p"])

# Steps from `c` to every tile, over tiles that are still there (-1 = can't get there).
func _distances(c: Vector2i) -> Array:
	var d := []
	d.resize(COLS * ROWS)
	d.fill(-1)
	if not _solid(c):
		return d
	d[_id(c)] = 0
	var q := [c]
	while not q.is_empty():
		var a: Vector2i = q.pop_front()
		for b in _near(a):
			if _solid(b) and d[_id(b)] < 0:
				d[_id(b)] = d[_id(a)] + 1
				q.append(b)
	return d

# ── the ghost ─────────────────────────────────────────────────────────────────

func _tick(delta: float) -> void:
	for i in _fall.size():
		if _tile[i] == 2:
			_fall[i] += delta
	_ghost_at = _ghost_at.move_toward(_ghost_to, delta * (10.0 + t * 0.1) * _zoom)
	_clock -= delta
	if _clock <= 0.0:
		match _phase:
			"rest":
				_pick()
				_phase = "warn"
				_clock = maxf(1.15, 2.4 - t * 0.016)
			"warn":
				_sweep()
				_phase = "rest"
				_clock = maxf(0.3, 1.0 - t * 0.01)
	for lane in survivors():
		for k in ["stun", "rest", "swing"]:
			lane[k] = maxf(0.0, lane[k] - delta)
		if lane["kick"] != Vector2.ZERO:
			_move(lane, lane["kick"] * delta)
			lane["kick"] = lane["kick"].move_toward(Vector2.ZERO, delta * 20.0 * R)
		if lane["stun"] > 0.0:
			lane["moving"] = false
			continue
		if not lane["human"] and lane["rest"] <= 0.0 and randf() < delta * 2.0 and not _in_reach(lane).is_empty():
			_shove(lane)
		_walk(lane, delta)
	result_value = floorf(t)

# The ghost's next grab: a row, a column, a patch, or a scatter of tiles. As it
# goes on they get bigger, and more often land right on somebody.
func _pick() -> void:
	_waves += 1
	var left := range(COLS * ROWS).filter(func(i): return _tile[i] == 0)
	var people := survivors().map(func(l): return _on(l))
	var at: Vector2i
	if randf() < minf(0.9, 0.3 + t * 0.012) and not people.is_empty():
		at = people.pick_random()
	else:
		var i: int = left.pick_random()
		at = Vector2i(i % COLS, i / COLS)
	var grab := []
	match randi() % (4 if _waves > 2 else 2):
		0:      # a row
			for x in COLS:
				grab.append(Vector2i(x, at.y))
		1:      # a column
			for y in ROWS:
				grab.append(Vector2i(at.x, y))
		2:      # a patch round `at`, growing
			var d := _distances(at) if _solid(at) else []
			var reach := 1 if t < 45.0 else 2
			for i in d.size():
				if d[i] >= 0 and d[i] <= reach:
					grab.append(Vector2i(i % COLS, i / COLS))
		3:      # a scatter
			left.shuffle()
			for i in left.slice(0, 5 + int(t / 10.0)):
				grab.append(Vector2i(i % COLS, i / COLS))
			grab.append(at)
	_marked = grab.filter(func(c): return _inside(c) and _tile[_id(c)] == 0)
	# never the whole floor at once: keep at least a couple of tiles
	if left.size() - _marked.size() < 2:
		_marked = _marked.slice(0, maxi(0, left.size() - 2))
	for c in _marked:
		_tile[_id(c)] = 1
	var mid := Vector2.ZERO
	for c in _marked:
		mid += _center(c)
	if not _marked.is_empty():
		_ghost_to = mid / _marked.size()
	Sfx.play("whoosh", 0.7, -6.0)

func _sweep() -> void:
	for c in _marked:
		_tile[_id(c)] = 2
		_fall[_id(c)] = 0.0
	for lane in survivors():
		if _solid(_on(lane)):
			continue
		# a last scramble: onto a tile that's still there, if one is close enough
		var saved := false
		for k in 12:
			var to: Vector2 = lane["p"] + Vector2.from_angle(k * TAU / 12.0) * lane["hop"]
			if _solid(_hex_at(to)):
				lane["p"] = to
				saved = true
				break
		if not saved:
			stage.pop(lane["n3"], "BOO!", Color("c8a0ff"), 3.0, 1.2, 28)
			knock_out(lane)
	if not _marked.is_empty():
		stage.shake(0.35)
		Sfx.play("hit", 0.6, -8.0)
	_marked = []

# ── walking ───────────────────────────────────────────────────────────────────

# Slide along: a step that would go over a hole (or off the floor) stops.
func _move(lane: Dictionary, step: Vector2) -> void:
	var p: Vector2 = lane["p"]
	var pad := R * 0.22
	for v in [step, Vector2(step.x, 0), Vector2(0, step.y)]:
		if v == Vector2.ZERO:
			continue
		var to: Vector2 = p + v
		if _solid(_hex_at(to + v.normalized() * pad)) and _solid(_hex_at(to)):
			lane["p"] = to
			return

func _walk(lane: Dictionary, delta: float) -> void:
	var want := _wish(lane) if lane["human"] else _cpu_way(lane, delta)
	lane["moving"] = want != Vector2.ZERO
	if not lane["moving"]:
		return
	want = want.normalized()
	lane["look"] = want
	if absf(want.x) > 0.2:
		lane["face_r"] = want.x > 0.0
	_move(lane, want * lane["speed"] * delta)

# The way a human wants to go: the buttons they hold (two at once go
# diagonally), or towards the mouse.
func _wish(lane: Dictionary) -> Vector2:
	var v := Vector2.ZERO
	for d in 4:
		if is_held(lane, KEYS[d]):
			v += DIRS4[d]
	if v == Vector2.ZERO and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and get_viewport().gui_get_hovered_control() == self \
			and lanes.filter(func(l): return l["human"]).size() == 1:
		var to: Vector3 = stage.point_at(get_local_mouse_position()) - _pos(lane)
		if Vector2(to.x, to.z).length() > R * 0.3:
			v = Vector2(to.x, to.z)
	return v

func _on_action(lane: Dictionary, action: String) -> void:
	if action == "attack":
		_shove(lane)

func _gui_input(_ev: InputEvent) -> void:
	pass      # (the mouse is read in _wish)

# CPUs: when their tile glows, run for the nearest safe one; otherwise drift
# toward the roomiest part of the floor now and then.
func _cpu_way(lane: Dictionary, delta: float) -> Vector2:
	var c := _on(lane)
	if not _inside(c):
		return Vector2.ZERO
	var danger: bool = _tile[_id(c)] == 1
	lane["think"] -= delta
	if lane["think"] <= 0.0 or (danger and _tile[_id(lane["goal"])] != 0):
		lane["think"] = lane["react"] * randf_range(0.7, 1.4) if danger else randf_range(1.0, 2.5)
		var dist := _distances(c)
		var best := c
		var low := INF
		for i in COLS * ROWS:
			if dist[i] < 0 or _tile[i] != 0:
				continue
			var p := Vector2i(i % COLS, i / COLS)
			var room := _near(p).filter(func(n): return _solid(n)).size()
			var cost: float = dist[i] * (1.0 if danger else 0.6) - room * 0.6 + randf() * 1.5
			if cost < low:
				low = cost
				best = p
		lane["goal"] = best
	var aim := _center(lane["goal"])
	if c != lane["goal"]:
		var to_goal := _distances(lane["goal"])
		for n in _near(c):
			if _solid(n) and to_goal[_id(n)] >= 0 and to_goal[_id(n)] < to_goal[_id(c)]:
				aim = _center(n)
				break
	var way: Vector2 = aim - lane["p"]
	return way if way.length() > R * 0.12 else Vector2.ZERO

# ── shoving ───────────────────────────────────────────────────────────────────

func _in_reach(lane: Dictionary) -> Array:
	return survivors().filter(func(l):
		var way: Vector2 = l["p"] - lane["p"]
		return l != lane and way.length() < R * 1.7 and way.normalized().dot(lane["look"]) > 0.4)

func _shove(lane: Dictionary) -> void:
	if lane["rest"] > 0.0 or lane["stun"] > 0.0 or not alive(lane):
		return
	lane["rest"] = lane["rest_time"]
	lane["swing"] = SHOVE_TIME
	Sfx.play("whoosh")
	for l in _in_reach(lane):
		l["stun"] = 0.6 * l["tough"]
		l["hurt"] = 0.5
		l["kick"] = lane["look"] * 7.0 * R
		stage.pop(l["n3"], "SHOVED!", Color("ffe23a"), 3.0, 0.8, 20)

# ── 3D ────────────────────────────────────────────────────────────────────────
var _tiles3: Array = []
var _ghost3: Node3D
var _shadow3: MeshInstance3D
const TOP_A := Color("d9c9a3")
const TOP_B := Color("c4b28a")

func _at(p: Vector2) -> Vector3:
	return MID + Vector3(p.x, 0, p.y)

func _pos(lane: Dictionary) -> Vector3:
	return _at(lane["p"])

func _build_3d(s) -> void:
	s.ground(place, 0.6)
	# the dark pit under the floor, and a stone rim round it
	var w := COLS * 2.0 * R
	var h := ROWS * 2.0 * R
	s.box(Vector3(w + 0.4, 0.1, h + 0.4), Color("0c0a1c"), Vector3(MID.x, 0.0, MID.z), true)
	for side in [-1.0, 1.0]:
		s.box(Vector3(w + 1.6, 1.0, 0.8), Color("4a3f6b"), Vector3(MID.x, 0.5, MID.z + side * (h * 0.5 + 0.4)))
		s.box(Vector3(0.8, 1.0, h), Color("4a3f6b"), Vector3(MID.x + side * (w * 0.5 + 0.4), 0.5, MID.z))
	for y in ROWS:
		for x in COLS:
			var b: MeshInstance3D = s.box(Vector3(R * 1.88, 0.5, R * 1.88), TOP_A if (x + y) % 2 == 0 else TOP_B, _at(_center(Vector2i(x, y))))
			_tiles3.append(b)
	for lane in lanes:
		add_spirit(s, lane, _pos(lane), 0.42 * _zoom, false, 2.8 * _zoom, 14)
	_shadow3 = s.cone(1.6 * _zoom, 1.6 * _zoom, 0.01, Color(0.1, 0.0, 0.2, 0.4), Vector3.ZERO, null, true)
	_ghost3 = s.spirit("Haunty", Color.WHITE, _at(_ghost_at), 0.95 * _zoom, false)

func _update_3d(s, delta: float) -> void:
	var blink := 0.5 + 0.5 * sin(t * (12.0 if _clock < 0.7 else 6.0))
	for i in _tiles3.size():
		var n: MeshInstance3D = _tiles3[i]
		var home := _at(_center(Vector2i(i % COLS, i / COLS))) + Vector3(0, -0.25, 0)
		var base := TOP_A if (i % COLS + i / COLS) % 2 == 0 else TOP_B
		match _tile[i]:
			0:
				n.position = home
				n.material_override.albedo_color = base
			1:      # marked: red, and shaking near the end
				n.position = home + (Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.07 if _clock < 0.7 else Vector3.ZERO)
				n.material_override.albedo_color = base.lerp(Color("ff3b4a"), 0.5 + blink * 0.45)
			2:      # gone: drops into the pit
				var f: float = _fall[i]
				n.position = home - Vector3(0, f * f * 9.0, 0)
				n.visible = f < 0.3
	for lane in lanes:
		var n: Node3D = lane["n3"]
		if not alive(lane):
			n.position.y -= delta * 7.0
			n.visible = n.position.y > -0.5
			continue
		var sw: float = sin(lane["swing"] / SHOVE_TIME * PI)
		var ahead := Vector3(lane["look"].x, 0, lane["look"].y)
		n.position = _pos(lane) + ahead * sw * 0.5 * _zoom
		s.sprite_of(n).flip_h = lane["face_r"]
		s.set_height(n, absf(sin(t * 12.0)) * 0.25 if lane["moving"] else 0.0)
		s.squash(n, Vector2.ONE if lane["stun"] <= 0.0 else Vector2(1.15, 0.75))
	# the ghost bobs high over the tiles it's after, and swoops at the end
	var g := _at(_ghost_at)
	_ghost3.position = g
	s.set_height(_ghost3, 3.4 + sin(t * 2.5) * 0.3 - (1.4 if _phase == "warn" and _clock < 0.45 else 0.0))
	s.squash(_ghost3, Vector2.ONE * (1.0 + sin(t * 5.0) * 0.05))
	s.sprite_of(_ghost3).flip_h = _ghost_to.x > _ghost_at.x
	_shadow3.position = g + Vector3(0, 0.08, 0)

func _draw_hud(c: Control) -> void:
	for lane in survivors():      # the shove button filling up again
		if lane["human"]:
			var ready: float = 1.0 - lane["rest"] / lane["rest_time"]
			stage.meter(c, stage.screen(_pos(lane)) + Vector2(0, 14), 40, 7, ready, Color("ff5a4a") if ready >= 1.0 else Color("8a8aa0"))
	var msg := "GET OFF THE RED TILES!" if _phase == "warn" else "WATCH THE GHOST!"
	_plate(msg, Vector2(size.x * 0.5, size.y - 22), 18, Color("ffb0b8") if _phase == "warn" else Color("e0d0ff"), Color("8e6fd6"))
