extends CompGame
## 😱 Scare-Off — a scarecrow creeps up on each spirit. Under your spirit is a
## row of 4 buttons: press them in order to push it back; finish the row
## and a new one appears. A wrong
## button freezes you for a moment. It gets braver every second; if it reaches
## you, you're out.
## ATK = how hard each press pushes, DEF = how slowly it creeps,
## HP = how full your courage starts, SPD = a shorter freeze after a mistake.

const FULL := 100.0
const BUTTONS := ["action", "left", "middle", "right"]
const SHOWN := 4               # buttons in the row

func _init_game() -> void:
	record_key = "scare_off_2"
	uses = BUTTONS.duplicate()
	pad_names = {"action": "★"}
	how_to = "Press the buttons in your row, in order, to scare the scarecrow back!\nA wrong button freezes you — if it reaches you, you're out."
	for lane in lanes:
		var s: Dictionary = lane["spirit"]
		lane.merge({"guard": 58.0 + int(s.get("hp_stat", 3)) * 4.0, "power": 5.0 + int(s.get("atk", 3)) * 0.3,
			"creep": 1.1 - int(s.get("def", 3)) * 0.035, "pulse": 0.0, "seq": [], "at": 0, "lock": 0.0, "bad": 0.0,
			"freeze": 0.65 - int(s.get("spd", 3)) * 0.06,
			"rate": randf_range(3.8, 5.2), "sure": randf_range(0.88, 0.96), "next": randf_range(0.3, 0.6)})
		_new_row(lane)
		lane["hearts"] = 1

func status(lane: Dictionary) -> String:
	return "%d%%" % int(lane["guard"])

func score(lane: Dictionary) -> float:
	return lane["guard"]

func keys_text(lane: Dictionary) -> String:
	return "press the row:  " + " ".join(BUTTONS.map(func(a): return btn(lane, a)))

# A fresh row of buttons (no button twice in a row).
func _new_row(lane: Dictionary) -> void:
	var seq := []
	for k in SHOWN:
		seq.append(BUTTONS.filter(func(b): return seq.is_empty() or b != seq[-1]).pick_random())
	lane["seq"] = seq
	lane["at"] = 0

func _tick(delta: float) -> void:
	for lane in survivors():
		lane["pulse"] = maxf(0.0, lane["pulse"] - delta * 6.0)
		lane["lock"] = maxf(0.0, lane["lock"] - delta)
		lane["bad"] = maxf(0.0, lane["bad"] - delta * 3.0)
		lane["guard"] -= (13.0 + t * 0.85) * lane["creep"] * delta
		if not lane["human"]:
			lane["next"] -= delta
			if lane["next"] <= 0.0:
				lane["next"] = 1.0 / (lane["rate"] * randf_range(0.8, 1.2))
				var right: String = lane["seq"][lane["at"]]
				_on_action(lane, right if randf() < lane["sure"] else BUTTONS.filter(func(b): return b != right).pick_random())
		if lane["guard"] <= 0.0:
			lane["guard"] = 0.0
			stage.pop(lane["n3"], "GOTCHA!", Color("ff8a20"), 7.5, 1.3, 30)
			knock_out(lane)
	result_value = floorf(t)

func _push(lane: Dictionary) -> void:
	lane["guard"] = minf(FULL, lane["guard"] + lane["power"])
	lane["pulse"] = 1.0
	if lane["human"]:
		Sfx.play("pop", 0.7 + lane["guard"] / FULL * 0.8, -8.0)

func _on_action(lane: Dictionary, action: String) -> void:
	if lane["lock"] > 0.0 or not BUTTONS.has(action):
		return
	if action == lane["seq"][lane["at"]]:
		lane["at"] += 1
		_push(lane)
		if lane["at"] >= SHOWN:
			_new_row(lane)
	else:      # wrong one: frozen for a moment
		lane["lock"] = lane["freeze"]
		lane["bad"] = 1.0
		lane["hurt"] = 0.5
		stage.pop(lane["n3"], "OOPS!", Color("ff6a6a"), 4.6, 0.6, 20)
		if lane["human"]:
			Sfx.play("hit", 1.3, -6.0)

# ── 3D ────────────────────────────────────────────────────────────────────────
const NEAR := 3.6
const FAR := -7.5

func _build_3d(s) -> void:
	s.ground(place, 0.4)
	var gap := minf(40.0 / lanes.size(), 9.5)
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		var x: float = s.lane_x(i, lanes.size(), gap)
		lane["x3"] = x
		lane["area"] = Rect2(x - gap * 0.5, -16, gap, 30)
		var w := gap - 1.0
		# a pumpkin row: dirt, furrows and pumpkins down both sides
		s.patch(Vector2(w, 19), Color("6b4428"), Vector3(x, 0, -0.5))
		for k in 10:
			s.patch(Vector2(w - 0.8, 0.5), Color("573520"), Vector3(x, 0, -9.0 + k * 1.9), 1)
		for side in [-1.0, 1.0]:
			for k in 5:
				var at := Vector3(x + side * (w * 0.5 - 0.1), 0.35, -8.5 + k * 3.8 + side)
				var p: MeshInstance3D = s.ball(randf_range(0.45, 0.7), Color("ff8a20") if k % 2 else Color("f2701a"), at)
				p.scale.y = 0.8
				s.box(Vector3(0.14, 0.35, 0.14), Color("3f7a2a"), at + Vector3(0, 0.6, 0))
		s.patch(Vector2(w, 0.3), Color("e5323c"), Vector3(x, 0, NEAR + 0.6), 3)
		lane["aura3"] = s.glow(3.6, Color(lane["color"]).darkened(0.2), Vector3(x, 0.1, 6.5))
		add_spirit(s, lane, Vector3(x, 0, 6.5), clampf(gap / 9.5, 0.6, 0.9) * 0.8)
		lane["sc3"] = _scarecrow(s, Vector3(x, 0, FAR), clampf(gap / 9.0, 0.7, 1.0))

func _scarecrow(s, at: Vector3, size: float) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.scale = Vector3.ONE * size
	s.world.add_child(n)
	s.box(Vector3(0.28, 3.0, 0.28), Color("7a5430"), Vector3(0, 1.5, 0), false, n)
	s.box(Vector3(3.6, 0.26, 0.26), Color("7a5430"), Vector3(0, 2.7, 0), false, n)
	s.cone(1.1, 0.55, 2.0, Color("5a3f8c"), Vector3(0, 2.0, 0), n)          # ragged coat
	for side in [-1.0, 1.0]:
		s.box(Vector3(1.3, 0.7, 0.6), Color("5a3f8c"), Vector3(side * 1.0, 2.65, 0), false, n)
		s.box(Vector3(0.5, 0.5, 0.2), Color("e8c860"), Vector3(side * 1.85, 2.55, 0), false, n)   # straw hands
	var head: MeshInstance3D = s.ball(0.95, Color("ff8a20"), Vector3(0, 4.0, 0), true, n)
	head.scale.y = 0.85
	for e in [-0.36, 0.36]:
		s.box(Vector3(0.34, 0.3, 0.2), Color("ffe96a"), Vector3(e, 4.15, 0.86), true, n)
	s.box(Vector3(0.95, 0.2, 0.2), Color("ffe96a"), Vector3(0, 3.68, 0.86), true, n)
	s.cone(1.25, 1.25, 0.14, Color("2e2440"), Vector3(0, 4.75, 0), n)       # hat
	s.cone(0.75, 0.1, 1.5, Color("2e2440"), Vector3(0, 5.5, 0), n)
	s.cone(1.3, 1.3, 0.01, Color(0.04, 0.04, 0.1, 0.4), Vector3(0, 0.1, 0), n, true)
	return n

func _update_3d(s, delta: float) -> void:
	for lane in lanes:
		var f: float = lane["guard"] / FULL
		var n: Node3D = lane["n3"]
		var sc: Node3D = lane["sc3"]
		if alive(lane):
			var puff: float = 1.0 + lane["pulse"] * 0.22 + f * 0.25
			s.squash(n, Vector2(puff, puff))
			lane["aura3"].scale = Vector3.ONE * (0.7 + f * 0.5 + lane["pulse"] * 0.3)
			sc.position.z = lerpf(sc.position.z, lerpf(NEAR, FAR, f), minf(1.0, delta * 8.0))
			sc.position.x = lane["x3"] + sin(t * 30.0) * lane["pulse"] * 0.15
			sc.rotation.z = sin(t * 5.0 + lane["idx"]) * 0.08      # shuffling closer
			sc.position.y = absf(sin(t * 5.0 + lane["idx"])) * 0.2
		else:
			lane["aura3"].visible = false
			sc.rotation.y += delta * 5.0 if not ended else 0.0     # a victory spin

func _draw_hud(c: Control) -> void:
	for lane in survivors():
		var p: Vector2 = stage.screen(lane["n3"].position) + Vector2(0, 22)
		var f: float = lane["guard"] / FULL
		stage.meter(c, p, 96, 10, f, Color("3ddc62") if f > 0.5 else (Color("ffc22e") if f > 0.25 else Color("ff3b3b")))
		# the row of buttons: done ones fade, the current one has a yellow outline
		var w := 32.0
		var x := p.x - (w * SHOWN + 6.0 * (SHOWN - 1)) * 0.5
		for k in SHOWN:
			var r := Rect2(x, p.y + 14.0, w, w)
			var now: bool = k == lane["at"]
			var done: bool = k < lane["at"]
			var col := Color("3a3a52")
			if now:
				col = Color("ff5a5a") if lane["bad"] > 0.0 else (Color("6a6a80") if lane["lock"] > 0.0 else Color("4a4a6a"))
			c.draw_rect(r.grow(5.0 if now else 2.0), Color("ffd24d") if now else INK)
			if now:
				c.draw_rect(r.grow(2.0), INK)
			c.draw_rect(r, Color(col, 0.35) if done else col)
			var label := btn(lane, lane["seq"][k]) if lane["human"] else _pad_name(lane["seq"][k])
			var fs := 17 if label.length() <= 2 else 11
			stage.label(c, label, r.get_center() + Vector2(-stage.text_w(label, fs) * 0.5, fs * 0.36), Color(1, 1, 1, 0.3 if done else 1.0), fs, 0)
			x += w + 6.0
