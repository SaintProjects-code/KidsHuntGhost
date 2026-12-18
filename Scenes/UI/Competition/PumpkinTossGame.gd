extends CompGame
## 🎃 Pumpkin Toss — press when the power meter is full to throw your pumpkin.
## Each round the shortest throw loses a heart; two hearts each. The meter gets
## quicker every round. SPD + ATK = a slower, easier meter,
## DEF = a bigger PERFECT zone at the top, HP = weak throws fall less short.

const FLIGHT := 1.0          # seconds a pumpkin is in the air
const THROW_TIME := 6.0      # then it's thrown for you
const RESULT_TIME := 1.6
const M := 0.46              # world units per metre
const START_X := -15.0

var _round := 1
var _state := "throw"        # throw / result
var _state_t := 0.0
var _band := 4.5

func _init_game() -> void:
	record_key = "pumpkin_toss_2"
	action_name = "THROW!"
	how_to = "Throw when your power meter is FULL!\nThe shortest throw each round loses a heart."
	_band = minf(19.0 / lanes.size(), 6.0)
	for lane in lanes:
		var s: Dictionary = lane["spirit"]
		lane.merge({"power": 0.0, "dir": 1.0, "meter": 1.2 - (int(s.get("spd", 3)) + int(s.get("atk", 3))) * 0.03,
			"reach": 58.0, "dist": -1.0, "fly": -1.0, "best": 0.0,
			"perfect": 0.955 - int(s.get("def", 3)) * 0.008, "floor": 0.19 + int(s.get("hp_stat", 3)) * 0.02,
			"cpu_wait": 0.0, "cpu_aim": 0.9})
		lane["hearts"] = 2
	_new_round()

func _new_round() -> void:
	_state = "throw"
	_state_t = 0.0
	for lane in lanes:
		lane["dist"] = -1.0
		lane["fly"] = -1.0
		lane["power"] = randf() * 0.5
		lane["dir"] = 1.0
		lane["cpu_wait"] = randf_range(0.5, 2.2)
		lane["cpu_aim"] = randf_range(0.78, 1.0)

func score(lane: Dictionary) -> float:
	return lane["hearts"] * 1000.0 + lane["dist"]

func _tick(delta: float) -> void:
	_state_t += delta
	if _state == "result":
		if _state_t >= RESULT_TIME:
			_round += 1
			_new_round()
		return
	var pace := 1.0 + (_round - 1) * 0.12
	for lane in survivors():
		if lane["fly"] >= 0.0:
			var was: float = lane["fly"]
			lane["fly"] = minf(1.0, was + delta / FLIGHT)
			if was < 1.0 and lane["fly"] >= 1.0:
				_land(lane)
			continue
		lane["power"] += lane["dir"] * lane["meter"] * pace * delta
		if lane["power"] >= 1.0 or lane["power"] <= 0.0:
			lane["power"] = clampf(lane["power"], 0.0, 1.0)
			lane["dir"] *= -1.0
		lane["cpu_wait"] -= delta
		if _state_t > THROW_TIME or (not lane["human"] and lane["cpu_wait"] <= 0.0 and lane["dir"] > 0.0 and lane["power"] >= lane["cpu_aim"]):
			_throw(lane)
	var still := survivors()
	if still.all(func(l): return l["fly"] >= 1.0):
		_state = "result"
		_state_t = 0.0
		var short: float = still.map(func(l): return l["dist"]).min()
		for lane in still:
			if lane["dist"] <= short and (still.size() > 1 or short < 40.0):
				stage.pop(lane["n3"], "SHORTEST!", Color("ff6a6a"), 4.4, 1.4, 22)
				lose_heart(lane)
				break

func _throw(lane: Dictionary) -> void:
	if _state != "throw" or lane["fly"] >= 0.0:
		return
	# the top of the meter is the sweet spot; lower just flies shorter
	var pw: float = 1.0 if lane["power"] >= lane["perfect"] else lane["power"]
	lane["dist"] = lane["reach"] * lerpf(lane["floor"], 1.0, pow(pw, 1.4)) + randf() * 0.2
	if pw >= 1.0:
		stage.pop(lane["n3"], "PERFECT!", Color("ffd24d"), 4.4, 0.9, 22)
	lane["best"] = maxf(lane["best"], lane["dist"])
	lane["fly"] = 0.0
	result_value = maxf(result_value, lane["dist"])
	Sfx.play("whoosh", 0.8 + lane["dist"] / 120.0)

func _land(lane: Dictionary) -> void:
	var at := Vector3(START_X + lane["dist"] * M, 0.2, lane["z3"])
	stage.burst(at, Color("ff8a20"), 12, 5.0)
	stage.pop(at, "%.1f m" % lane["dist"], Color("ffd24d"), 1.6, 1.8, 22)
	lane["flag3"].position = Vector3(at.x, 0, at.z)
	lane["flag3"].visible = true
	Sfx.play("crash", 1.3, -8.0)

func _on_action(lane: Dictionary, _action: String) -> void:
	_throw(lane)

# ── 3D ────────────────────────────────────────────────────────────────────────
# A row each, thrown left to right, with the distance chalked on the field.
func _build_3d(s) -> void:
	s.ground(place)
	var n := lanes.size()
	var deep := n * _band
	var mid := 1.6
	# one clean field: a bold start line, then a soft mark every 20 m
	s.patch(Vector2(41, deep + 0.4), Color(0.12, 0.2, 0.14, 0.35), Vector3(1, 0, mid), 1)
	s.patch(Vector2(0.3, deep), Color(1, 1, 1, 0.95), Vector3(START_X, 0, mid), 3)
	for k in range(1, 4):
		var x := START_X + k * 20 * M
		s.patch(Vector2(0.12, deep), Color(1, 1, 1, 0.35), Vector3(x, 0, mid), 3)
		s.tag(Vector3(x, 0, mid - deep * 0.5 - 0.7), "%d m" % (k * 20), Color.WHITE, 0.0, 16)
	for i in n:
		var lane: Dictionary = lanes[i]
		var z: float = s.lane_x(i, n, _band) + mid
		lane["z3"] = z
		lane["area"] = Rect2(-24, z - _band * 0.5, 48, _band)
		# just a thin colour line down the edge of each row
		s.patch(Vector2(40, 0.12), Color(Color(lane["color"]).lightened(0.3), 0.6), Vector3(1, 0, z + _band * 0.5 - 0.1), 2)
		s.patch(Vector2(1.2, _band - 0.4), Color(lane["color"], 0.45), Vector3(START_X - 1.6, 0, z), 2)
		var sz := clampf(_band / 8.0, 0.4, 0.62)
		add_spirit(s, lane, Vector3(START_X - 1.6, 0, z + _band * 0.22), sz, true, 4.5 * sz, 14)
		lane["pk3"] = _pumpkin(s, clampf(_band / 5.5, 0.65, 1.0))
		var flag := Node3D.new()
		s.world.add_child(flag)
		s.box(Vector3(0.14, 2.2, 0.14), Color.WHITE, Vector3(0, 1.1, 0), true, flag)
		s.box(Vector3(1.1, 0.7, 0.08), lane["color"], Vector3(0.6, 1.85, 0), true, flag)
		for k in 5:
			s.ball(0.28, Color("ff8a20") if k % 2 else Color("ffb03a"), Vector3(randf_range(-0.8, 0.8), 0.15, randf_range(-0.5, 0.5)), true, flag)
		flag.visible = false
		lane["flag3"] = flag

func _pumpkin(s, size: float) -> Node3D:
	var n := Node3D.new()
	n.scale = Vector3.ONE * size
	s.world.add_child(n)
	var p: MeshInstance3D = s.ball(0.8, Color("ff8a20"), Vector3.ZERO, false, n)
	p.scale.y = 0.85
	for a in 4:
		var rib: MeshInstance3D = s.ball(0.5, Color("f2701a"), Vector3(cos(a * TAU / 4) * 0.38, 0, sin(a * TAU / 4) * 0.38), false, n)
		rib.scale.y = 1.3
	s.box(Vector3(0.2, 0.45, 0.2), Color("3f7a2a"), Vector3(0, 0.85, 0), false, n)
	return n

func _update_3d(s, delta: float) -> void:
	for lane in lanes:
		var pk: Node3D = lane["pk3"]
		var f: float = lane["fly"]
		pk.visible = alive(lane) and f < 1.0
		if f >= 0.0:
			pk.position = Vector3(START_X + lane["dist"] * M * f, 1.0 + sin(f * PI) * 5.0, lane["z3"])
			pk.rotation.z -= delta * 9.0
		else:
			pk.position = Vector3(START_X + 0.5, 1.1 + lane["power"] * 0.4, lane["z3"] + _band * 0.1)
			pk.rotation.z = 0.0
			lane["flag3"].visible = false
		s.set_height(lane["n3"], sin(clampf(f * 4.0, 0.0, 1.0) * PI) * 1.2 if f >= 0.0 else 0.0)

func _draw_hud(c: Control) -> void:
	for lane in survivors():
		if _state == "throw" and lane["fly"] < 0.0:
			var p: Vector2 = stage.screen(Vector3(START_X + 5.0, 0, lane["z3"]))
			var f: float = lane["power"]
			stage.meter(c, p - Vector2(0, 8), 130, 16, f, Color("35c8ff").lerp(Color("ffd24d"), f) if f < 0.85 else Color("3ddc62"))
	_plate("Round %d" % _round, Vector2(size.x * 0.5, size.y - 22), 17, Color.WHITE, Color("ff8a20"))
