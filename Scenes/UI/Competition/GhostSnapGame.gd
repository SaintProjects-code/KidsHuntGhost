extends CompGame
## 📸 Ghost Snap — a ghost flits round your patch, and your camera frame glides
## around too: press when they line up. Dead centre = PERFECT (3), inside =
## NICE (2), half in = BLURRY (1), a miss = nothing (and a longer wait). Most
## points after a minute wins. The ghost gets a little quicker as time goes on.
## After every photo the camera has to recharge (the bar under the frame).
## ATK + DEF = a bigger camera frame, SPD = the frame moves faster,
## DEF = the camera recharges faster.

const MISS_WAIT := 1.5          # × the recharge after a miss
const GHOST_R := 0.09           # ghost radius, as a fraction of the patch's height
const PERFECT := 0.32           # the PERFECT spot, as a part of the frame
const SHOTS := ["MISS!", "BLURRY", "NICE!", "PERFECT!"]
const SHOT_COLORS := [Color("ff6a6a"), Color("c8c8e0"), Color("7be0a0"), Color("ffd24d")]

var _patch := Vector2(18, 8)

func _init_game() -> void:
	record_key = "ghost_snap_points"
	action_name = "SNAP!"
	time_limit = 60.0
	how_to = "Your camera frame and the ghost both move —\nsnap when the ghost is inside the frame! Most points wins."
	var n := lanes.size()
	_patch = Vector2(13.0 if n > 4 or n == 3 else 17.5, 7.6 if n > 3 else 13.0)
	for lane in lanes:
		var s: Dictionary = lane["spirit"]
		var a := randf() * TAU
		var b := randf() * TAU
		lane.merge({
			"g": Vector2(randf_range(-0.6, 0.6), randf_range(-0.3, 0.3)),   # the ghost, in patch heights from the middle
			"v": Vector2(cos(a), sin(a)) * 1.25,
			"c": Vector2.ZERO,                                              # the camera frame's middle
			"cv": Vector2(cos(b), sin(b)) * (0.65 + int(s.get("spd", 3)) * 0.1),
			"frame": 0.13 + (int(s.get("atk", 3)) + int(s.get("def", 3))) * 0.014,   # half the frame's side
			"recharge": 1.55 - int(s.get("def", 3)) * 0.11,      # seconds after a photo
			"wobble": randf() * TAU, "points": 0, "cool": 0.8, "shots": 0, "flash": 0.0,
			"aim": randf_range(0.35, 0.7), "react": randf_range(0.08, 0.18), "wait": 0.0,
		})

func score(lane: Dictionary) -> float:
	return lane["points"]

func status(lane: Dictionary) -> String:
	return "%d pts" % lane["points"]

func finish() -> void:
	var best: int = lanes.map(func(l): return l["points"]).max()
	end_note = "%d points!" % best
	super.finish()

func name_tag(lane: Dictionary) -> String:
	var top: int = lanes.map(func(l): return l["points"]).max()
	return ("👑 " if top > 0 and lane["points"] == top else "") + super.name_tag(lane)

# Move `p` by `v` for `delta`, bouncing off a box of half-size `edge`.
static func _bounce(p: Vector2, v: Vector2, edge: Vector2, delta: float) -> Array:
	p += v * delta
	if absf(p.x) > edge.x:
		p.x = clampf(p.x, -edge.x, edge.x)
		v.x = -signf(p.x) * absf(v.x)
	if absf(p.y) > edge.y:
		p.y = clampf(p.y, -edge.y, edge.y)
		v.y = -signf(p.y) * absf(v.y)
	return [p, v]

func _tick(delta: float) -> void:
	var half := Vector2(_patch.x / _patch.y * 0.5, 0.5)
	var hurry := 1.0 + t * 0.008
	for lane in lanes:
		lane["cool"] = maxf(0.0, lane["cool"] - delta)
		lane["flash"] = maxf(0.0, lane["flash"] - delta * 3.5)
		lane["wobble"] += delta * 3.0
		# the ghost drifts with a little curve, the frame glides in straight lines
		var gv: Vector2 = lane["v"].rotated(sin(lane["wobble"] * 0.7) * delta * 1.6)
		var gm := _bounce(lane["g"], gv, half - Vector2(GHOST_R, GHOST_R), delta * hurry)
		lane["g"] = gm[0]
		lane["v"] = gm[1]
		var cm := _bounce(lane["c"], lane["cv"], half - Vector2(lane["frame"], lane["frame"]), delta)
		lane["c"] = cm[0]
		lane["cv"] = cm[1]
		if not lane["human"]:
			_cpu(lane, delta)
	result_value = lanes.map(func(l): return float(l["points"])).max()

# Ghost to frame middle in half-frames (0 = dead centre, 1 = the frame's edge).
func _offset(lane: Dictionary) -> float:
	var d: Vector2 = lane["g"] - lane["c"]
	return maxf(absf(d.x), absf(d.y)) / lane["frame"]

func _cpu(lane: Dictionary, delta: float) -> void:
	if lane["cool"] > 0.0:
		return
	if lane["wait"] > 0.0:
		lane["wait"] -= delta
		if lane["wait"] <= 0.0:
			_snap(lane)
	elif _offset(lane) < lane["aim"] or (_offset(lane) < 0.9 and randf() < delta * 1.5):
		lane["wait"] = lane["react"] * randf_range(0.6, 1.5)

func _on_action(lane: Dictionary, _action: String) -> void:
	if lane["cool"] <= 0.0:
		_snap(lane)

func _snap(lane: Dictionary) -> void:
	var off := _offset(lane)
	var pts := 0
	if off < PERFECT:
		pts = 3
	elif off < 1.0:
		pts = 2
	elif off < 1.0 + GHOST_R / lane["frame"]:
		pts = 1
	lane["points"] += pts
	lane["shots"] += 1
	lane["flash"] = 1.0
	lane["cool"] = lane["recharge"] * (1.0 if pts > 0 else MISS_WAIT)
	lane["cool_max"] = lane["cool"]
	lane["wait"] = 0.0
	stage.pop(lane["gh3"], SHOTS[pts] if pts == 0 else "%s +%d" % [SHOTS[pts], pts], SHOT_COLORS[pts], 2.4, 1.0, 26 if pts == 3 else 22)
	if pts > 0:      # caught: it darts off somewhere new
		lane["v"] = lane["v"].rotated(randf_range(-2.4, 2.4))
	Sfx.play("collect" if pts == 3 else "shutter")

# ── 3D ────────────────────────────────────────────────────────────────────────
# A patch of ground each, like little courts, with the camera frame on it.
func _build_3d(s) -> void:
	s.ground(place, 0.55)
	var n := lanes.size()
	var cols := n if n <= 3 else ceili(n / 2.0)
	var rows := 1 if n <= 3 else 2
	for i in n:
		var lane: Dictionary = lanes[i]
		var o := Vector3(s.lane_x(i % cols, cols, _patch.x + 1.4), 0, (i / cols - (rows - 1) * 0.5) * (_patch.y + 2.2) + 1.6)
		lane["o3"] = o
		lane["area"] = Rect2(o.x - _patch.x * 0.5, o.z - _patch.y * 0.5, _patch.x, _patch.y)
		s.patch(_patch, Color(Color(lane["color"]).darkened(0.62), 0.62), o)
		s.frame(_patch, Color(lane["color"]).lightened(0.2), o, 0.2)
		# the camera frame: four corners and the PERFECT spot, moving together
		var cam := Node3D.new()
		s.world.add_child(cam)
		lane["cam3"] = cam
		var f: float = lane["frame"] * _patch.y
		s.glow(f * 2.2, Color("2c2a50"), Vector3(0, 0.05, 0), true, cam)
		lane["bars3"] = []
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				lane["bars3"].append(s.patch(Vector2(f * 0.6, 0.28), Color.WHITE, Vector3(sx * f * 0.7, 0, sz * f), 4, cam))
				lane["bars3"].append(s.patch(Vector2(0.28, f * 0.6), Color.WHITE, Vector3(sx * f, 0, sz * f * 0.7), 4, cam))
		s.patch(Vector2(f, f) * 2.0 * PERFECT, Color(1.0, 0.82, 0.25, 0.4), Vector3.ZERO, 2, cam)
		var gh: Node3D = s.spirit(["Wispy", "Haunty", "Lullaboo"][i % 3], Color.WHITE, o, _patch.y / 17.0, false)
		s.center(gh)
		lane["gh3"] = gh
		lane["flash3"] = s.patch(_patch, Color(1, 1, 1, 0.0), o, 5)
		lane["flash3"].material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		add_spirit(s, lane, o + Vector3(-_patch.x * 0.5 + 1.7, 0, _patch.y * 0.5 - 1.1), 0.42, true, 2.9, 14)

func _update_3d(s, _delta: float) -> void:
	for lane in lanes:
		var g: Vector2 = lane["g"]
		var c: Vector2 = lane["c"]
		lane["gh3"].position = s.toward(lane["o3"] + Vector3(g.x, 0, g.y) * _patch.y)
		s.squash(lane["gh3"], Vector2.ONE * (1.0 + sin(lane["wobble"] * 2.0) * 0.06))
		s.sprite_of(lane["gh3"]).flip_h = lane["v"].x > 0.0
		lane["cam3"].position = lane["o3"] + Vector3(c.x, 0, c.y) * _patch.y
		var ready: bool = lane["cool"] <= 0.0
		var col := Color("6dffb8") if _offset(lane) < 1.0 else Color.WHITE
		for b in lane["bars3"]:
			b.material_override.albedo_color = col if ready else Color(0.55, 0.55, 0.62)
		lane["flash3"].material_override.albedo_color.a = lane["flash"] * 0.75

# The recharge bar under each camera frame.
func _draw_hud(c: Control) -> void:
	for lane in lanes:
		var p: Vector2 = stage.screen(lane["cam3"].position + Vector3(0, 0, lane["frame"] * _patch.y + 0.6))
		var f: float = 1.0 - lane["cool"] / maxf(0.01, lane.get("cool_max", 1.0))
		stage.meter(c, p, 64, 8, f, Color("6dffb8") if f >= 1.0 else Color("ffd24d"))
