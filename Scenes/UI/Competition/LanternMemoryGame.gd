extends CompGame
## 🏮 Lantern Memory — three lanterns flash a pattern; repeat it with LEFT /
## MIDDLE / RIGHT. One more flash every round, and quicker. A wrong press (or
## running out of time) costs a heart. HP 4+ = an extra heart, SPD = a little
## more time to answer, DEF = a small chance a wrong press is shrugged off.

const LAMPS := [Color("ff5a4a"), Color("ffd24d"), Color("4dc8ff")]

var _seq: Array = []
var _state := "show"         # show / input / pause
var _state_t := 0.0

func _init_game() -> void:
	record_key = "lantern_memory"
	uses = DIRS.duplicate()
	how_to = "Watch the lanterns, then repeat the pattern.\nA mistake costs a heart — and it gets longer!"
	_seq = [randi() % 3, randi() % 3]
	for lane in lanes:
		var s: Dictionary = lane["spirit"]
		lane["hearts"] = 3 if int(s.get("hp_stat", 2)) >= 4 else 2
		lane.merge({"pos": 0, "done": false, "best": 0, "flash": -1, "flash_t": 0.0, "cpu_t": 0.0,
			"sharp": 0.955 + int(s.get("spd", 2)) * 0.005,
			"time": 0.91 + int(s.get("spd", 3)) * 0.03, "shrug": int(s.get("def", 3)) * 0.05})
	_start_show()

func _flash_time() -> float:
	return maxf(0.3, 0.62 - _seq.size() * 0.025)

func _input_time() -> float:
	return 2.2 + _seq.size() * 0.75

func score(lane: Dictionary) -> float:
	return lane["best"] * 100.0 + lane["hearts"] * 10.0 + lane["pos"] * 0.1

func _start_show() -> void:
	_seq.append(randi() % 3)
	_state = "show"
	_state_t = -0.5      # a breath before the first flash

func _tick(delta: float) -> void:
	_state_t += delta
	for lane in lanes:
		lane["flash_t"] = maxf(0.0, lane["flash_t"] - delta)
	match _state:
		"show":
			if _state_t >= _seq.size() * _flash_time() + 0.2:
				_state = "input"
				_state_t = 0.0
				for lane in lanes:
					lane["pos"] = 0
					lane["done"] = false
					lane["cpu_t"] = randf_range(0.3, 0.7)
				Sfx.play("go", 1.0, -6.0)
		"input":
			for lane in survivors():
				if lane["human"] or lane["done"]:
					continue
				lane["cpu_t"] -= delta
				if lane["cpu_t"] <= 0.0:
					lane["cpu_t"] = randf_range(0.25, 0.5)
					var right: int = _seq[lane["pos"]]
					# longer patterns are harder to hold on to
					var sure: float = lane["sharp"] - maxf(0.0, _seq.size() - 4) * 0.007
					_press(lane, right if randf() < sure else (right + 1 + randi() % 2) % 3)
			for lane in survivors():
				if not lane["done"] and _state_t > _input_time() * lane["time"]:
					_miss(lane, "TOO SLOW!")
			if survivors().all(func(l): return l["done"]):
				_state = "pause"
				_state_t = 0.0
		"pause":
			if _state_t >= 1.0:
				_start_show()
	result_value = lanes.map(func(l): return float(l["best"])).max()

func _press(lane: Dictionary, k: int) -> void:
	if _state != "input" or lane["done"]:
		return
	lane["flash"] = k
	lane["flash_t"] = 0.28
	if _seq[lane["pos"]] != k:
		if randf() < lane["shrug"]:      # (DEF: shrugged off, try again)
			stage.pop(lane["n3"], "CLOSE ONE!", Color("c8c8e0"), 7.4, 0.9, 20)
			return
		_miss(lane, "WRONG!")
		return
	lane["pos"] += 1
	if lane["human"]:
		Sfx.play("pop", 0.8 + k * 0.2, -4.0)
	if lane["pos"] >= _seq.size():
		lane["done"] = true
		lane["best"] = _seq.size()
		stage.pop(lane["n3"], "GOT IT!", Color("7be0a0"), 6.0, 1.0, 22)

func _miss(lane: Dictionary, why: String) -> void:
	lane["done"] = true
	stage.pop(lane["n3"], why, Color("ff6a6a"), 7.4, 1.1, 22)
	lose_heart(lane)

func _on_action(lane: Dictionary, action: String) -> void:
	var k := DIRS.find(action)
	if k >= 0:
		_press(lane, k)

# Which lantern the pattern lights right now (-1 = none).
func _showing() -> int:
	if _state != "show" or not running or _state_t < 0.0:
		return -1
	var k := int(_state_t / _flash_time())
	if k >= _seq.size() or fmod(_state_t, _flash_time()) > _flash_time() * 0.72:
		return -1
	return _seq[k]

# ── 3D ────────────────────────────────────────────────────────────────────────
var _last_show := -1

func _build_3d(s) -> void:
	s.ground(place, 0.85)
	s.aim(s.LOW_FROM, s.LOW_AT)
	var gap := minf(35.0 / lanes.size(), 10.5)
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		var cx: float = s.lane_x(i, lanes.size(), gap)
		var w := gap - 0.9
		lane["cx3"] = cx
		lane["step3"] = w / 3.2
		lane["area"] = Rect2(cx - gap * 0.5, -16, gap, 30)
		s.patch(Vector2(w, 15), Color(Color(lane["color"]).darkened(0.68), 0.66), Vector3(cx, 0, 1))
		s.frame(Vector2(w, 15), Color(lane["color"]).lightened(0.15), Vector3(cx, 0, 1))
		lane["lamps3"] = []
		for k in 3:
			var at := Vector3(cx + (k - 1) * lane["step3"], 0, -3.5)
			lane["lamps3"].append(_lantern(s, at, LAMPS[k], clampf(gap / 9.0, 0.6, 1.0)))
			s.patch(Vector2(lane["step3"] * 0.8, 2.2), Color(LAMPS[k], 0.3), Vector3(at.x, 0, 4.5), 1)
		add_spirit(s, lane, Vector3(cx, 0, 4.8), clampf(gap / 9.5, 0.5, 0.8) * 0.8)

func _lantern(s, at: Vector3, col: Color, size: float) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	n.scale = Vector3.ONE * size
	s.world.add_child(n)
	s.box(Vector3(0.22, 4.4, 0.22), Color("6a5138"), Vector3(0, 2.2, -0.4), false, n)
	s.box(Vector3(0.22, 0.22, 1.2), Color("6a5138"), Vector3(0, 4.3, 0), false, n)
	var pool: MeshInstance3D = s.glow(4.2, col, Vector3(0, 0.12, 1.0), true, n)
	var halo: MeshInstance3D = s.glow(2.6, col, Vector3(0, 3.1, 0.7), false, n)
	var body: MeshInstance3D = s.ball(0.95, col.darkened(0.72), Vector3(0, 3.1, 0.4), true, n)
	body.scale.y = 1.15
	for y in [2.1, 4.1]:
		s.cone(0.5, 0.5, 0.22, INK, Vector3(0, y, 0.4), n, true)
	return {"pool": pool, "halo": halo, "body": body, "col": col}

func _update_3d(s, delta: float) -> void:
	var shown := _showing()
	if shown != _last_show:
		_last_show = shown
		if shown >= 0:
			Sfx.play("pop", 0.8 + shown * 0.2, -4.0)
	for lane in lanes:
		for k in 3:
			var l: Dictionary = lane["lamps3"][k]
			var on: bool = alive(lane) and (shown == k or (lane["flash"] == k and lane["flash_t"] > 0.0))
			l["pool"].visible = on
			l["halo"].visible = on
			l["body"].material_override.albedo_color = l["col"].lightened(0.45) if on else l["col"].darkened(0.72)
			l["body"].scale = Vector3(1, 1.15, 1) * (1.12 if on else 1.0)
		var n: Node3D = lane["n3"]
		var tx: float = lane["cx3"]
		if lane["flash"] >= 0 and _state == "input" and lane["pos"] > 0:
			tx += (lane["flash"] - 1) * lane["step3"]
		n.position.x = lerpf(n.position.x, tx, minf(1.0, delta * 12.0))
		s.set_height(n, lane["flash_t"] * 4.0)

func _draw_hud(c: Control) -> void:
	var msg: String = {"show": "WATCH…", "input": "YOUR TURN!", "pause": "NEXT: %d LANTERNS" % (_seq.size() + 1)}[_state]
	_plate(msg, Vector2(size.x * 0.5, size.y - 26), 20, Color("ffe23a") if _state == "input" else Color.WHITE, Color("ffd24d"))
	if _state == "input":
		stage.meter(c, Vector2(size.x * 0.5, size.y - 60), 190, 8, 1.0 - _state_t / _input_time(), Color("ffd24d"))
	# how far each player has got through the pattern
	if _state != "show":
		for lane in survivors():
			var p: Vector2 = stage.screen(Vector3(lane["cx3"], 0, 7.4))
			for k in _seq.size():
				c.draw_circle(p + Vector2((k - (_seq.size() - 1) * 0.5) * 13.0, 0), 5.5, INK)
				c.draw_circle(p + Vector2((k - (_seq.size() - 1) * 0.5) * 13.0, 0), 4.0, Color("7be0a0") if k < lane["pos"] else Color("4a4b60"))
