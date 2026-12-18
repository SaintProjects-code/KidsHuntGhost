extends CompGame
## 🌀 Dark Maze — one big, pitch-dark maze, made up fresh every game and bigger
## with more players. Everyone starts in their own corner and only sees the
## circle of light around them. Find the star! Whoever gets it scores a point
## and a new one appears somewhere else straight away. Most stars after a
## minute wins. A star nobody finds for a while starts to shine in the dark.
## Move with UP / LEFT / DOWN / RIGHT (the action key is UP) or hold the mouse.
## ATTACK is a punch: it stuns whoever is right in front (not through walls).
## SPD = walks faster, DEF = a bigger circle of light, ATK = stuns for longer,
## HP = gets over a stun sooner.

# The maze grows with the number of players: columns × rows for 1…6 of them.
const SIZES := [Vector2i(10, 4), Vector2i(10, 4), Vector2i(12, 5), Vector2i(13, 6), Vector2i(15, 6), Vector2i(17, 7)]
const SPACE := Vector2(38.6, 17.0)       # what it fills, in world units
const MID := Vector3(0, 0, 1.5)
const WALL_H := 1.0
const WALL_W := 0.45
const STEP := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]
const KEYS := ["action", "left", "middle", "right"]      # same order as STEP
const REST := 3.5             # seconds between attacks
const SAFE := 1.5             # nobody can stun you again for this long
const GLOW_AT := 8.0          # seconds until a star nobody has found lights up
const DARKNESS := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled;
uniform vec3 lights[12];      // x, z, radius
uniform float dark = 1.0;
varying vec2 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	float d = 1.0;
	for (int i = 0; i < 12; i++) {
		float r = lights[i].z;
		if (r > 0.01) { d *= smoothstep(r * 0.78, r, distance(at, lights[i].xy)); }
	}
	ALBEDO = vec3(0.02, 0.015, 0.05);
	ALPHA = d * dark;
}
"""

var COLS := 16
var ROWS := 7
var CELL := 2.4               # world units
var _zoom := 1.0              # 1 = the size for 4 players
var _open: Array = []         # per cell: [up, left, down, right] ways out
var _star := {}               # {cell, dist (steps from every cell), n3, shine, t}

func _init_game() -> void:
	record_key = "dark_maze_stars"
	time_limit = 60.0
	uses = KEYS + ["attack"]
	pad_names = {"action": "▲", "left": "◀", "middle": "▼", "right": "▶"}
	how_to = "It's dark! Find the star — then look for the next one.\nMost stars after one minute wins! ATTACK punches whoever is in front of you."
	var grid: Vector2i = SIZES[clampi(lanes.size(), 1, 6) - 1]
	COLS = grid.x
	ROWS = grid.y
	CELL = minf(SPACE.x / COLS, SPACE.y / ROWS)
	_zoom = CELL / 2.4
	for lane in lanes:
		var s: Dictionary = lane["spirit"]
		lane.merge({"cell": Vector2i.ZERO, "to": Vector2i.ZERO, "k": 0.0, "dir": -1, "last": -1, "tap": 0.0,
			"speed": (3.49 + int(s.get("spd", 3)) * 0.07) / sqrt(_zoom),
			"light": (2.8 + int(s.get("def", 3)) * 0.2) * _zoom,
			"power": 0.7 + int(s.get("atk", 3)) * 0.1,           # seconds of stun
			"tough": 1.15 - int(s.get("hp_stat", 3)) * 0.08,      # × a stun they take
			"look": 2, "punch": 2, "arm": 0.6, "stun": 0.0, "immune": 0.0, "rest": 1.5, "swing": 0.0,
			"stars": 0, "seen": {}, "nose": randf_range(0.08, 0.35), "face_r": false})
	_new_maze()

func status(lane: Dictionary) -> String:
	return "★ %d" % lane["stars"]

# Most stars; level → whoever is nearest to the next one.
func score(lane: Dictionary) -> float:
	return lane["stars"] * 1000.0 - _steps(lane["cell"])

func finish() -> void:
	var best: int = lanes.map(func(l): return l["stars"]).max()
	end_note = "%d star%s!" % [best, "" if best == 1 else "s"]
	super.finish()

func name_tag(lane: Dictionary) -> String:
	var top: int = lanes.map(func(l): return l["stars"]).max()
	return ("👑 " if top > 0 and lane["stars"] == top else "") + super.name_tag(lane)

func keys_text(lane: Dictionary) -> String:
	return "hold  %s    attack  %s" % [" ".join(KEYS.map(func(a): return btn(lane, a))), btn(lane, "attack").trim_suffix(" ATTACK")]

# ── the maze ──────────────────────────────────────────────────────────────────

func _id(c: Vector2i) -> int:
	return c.y * COLS + c.x

func _inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS

func _join(c: Vector2i, d: int) -> void:
	_open[_id(c)][d] = true
	_open[_id(c + STEP[d])][(d + 2) % 4] = true

func _new_maze() -> void:
	_open = []
	for i in COLS * ROWS:
		_open.append([false, false, false, false])
	# carve: walk to a random unvisited neighbour, back up when stuck
	var been := {}
	var trail := [Vector2i(COLS / 2, ROWS / 2)]
	been[trail[0]] = true
	while not trail.is_empty():
		var c: Vector2i = trail[-1]
		var ways := range(4).filter(func(d): return _inside(c + STEP[d]) and not been.has(c + STEP[d]))
		if ways.is_empty():
			trail.pop_back()
			continue
		var d: int = ways.pick_random()
		_join(c, d)
		been[c + STEP[d]] = true
		trail.append(c + STEP[d])
	# open up every dead end, so it's easy to get around
	for i in _open.size():
		var c := Vector2i(i % COLS, i / COLS)
		if _open[i].count(true) == 1:
			var shut := range(4).filter(func(d): return not _open[i][d] and _inside(c + STEP[d]))
			if not shut.is_empty():
				_join(c, shut.pick_random())
	# a corner each; the 5th and 6th start in the middle of the long sides
	var right := COLS - 1
	var low := ROWS - 1
	var spots := [Vector2i(0, 0), Vector2i(right, low), Vector2i(right, 0), Vector2i(0, low),
		Vector2i(COLS / 2, 0), Vector2i(COLS / 2, low)].slice(0, maxi(lanes.size(), 1))
	spots.shuffle()
	for i in lanes.size():
		lanes[i].merge({"cell": spots[i], "to": spots[i], "k": 0.0, "dir": -1}, true)
	_new_star()

# The next star: a good walk for everybody, and about as far for each of them.
func _new_star() -> void:
	var best := Vector2i.ZERO
	var best_fair := -INF
	for tries in 24:
		var c := Vector2i(randi() % COLS, randi() % ROWS)
		var dist := _distances(c)
		var walks := lanes.map(func(l): return dist[_id(l["to"])])
		var fair: float = minf(walks.min(), COLS * 0.7) * 1.5 - (walks.max() - walks.min()) * 0.5 + randf() * 4.0
		if walks.min() >= 3 and fair > best_fair:
			best_fair = fair
			best = c
	_star = {"cell": best, "dist": _distances(best), "shine": 0.0, "t": 0.0}
	for lane in lanes:
		lane["seen"] = {}      # CPUs start looking all over again

# Steps from `c` to every cell.
func _distances(c: Vector2i) -> Array:
	var out: Array = []
	out.resize(COLS * ROWS)
	out.fill(999)
	out[_id(c)] = 0
	var todo := [c]
	while not todo.is_empty():
		var at: Vector2i = todo.pop_front()
		for d in 4:
			var to: Vector2i = at + STEP[d]
			if _open[_id(at)][d] and out[_id(to)] == 999:
				out[_id(to)] = out[_id(at)] + 1
				todo.append(to)
	return out

func _steps(c: Vector2i) -> int:
	return _star["dist"][_id(c)]

# ── playing ───────────────────────────────────────────────────────────────────

func _tick(delta: float) -> void:
	_star["t"] += delta
	_star["shine"] = clampf((_star["t"] - GLOW_AT) / 4.0, 0.0, 1.0)
	for lane in lanes:
		for k in ["stun", "immune", "rest", "swing"]:
			lane[k] = maxf(0.0, lane[k] - delta)
		if lane["stun"] > 0.0:
			continue
		if not lane["human"] and lane["rest"] <= 0.0 and randf() < delta * 5.0 and not _in_reach(lane).is_empty():
			_attack(lane)
		_walk(lane, delta)

# Who a punch would hit: right in front, within arm's reach, no wall between.
func _in_reach(lane: Dictionary) -> Array:
	var dist := _distances(lane["cell"])
	var ahead := Vector2(STEP[lane["look"]])
	return lanes.filter(func(l):
		if l == lane or l["immune"] > 0.0 or mini(dist[_id(l["cell"])], dist[_id(l["to"])]) > 1:
			return false
		var way := _pos(l) - _pos(lane)
		var to := Vector2(way.x, way.z) / CELL
		return to.dot(ahead) > -0.2 and to.dot(ahead) < 1.15 and absf(to.cross(ahead)) < 0.45)

func _attack(lane: Dictionary) -> void:
	if lane["rest"] > 0.0 or lane["stun"] > 0.0:
		return
	lane["rest"] = REST
	lane["swing"] = 0.35
	lane["punch"] = lane["look"]      # (it may turn while the glove is out)
	lane["arm"] = 0.6 if _open[_id(lane["cell"])][lane["look"]] or lane["to"] != lane["cell"] else 0.1
	Sfx.play("whoosh")
	for l in _in_reach(lane):
		l["stun"] = lane["power"] * l["tough"]
		l["immune"] = l["stun"] + SAFE
		l["hurt"] = 0.6
		stage.burst(_pos(l) + Vector3(0, 0.8, 0), Color("ffe23a"), 12, 6.0)
		stage.pop(l["n3"], "STUNNED!", Color("ffe23a"), 3.4, 0.9, 22)
		Sfx.play("hit")

func _walk(lane: Dictionary, delta: float) -> void:
	lane["tap"] = maxf(0.0, lane["tap"] - delta)
	var wish := _wish(lane) if lane["human"] else -1
	if wish >= 0:
		lane["look"] = wish
	if lane["to"] != lane["cell"]:
		# turning round halfway
		if wish >= 0 and wish == (lane["dir"] + 2) % 4:
			var back: Vector2i = lane["cell"]
			lane["cell"] = lane["to"]
			lane["to"] = back
			lane["k"] = 1.0 - lane["k"]
			lane["dir"] = wish
		lane["k"] += lane["speed"] * delta
		if lane["k"] < 1.0:
			return
		lane["cell"] = lane["to"]
		lane["seen"][lane["cell"]] = int(lane["seen"].get(lane["cell"], 0)) + 1
		if _star["cell"] == lane["cell"]:
			_find(lane)
		lane["k"] -= 1.0
	if not lane["human"]:
		wish = _cpu_way(lane)
	if wish < 0 or not _open[_id(lane["cell"])][wish]:
		lane["k"] = 0.0
		return
	lane["dir"] = wish
	lane["look"] = wish
	lane["to"] = lane["cell"] + STEP[wish]
	lane["tap"] = 0.0
	if wish % 2 == 1:
		lane["face_r"] = wish == 3

func _find(lane: Dictionary) -> void:
	lane["stars"] += 1
	result_value = maxf(result_value, lane["stars"])
	stage.pop(lane["n3"], "+1 ★", GOLD.lightened(0.3), 3.4, 1.0, 28)
	stage.burst(lane["n3"].position + Vector3(0, 1, 0), Color("ffe23a"), 14)
	Sfx.play("collect")
	if _star.get("n3"):
		_star["n3"].queue_free()
	_new_star()
	_star["n3"] = _star_node(stage, _at(Vector2(_star["cell"])))

# The way a human wants to go: the newest button they hold that isn't a wall,
# or one they just tapped, or towards the mouse.
func _wish(lane: Dictionary) -> int:
	var at: int = _id(lane["cell"])
	var moving: bool = lane["to"] != lane["cell"]
	var held := range(4).filter(func(d): return is_held(lane, KEYS[d]))
	if held.has(lane["last"]) and (moving or _open[at][lane["last"]]):
		return lane["last"]
	for d in held:
		if not moving and _open[at][d]:
			return d
	if lane["tap"] > 0.0:
		return lane["last"]
	if held.is_empty() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and get_viewport().gui_get_hovered_control() == self \
			and lanes.filter(func(l): return l["human"]).size() == 1:
		var to: Vector3 = stage.point_at(get_local_mouse_position()) - _pos(lane)
		var order := [3 if to.x > 0.0 else 1, 2 if to.z > 0.0 else 0]
		if absf(to.z) > absf(to.x):
			order.reverse()
		for d in order:
			if (moving or _open[at][d]) and absf(to.x if d % 2 else to.z) > 0.8:
				return d
	return -1

func _on_action(lane: Dictionary, action: String) -> void:
	if action == "attack":
		_attack(lane)
		return
	lane["last"] = KEYS.find(action)
	lane["tap"] = 0.3

func _gui_input(_ev: InputEvent) -> void:
	pass      # (the mouse is read in _wish)

# CPUs explore: somewhere new if they can, not straight back. They have a bit
# of a nose for stars, and go right to one they can see.
func _cpu_way(lane: Dictionary) -> int:
	var c: Vector2i = lane["cell"]
	var ways := range(4).filter(func(d): return _open[_id(c)][d])
	var near := _steps(c)
	var shining: bool = _star["shine"] > 0.5
	if near * CELL <= lane["light"] or (shining and randf() < 0.9) or randf() < lane["nose"]:
		for d in ways:
			if _steps(c + STEP[d]) < near:
				return d
	var best := -1
	var low := INF
	for d in ways:
		var cost: float = int(lane["seen"].get(c + STEP[d], 0)) * 2.0 + randf() + (1.5 if d == (lane["dir"] + 2) % 4 else 0.0)
		if cost < low:
			low = cost
			best = d
	return best

# ── 3D ────────────────────────────────────────────────────────────────────────
var _maze3: Node3D
var _dark: ShaderMaterial
var _dark_now := 1.0

func _at(c: Vector2) -> Vector3:
	return MID + Vector3((c.x - (COLS - 1) * 0.5) * CELL, 0, (c.y - (ROWS - 1) * 0.5) * CELL)

func _pos(lane: Dictionary) -> Vector3:
	return _at(Vector2(lane["cell"]).lerp(Vector2(lane["to"]), clampf(lane["k"], 0.0, 1.0)))

func _build_3d(s) -> void:
	_build_hall(s)
	var sh := Shader.new()
	sh.code = DARKNESS
	_dark = ShaderMaterial.new()
	_dark.shader = sh
	_dark.render_priority = 20      # over the maze and the spirits
	var q := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(COLS * CELL + 1.0, ROWS * CELL + 1.9)
	q.mesh = pm
	q.material_override = _dark
	q.position = MID + Vector3(0, 0.02, -0.45)
	s.world.add_child(q)
	for lane in lanes:
		add_spirit(s, lane, _pos(lane), 0.4 * _zoom, false, 2.7 * _zoom, 14)
		lane["fist3"] = _glove(s)
	_build_maze(s)

# The hall the maze stands in: dark flagstones, and a stone border with a gold
# line and a lantern on each corner. The border is drawn over the darkness.
func _build_hall(s) -> void:
	s.env.background_color = Color("120d26")
	for x in 14:
		for z in 9:
			s.patch(Vector2(4.1, 4.1), Color("221a45").lerp(Color("2d2359"), randf()), Vector3((x - 6.5) * 4.3, -0.1, (z - 4.6) * 4.3))
	var w := COLS * CELL * 0.5 + 0.25
	var h := ROWS * CELL * 0.5 + 0.25
	for layer in [[1.5, 1.0, Color("2a2056"), 0.5, 30], [1.5, 0.12, Color("5a4aa8"), 1.05, 31], [0.22, 0.12, GOLD, 1.12, 32]]:
		for side in [-1.0, 1.0]:
			for along in [true, false]:
				var sz := Vector3((w + 1.5) * 2.0, layer[1], layer[0]) if along else Vector3(layer[0], layer[1], h * 2.0)
				if layer[4] == 32:      # the gold line joins up at the corners
					sz = Vector3(w * 2.0 + 1.72, layer[1], layer[0]) if along else Vector3(layer[0], layer[1], h * 2.0 + 1.3)
				var at := Vector3(0, layer[3], side * (h + 0.75)) if along else Vector3(side * (w + 0.75), layer[3], 0)
				_over(s.box(sz, layer[2], MID + at, true), layer[4])
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var at := MID + Vector3(x * (w + 0.75), 0, z * (h + 0.75))
			_over(s.glow(4.0, Color("8a4a12"), at + Vector3(0, 1.2, 0)), 33)
			_over(s.box(Vector3(1.0, 0.9, 1.0), INK, at + Vector3(0, 1.6, 0), true), 34)
			_over(s.ball(0.62, Color("ffb838"), at + Vector3(0, 2.2, 0), true), 35)
			_over(s.ball(0.34, Color("fff0b8"), at + Vector3(0, 2.6, 0), true), 36)

func _over(m: MeshInstance3D, order: int) -> void:
	var mt: StandardMaterial3D = m.material_override
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.render_priority = order

func _glove(s) -> Node3D:
	var n := Node3D.new()
	n.scale = Vector3.ONE * _zoom
	s.world.add_child(n)
	s.ball(0.56, INK, Vector3(0, -0.1, 0), true, n)
	s.ball(0.46, Color("e5323c"), Vector3(0, 0.15, 0), true, n)
	s.ball(0.16, Color("ff9a9a"), Vector3(-0.15, 0.6, -0.1), true, n)
	n.visible = false
	return n

func _build_maze(s) -> void:
	_maze3 = Node3D.new()
	s.world.add_child(_maze3)
	var base := Color("46398a")       # purple stone
	var top := Color("9c8bef")
	var floor_a := Color("cfc2a8")
	s.patch(Vector2(COLS, ROWS) * CELL, floor_a, MID, 0, _maze3)
	for i in COLS * ROWS:
		if (i % COLS + i / COLS) % 2:
			s.patch(Vector2(CELL, CELL), floor_a.darkened(0.07), _at(Vector2(i % COLS, i / COLS)), 1, _maze3)
	# walls, each straight run in one piece
	for d in [0, 1]:                      # 0: along x, 1: along z
		var lines := ROWS if d == 0 else COLS
		var length := COLS if d == 0 else ROWS
		for line in lines + 1:
			var start := -1
			for k in length + 1:
				var c := Vector2i(k, line) if d == 0 else Vector2i(line, k)
				var shut: bool = k < length and (line == 0 or line == lines or not _open[_id(c)][d])
				if shut and start < 0:
					start = k
				elif not shut and start >= 0:
					var mid := (start + k) * 0.5 - 0.5
					var at := _at(Vector2(mid, line - 0.5) if d == 0 else Vector2(line - 0.5, mid))
					var span := (k - start) * CELL + WALL_W
					var sz := Vector3(span, WALL_H, WALL_W) if d == 0 else Vector3(WALL_W, WALL_H, span)
					s.box(sz, base, at + Vector3(0, WALL_H * 0.5, 0), true, _maze3)
					s.box(Vector3(sz.x, 0.1, sz.z), top, at + Vector3(0, WALL_H + 0.03 + d * 0.01, 0), true, _maze3)
					start = -1
	_star["n3"] = _star_node(s, _at(Vector2(_star["cell"])))

func _star_node(s, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.scale = Vector3.ONE * _zoom
	_maze3.add_child(n)
	s.glow(1.5, Color("b08a20"), Vector3(0, 0.05, 0), true, n)
	var spin := Node3D.new()
	spin.position.y = 0.9
	spin.rotation.x = 0.55             # leans back, towards the camera
	n.add_child(spin)
	for layer in [[1.25, INK, 0.0], [0.95, Color("ffd92e"), 0.06], [0.5, Color("fff6b0"), 0.12]]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 10:
			st.add_vertex(Vector3.ZERO)
			for j in [k, k + 1]:
				var r: float = layer[0] * (1.0 if j % 2 == 0 else 0.48)
				st.add_vertex(Vector3(sin(j * TAU / 10.0) * r, 0, -cos(j * TAU / 10.0) * r))
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		m.material_override = s.mat(layer[1], true)
		m.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.position.y = layer[2]
		spin.add_child(m)
	return n

func _update_3d(s, delta: float) -> void:
	# pitch dark while hunting; the lights come on at the end
	_dark_now = move_toward(_dark_now, 0.0 if ended else 1.0, delta * 1.6)
	_dark.set_shader_parameter("dark", _dark_now)
	var lights := PackedVector3Array()
	for lane in lanes:
		var n: Node3D = lane["n3"]
		var at := _pos(lane)
		n.position = at
		s.sprite_of(n).flip_h = lane["face_r"]
		s.set_height(n, absf(sin(t * 12.0)) * 0.25 if lane["to"] != lane["cell"] else 0.0)
		# a punch: the glove shoots out in front and the spirit leans into it
		var sw: float = sin(lane["swing"] / 0.35 * PI)
		var ahead := Vector3(STEP[lane["punch"]].x, 0, STEP[lane["punch"]].y)
		lane["fist3"].visible = lane["swing"] > 0.0
		lane["fist3"].position = s.toward(at + ahead * CELL * (0.25 + sw * lane["arm"]) + Vector3(0, 0.6, 0), 1.5)
		n.position += ahead * sw * 0.35 * _zoom
		s.squash(n, Vector2.ONE if lane["stun"] <= 0.0 else Vector2(1.15, 0.7))
		if lane["stun"] > 0.0:
			n.position.x += sin(t * 40.0) * 0.07
		lights.append(Vector3(at.x, at.z - 0.5 * _zoom, lane["light"] * (1.0 + sin(t * 9.0 + lane["idx"] * 2.0) * 0.015)))
	var p: Vector3 = _star["n3"].position
	lights.append(Vector3(p.x, p.z - 0.4, _star["shine"] * (1.7 + sin(t * 4.0) * 0.2) * _zoom))
	# (hidden until somebody's light reaches it: its tip would stick out at the edge)
	_star["n3"].visible = ended or _star["shine"] > 0.0 or lanes.any(func(l): return _pos(l).distance_to(p) < l["light"] + 1.2 * _zoom)
	_star["n3"].get_child(1).rotation.y = sin(t * 2.5) * 0.35
	while lights.size() < 12:
		lights.append(Vector3.ZERO)
	_dark.set_shader_parameter("lights", lights)

func _draw_hud(_c: Control) -> void:
	var msg := "THE STAR IS SHINING!" if _star["shine"] > 0.0 else "FIND THE STAR!"
	for lane in lanes:      # the attack button filling up again, under your spirit
		if lane["human"]:
			var ready: float = 1.0 - lane["rest"] / REST
			stage.meter(_c, stage.screen(_pos(lane)) + Vector2(0, 14), 40, 7, ready, Color("ff5a4a") if ready >= 1.0 else Color("8a8aa0"))
	_plate(msg, Vector2(size.x * 0.5, size.y - 22), 18, Color("ffe23a"), GOLD)
