extends CompGame
## 🏃 Haunted Relay — the three spirits you picked run a relay, one lap each. Each runner's SPD is how fast it goes. At every
## baton pass, press when the shrinking ring meets your next runner: a good
## pass gives the new runner a boost, a bad one (too early, or never) makes it
## stumble off slowly. First team over the line wins.
## ATK (of the runner with the baton) = a bigger ring that closes in slower.

const LAPS := 3.0
const LEGS := 3
const LEG := LAPS / LEGS              # laps each runner runs (one)
const NEXT_AT := 0.55                 # "NEXT" shows over the waiting runner from here…
const ZONE := 0.82                    # …the pass ring from here…
const SWEET := 0.97                   # …and it's right on here
const WINDOW := 0.07                  # how far off the sweet spot still counts
const STRAIGHT := 15.0
const OUTER := 8.6
const MID := Vector3(0, 0, 1.4)

var _lw := 1.0                        # lane width
var _first_t := -1.0                  # when the first team finished

func _init_game() -> void:
	record_key = "haunted_relay"
	record_lower_better = true
	action_name = "PASS!"
	how_to = "Your 3 spirits run a relay, one lap each. Faster SPD = faster runner!\nWhen it says PRESS, press for a boost at the baton pass."
	_lw = minf(2.1, 7.2 / lanes.size())
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		lane.merge({"team": _team_of(lane), "leg": 0, "u": 0.0, "boost": 0.0, "stumble": 0.0,
			"pressed": false, "early": false, "done_t": -1.0, "radius": OUTER - (i + 0.5) * _lw,
			"cpu_at": _cpu_aim(), "q": 0.0})

# The three they picked, in that order (round again if they have fewer).
func _team_of(lane: Dictionary) -> Array:
	var team: Array = []
	for sp in lane.get("runners", [lane["spirit"]]):
		if not team.has(sp) and team.size() < LEGS:
			team.append(sp)
	if team.is_empty():
		team.append(lane["spirit"])
	var k := 0
	while team.size() < LEGS:
		team.append(team[k])
		k += 1
	return team

func _cpu_aim() -> float:
	return SWEET + randf_range(-0.06, 0.03) if randf() > 0.06 else randf_range(0.7, 0.8)

# Laps a second for this runner.
func _speed(lane: Dictionary) -> float:
	var spd := int(lane["team"][lane["leg"]].get("spd", 3))
	var v: float = 0.1 * (0.88 + spd * 0.04)
	var start: float = 1.0 - lane["stumble"] * 0.6
	return v * (1.0 + lane["boost"]) * start

# The pass timing for the runner with the baton: higher ATK = a bigger target
# and a ring that starts sooner, so it closes in slower.
func _atk(lane: Dictionary) -> int:
	return int(lane["team"][lane["leg"]].get("atk", 3))

func _window(lane: Dictionary) -> float:
	return WINDOW * (0.8 + _atk(lane) * 0.08)

func _zone(lane: Dictionary) -> float:
	return SWEET - (SWEET - ZONE) * (0.85 + _atk(lane) * 0.1)

func _leg_part(lane: Dictionary) -> float:
	return (lane["u"] - lane["leg"] * LEG) / LEG

func score(lane: Dictionary) -> float:
	return 10000.0 - lane["done_t"] if lane["done_t"] >= 0.0 else lane["u"] * 100.0

func ranks() -> Array:
	var sorted := lanes.duplicate()
	sorted.sort_custom(func(a, b): return score(a) > score(b))
	return sorted.map(func(l): return l["idx"])

func status(lane: Dictionary) -> String:
	if lane["done_t"] >= 0.0:
		return "🏁 %s" % ORDINAL[ranks().find(lane["idx"])]
	return "Lap %d/3" % mini(3, int(lane["u"]) + 1)

func finish() -> void:
	var done := lanes.filter(func(l): return l["done_t"] >= 0.0)
	if not done.is_empty():
		var best: float = done.map(func(l): return l["done_t"]).min()
		end_note = "%.1f seconds!" % best
		result_value = best
	super.finish()

func _tick(delta: float) -> void:
	for lane in lanes:
		if lane["done_t"] >= 0.0:
			continue
		lane["boost"] = maxf(0.0, lane["boost"] - delta * 0.18)
		lane["stumble"] = maxf(0.0, lane["stumble"] - delta * 1.1)
		lane["u"] += _speed(lane) * delta
		var part := _leg_part(lane)
		if not lane["human"] and not lane["pressed"] and lane["leg"] < LEGS - 1 and part >= lane["cpu_at"]:
			_press(lane)
		if part >= 1.0:
			if lane["leg"] >= LEGS - 1:
				lane["u"] = LAPS
				lane["done_t"] = t
				if _first_t < 0.0:
					_first_t = t
				stage.pop(lane["n3"], "FINISH!", GOLD.lightened(0.3), 3.2, 1.4, 26)
				Sfx.play("collect")
			else:
				_pass(lane)
	if _first_t >= 0.0 and (t - _first_t > 4.0 or lanes.all(func(l): return l["done_t"] >= 0.0)):
		finish()

func _press(lane: Dictionary) -> void:
	if lane["pressed"] or lane["leg"] >= LEGS - 1 or lane["done_t"] >= 0.0:
		return
	var part := _leg_part(lane)
	if part < _zone(lane) - 0.15:
		return      # (nowhere near a pass yet)
	lane["pressed"] = true
	if part < SWEET - _window(lane):
		lane["early"] = true
		lane["q"] = 0.0
		stage.pop(lane["n3"], "TOO EARLY!", Color("ff6a6a"), 3.2, 1.0, 22)
	else:
		lane["q"] = clampf(1.0 - absf(part - SWEET) / _window(lane), 0.0, 1.0)

# The baton goes to the next runner: off with a boost, or a stumble.
func _pass(lane: Dictionary) -> void:
	var q: float = lane["q"] if lane["pressed"] and not lane["early"] else -1.0
	lane["leg"] += 1
	lane["u"] = lane["leg"] * LEG
	lane["pressed"] = false
	lane["early"] = false
	lane["q"] = 0.0
	lane["cpu_at"] = _cpu_aim()
	if q < 0.0:
		lane["stumble"] = 1.0
		lane["boost"] = 0.0
		stage.pop(lane["n3"], "FUMBLE!", Color("ff6a6a"), 3.2, 1.0, 22)
	elif q > 0.75:
		lane["boost"] = 0.45
		stage.pop(lane["n3"], "PERFECT PASS!", Color("ffd24d"), 3.2, 1.0, 24)
		Sfx.play("collect", 1.2, -6.0)
	else:
		lane["boost"] = 0.15 + q * 0.3
		stage.pop(lane["n3"], "GOOD PASS", Color("7be0a0"), 3.2, 1.0, 22)

func _on_action(lane: Dictionary, _action: String) -> void:
	_press(lane)

# ── the track: a stadium oval, lanes from the outside in ─────────────────────

# A point on the oval `r` from its middle line, `u` laps from the start line
# (the middle of the near straight). World x/z.
func _pt(u: float, r: float) -> Vector2:
	var per := 2.0 * STRAIGHT + TAU * r
	var s := fposmod(u * per + STRAIGHT * 0.5, per)
	var half := STRAIGHT * 0.5
	if s < STRAIGHT:
		return Vector2(-half + s, r)
	s -= STRAIGHT
	if s < PI * r:
		var a := s / r
		return Vector2(half + r * sin(a), r * cos(a))
	s -= PI * r
	if s < STRAIGHT:
		return Vector2(half - s, -r)
	var b := (s - STRAIGHT) / r
	return Vector2(-half - r * sin(b), -r * cos(b))

func _at(u: float, r: float, y := 0.0) -> Vector3:
	var p := _pt(u, r)
	return MID + Vector3(p.x, y, p.y)

# A flat band round the whole oval, from radius r0 to r1.
func _band(s, r0: float, r1: float, col: Color, y: float, prio: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 160
	for k in n:
		var u0 := float(k) / n
		var u1 := float(k + 1) / n
		var a := _at(u0, r0, y)
		var b := _at(u0, r1, y)
		var c := _at(u1, r0, y)
		var d := _at(u1, r1, y)
		for v in [a, b, c, b, d, c]:
			st.add_vertex(v)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	var mt: StandardMaterial3D = s.mat(col, true)
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	mt.render_priority = prio
	m.material_override = mt
	s.world.add_child(m)

# A short mark across one lane at `u` (start line, pass zones).
func _mark(s, u: float, r: float, col: Color, w := 0.35) -> void:
	var a := _at(u, r - _lw * 0.5, 0.09)
	var b := _at(u, r + _lw * 0.5, 0.09)
	var m: MeshInstance3D = s.box(Vector3(w, 0.02, a.distance_to(b)), col, (a + b) * 0.5, true)
	m.basis = Basis.looking_at((b - a).normalized(), Vector3.UP)
	m.material_override.render_priority = 3

func _build_3d(s) -> void:
	s.ground(place, 0.3)
	var n := lanes.size()
	var inner := OUTER - n * _lw
	_band(s, inner - 0.5, OUTER + 0.5, Color("8a3a2c"), 0.03, 0)      # the track
	for i in n:
		var r: float = lanes[i]["radius"]
		_band(s, r - _lw * 0.5 + 0.05, r + _lw * 0.5 - 0.05, Color("c0563f") if i % 2 == 0 else Color("b24e39"), 0.05, 1)
	for i in n + 1:
		var r := OUTER - i * _lw
		_band(s, r - 0.05, r + 0.05, Color(1, 1, 1, 0.9), 0.07, 2)
	for lane in lanes:
		var r: float = lane["radius"]
		_mark(s, 0.0, r, Color.WHITE)
	# the runners: the one with the baton, and the one waiting at the next pass
	for lane in lanes:
		add_spirit(s, lane, _at(0.0, lane["radius"]), 0.55, true, 3.2, 15)
		s.sprite_of(lane["n3"]).visible = false      # (just carries the name tag)
		lane["n3"].get_node("Shadow").visible = false
		var team: Array = []
		for sp in lane["team"]:
			team.append(s.spirit(String(sp.get("name", "")), lane["color"], _at(0.0, lane["radius"]), 0.55, true))
		lane["run3"] = team
		lane["baton3"] = s.box(Vector3(0.18, 0.5, 0.18), Color("ffd24d"), Vector3.ZERO, true)

func _update_3d(s, _delta: float) -> void:
	for lane in lanes:
		var r: float = lane["radius"]
		var leg: int = lane["leg"]
		var u: float = lane["u"]
		for k in LEGS:
			var n: Node3D = lane["run3"][k]
			if k == leg:
				n.visible = true
				var here := _at(u, r)
				var ahead := _at(u + 0.004, r)
				n.position = here
				s.sprite_of(n).flip_h = s.screen(ahead).x > s.screen(here).x
				var moving: bool = lane["done_t"] < 0.0
				s.set_height(n, absf(sin(t * 14.0)) * 0.3 if moving else 0.0)
				s.squash(n, Vector2(1.1, 0.85) if lane["stumble"] > 0.3 else Vector2.ONE)
				lane["n3"].position = here
				lane["baton3"].position = here + Vector3(0.35, 0.9, 0)
				lane["baton3"].visible = moving
			elif k == leg + 1 and _leg_part(lane) > 0.12:
				n.visible = true      # once the runner is off: waiting at the pass, facing the way to run
				n.position = _at((leg + 1) * LEG, r)
				s.set_height(n, absf(sin(t * 6.0)) * 0.1 if _leg_part(lane) > _zone(lane) else 0.0)
				s.sprite_of(n).flip_h = s.screen(_at((leg + 1) * LEG + 0.004, r)).x > s.screen(n.position).x
			else:
				n.visible = false

# For a human: "NEXT" over the runner waiting for the baton, then a ring that
# shrinks onto them, and a big "PRESS!" right when to press.
func _draw_hud(c: Control) -> void:
	for lane in lanes:
		if not lane["human"] or lane["done_t"] >= 0.0 or lane["leg"] >= LEGS - 1:
			continue
		var part := _leg_part(lane)
		if part < NEXT_AT:
			continue
		var p: Vector2 = stage.screen(_at((lane["leg"] + 1) * LEG, lane["radius"])) + Vector2(0, -16)
		var col: Color = Color(lane["color"]).lightened(0.4)
		var zone := _zone(lane)
		if part < zone or lane["pressed"]:
			stage.label(c, "NEXT ▼", p + Vector2(0, -44), col, 15)
			continue
		var target := 12.0 + _atk(lane) * 2.0
		var ring := target + (SWEET - part) / (SWEET - zone) * 70.0
		var now := absf(part - SWEET) < _window(lane) * 0.6
		c.draw_arc(p, target, 0, TAU, 32, Color("ffd24d"), 4.0)
		if ring > 6.0:
			c.draw_arc(p, ring, 0, TAU, 48, Color("3ddc62") if now else Color.WHITE, 5.0)
		if now:
			var pulse := 1.0 + 0.15 * sin(t * 30.0)
			stage.label(c, "PRESS %s!" % btn(lane), p + Vector2(0, -target - 18), Color("6dffb8"), int(26 * pulse))
		else:
			stage.label(c, "GET READY…", p + Vector2(0, -target - 16), Color.WHITE, 17)
	_plate("3 LAPS · 3 RUNNERS", Vector2(size.x * 0.5, size.y - 22), 17, Color.WHITE, Color("c0563f"))

# The cards along the top: the player's face, then their whole relay team —
# the one running now bright, the ones done with a tick, the rest waiting.
const TEAM_ICON := 30.0
const RELAY_CARD := 154.0

func _draw_cards() -> void:
	var n := lanes.size()
	var left := ceili(n / 2.0)
	var cw := minf(RELAY_CARD, (size.x - 230.0) / maxf(1.0, n))
	for i in n:
		var lane: Dictionary = lanes[i]
		var x := 14.0 + i * cw if i < left else size.x - 14.0 - (n - i) * cw + 10.0
		var col: Color = lane["color"]
		var r := Rect2(x, 10, FACE, FACE)
		_hud.draw_style_box(UIKit.box(col.darkened(0.45), 10, 3, INK), r)
		if lane["face"]:
			_hud.draw_texture_rect(BattleArena._icon(lane["face"].resource_path, lane["face"], true, false), r.grow(-5), false)
		_hud.draw_style_box(UIKit.box(Color.TRANSPARENT, 8, 3, col), r.grow(-3))
		for k in LEGS:
			var nm := String(lane["team"][k].get("name", ""))
			var now: bool = k == lane["leg"] and lane["done_t"] < 0.0
			var done: bool = k < lane["leg"] or lane["done_t"] >= 0.0
			var q := Rect2(r.end.x + 4 + k * (TEAM_ICON + 2), 22 if not now else 18, TEAM_ICON, TEAM_ICON)
			if now:
				q = q.grow(3)
			_hud.draw_style_box(UIKit.box(Color(0.96, 0.96, 0.92, 0.95) if now else Color(0.55, 0.55, 0.6, 0.9), 7, 3 if now else 2, GOLD if now else INK), q)
			var icon: Texture2D = BattleArena._icon(nm, SpiritsData.sprite_tex(nm, "front"), false, done)
			if icon:
				_hud.draw_texture_rect(icon, q.grow(-3), false, Color(1, 1, 1, 0.75) if done else Color.WHITE)
			if done:
				stage.label(_hud, "✓", q.end - Vector2(6, 2), Color("6dffb8"), 13)
		var plate := Rect2(x, 68, cw - 12, 20)
		stage.slab(_hud, plate, INK)
		stage.label(_hud, status(lane), plate.get_center() + Vector2(2, 6), Color("ff6a78"), 15, 0)
