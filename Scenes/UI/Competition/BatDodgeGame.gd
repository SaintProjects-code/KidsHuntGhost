extends CompGame
## 🦇 Bat Dodge — bats swoop down your track in three lanes; hop LEFT / MIDDLE /
## RIGHT out of the way. A hit costs a heart. Bats come faster and in pairs.
## SPD = your bats fly a little slower, DEF = longer safe time after a hit,
## HP 5+ = an extra heart, ATK = a small chance to swat a bat away.

const HIT_FROM := 0.90      # a bat's y (0 far … 1 the spirit) where it can hit
const HIT_TO := 1.0
const FAR := -15.0
const NEAR := 6.5

var _gap := 8.0

func _init_game() -> void:
	record_key = "bat_dodge_2"
	uses = DIRS.duplicate()
	how_to = "Hop out of the way of the bats!\nA hit costs a heart."
	for lane in lanes:
		var s: Dictionary = lane["spirit"]
		lane.merge({"pos": 1, "bats": [], "spawn": randf_range(0.5, 0.9), "safe": 0.0, "next_col": 1,
			"skill": 0.80 + int(s.get("spd", 3)) * 0.025,
			"slow": 1.06 - int(s.get("spd", 3)) * 0.02,           # × how fast your bats fly
			"safe_time": 0.6 + int(s.get("def", 3)) * 0.08,
			"swat": int(s.get("atk", 3)) * 0.04})
		if int(s.get("hp_stat", 3)) >= 5:
			lane["hearts"] = 4
			lane["max_hearts"] = 4

func _bat_speed() -> float:
	return minf(1.7, 0.5 + t * 0.022)   # track lengths per second

func score(lane: Dictionary) -> float:
	return lane["hearts"]

func _tick(delta: float) -> void:
	for lane in lanes:
		if not alive(lane):
			continue
		lane["safe"] = maxf(0.0, lane["safe"] - delta)
		lane["spawn"] -= delta
		if lane["spawn"] <= 0.0:
			lane["spawn"] = maxf(0.42, 1.05 - t * 0.014) * randf_range(0.85, 1.15)
			var cols := [0, 1, 2]
			cols.shuffle()
			# pairs turn up after a while; one lane is always left open
			for k in (2 if randf() < clampf((t - 8.0) * 0.02, 0.0, 0.7) else 1):
				lane["bats"].append({"col": cols[k], "y": 0.0, "seen": false})
		for bat in lane["bats"]:
			bat["y"] += _bat_speed() * lane["slow"] * delta
			if not lane["human"] and not bat["seen"] and bat["y"] > 0.6 and bat["col"] == lane["pos"]:
				bat["seen"] = true
				if randf() < lane["skill"] - t * 0.005:
					lane["pos"] = _free_col(lane)
		for bat in lane["bats"].duplicate():
			if bat["y"] >= HIT_FROM and bat["y"] < HIT_TO and bat["col"] == lane["pos"] and lane["safe"] <= 0.0:
				lane["bats"].erase(bat)
				if randf() < lane["swat"]:
					stage.pop(lane["n3"], "SWAT!", Color("ffd24d"), 3.4, 0.9, 22)
					continue
				lane["safe"] = lane["safe_time"]
				lose_heart(lane)
				if not alive(lane):
					lane["bats"].clear()
					break
			elif bat["y"] >= 1.25:
				lane["bats"].erase(bat)
	result_value = t

# The CPU hops to the lane with the most room.
func _free_col(lane: Dictionary) -> int:
	var best: int = lane["pos"]
	var room := -1.0
	for c in 3:
		var near := 1.0
		for bat in lane["bats"]:
			if bat["col"] == c and bat["y"] < HIT_TO:
				near = minf(near, HIT_TO - bat["y"])
		near += randf() * 0.05
		if near > room:
			room = near
			best = c
	return best

func _on_action(lane: Dictionary, action: String) -> void:
	var k := DIRS.find(action)
	if k >= 0 and k != lane["pos"]:
		lane["pos"] = k
		Sfx.play("jump", 1.2, -8.0)

# ── 3D ────────────────────────────────────────────────────────────────────────
func _build_3d(s) -> void:
	s.ground(place, 0.3)
	_gap = minf(40.0 / lanes.size(), 9.5)
	var w := _gap - 1.0
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		var cx: float = s.lane_x(i, lanes.size(), _gap)
		lane["cx3"] = cx
		lane["sub3"] = w / 3.0
		lane["area"] = Rect2(cx - _gap * 0.5, -16, _gap, 30)
		# a plain dark road that starts below the trees (the bats fly in over them),
		# dashed lines between its three lanes and a thin edge in your colour
		var top := -9.0
		var bottom := NEAR + 2.4
		var long := bottom - top
		var mid := Vector3(cx, 0, (top + bottom) * 0.5)
		s.patch(Vector2(w, long), Color(0.15, 0.14, 0.22, 0.6), mid)
		for side in [-1.0, 1.0]:
			s.patch(Vector2(0.14, long), Color(Color(lane["color"]).lightened(0.25), 0.8), mid + Vector3(side * (w * 0.5 - 0.07), 0, 0), 2)
		for lx in [-0.5, 0.5]:
			var z := top + 0.6
			while z < bottom - 0.6:
				s.patch(Vector2(0.1, 0.8), Color(1, 1, 1, 0.35), Vector3(cx + lx * w / 3.0, 0, z), 2)
				z += 1.7
		for k in 3:
			lane["pad3_%d" % k] = s.patch(Vector2(w / 3.0 - 0.3, 2.4), Color(lane["color"], 0.3), Vector3(cx + (k - 1) * w / 3.0, 0, NEAR), 1)
		add_spirit(s, lane, Vector3(cx, 0, NEAR), clampf(_gap / 9.5, 0.55, 0.8) * 0.85, false)
		lane["bat3"] = []

func _bat_node(s) -> Node3D:
	var b := Node3D.new()
	s.world.add_child(b)
	var body := Color("3a2056")
	s.ball(0.5, body, Vector3.ZERO, false, b)
	for side in [-1, 1]:
		var wing := Node3D.new()
		b.add_child(wing)
		s.box(Vector3(1.0, 0.1, 0.75), Color("6a3a96"), Vector3(side * 0.75, 0, 0), false, wing)
		s.box(Vector3(0.5, 0.1, 0.45), Color("55307c"), Vector3(side * 1.4, 0, -0.1), false, wing)
	for side in [-1, 1]:
		s.ball(0.12, Color("ff4a4a"), Vector3(side * 0.2, 0.28, 0.38), true, b)
		s.cone(0.16, 0.02, 0.4, body, Vector3(side * 0.24, 0.55, 0), b)
	s.cone(0.8, 0.8, 0.01, Color(0.05, 0.05, 0.12, 0.4), Vector3(0, -1.35, 0), b, true)
	b.scale = Vector3.ONE * clampf(_gap / 8.0, 0.7, 1.15)
	return b

func _update_3d(s, delta: float) -> void:
	for lane in lanes:
		var pairs: Array = lane["bat3"]
		for bat in lane["bats"]:
			if not bat.has("n3"):
				bat["n3"] = _bat_node(s)
				pairs.append([bat, bat["n3"]])
		for pr in pairs.duplicate():
			if not lane["bats"].has(pr[0]):
				pr[1].queue_free()
				pairs.erase(pr)
				continue
			var b: Node3D = pr[1]
			b.position = Vector3(lane["cx3"] + (pr[0]["col"] - 1) * lane["sub3"], 1.5, lerpf(FAR, NEAR, pr[0]["y"] / 0.95))
			b.get_child(1).rotation.z = sin(t * 20.0 + pr[0]["col"]) * 0.7
			b.get_child(2).rotation.z = -sin(t * 20.0 + pr[0]["col"]) * 0.7
		var n: Node3D = lane["n3"]
		var tx: float = lane["cx3"] + (lane["pos"] - 1) * lane["sub3"]
		n.position.x = lerpf(n.position.x, tx, minf(1.0, delta * 16.0))
		s.set_height(n, minf(1.2, absf(tx - n.position.x)) + absf(sin(t * 7.0 + lane["idx"])) * 0.2)
		for k in 3:
			lane["pad3_%d" % k].visible = alive(lane) and k == lane["pos"]
