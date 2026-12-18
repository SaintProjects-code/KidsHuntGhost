extends CompGame
## 👻 Boo Reflex — everyone waits in the dark. When the big ghost jumps out
## with a BOO!, press first. Each round the slowest (or anyone who jumped the
## gun) loses a heart; two hearts each. Now and then a small ghost peeks out to
## fool you. SPD = a tiny head start on your time (and quicker CPU reflexes),
## DEF = a press just before the BOO! is forgiven (counts as slow, not early).

const RESULT_TIME := 1.7
const TOO_SLOW := 1.5

var _round := 1
var _state := "wait"        # wait / boo / result
var _state_t := 0.0
var _boo_at := 2.0
var _fake_at := -1.0        # when the little ghost peeks (-1 = not this round)
var _best := 99.0

func _init_game() -> void:
	record_key = "boo_reflex"
	record_lower_better = true   # fastest single reaction
	action_name = "BOO!"
	how_to = "Wait for the BIG ghost to shout BOO!… then press first.\nThe slowest loses a heart. So does pressing too early!"
	for lane in lanes:
		lane.merge({"pressed": -1.0, "early": false, "cpu_react": 0.0, "total": 0.0, "spd": int(lane["spirit"].get("spd", 3)),
			"head": int(lane["spirit"].get("spd", 3)) * 0.006, "calm": int(lane["spirit"].get("def", 3)) * 0.02})
		lane["hearts"] = 2
	_new_round()

func _new_round() -> void:
	_state = "wait"
	_state_t = 0.0
	_boo_at = randf_range(1.5, 3.8)
	_fake_at = randf_range(0.6, _boo_at - 0.8) if _round > 1 and randf() < 0.45 else -1.0
	for lane in lanes:
		lane["pressed"] = -1.0
		lane["early"] = false
		lane["cpu_react"] = randf_range(0.24, 0.52) - lane["spd"] * 0.02
		lane["cpu_fooled"] = _fake_at > 0.0 and randf() < 0.12

func score(lane: Dictionary) -> float:
	return lane["hearts"] * 100.0 - lane["total"]

func _tick(delta: float) -> void:
	_state_t += delta
	match _state:
		"wait":
			for lane in survivors():
				if not lane["human"] and lane["cpu_fooled"] and _state_t >= _fake_at + lane["cpu_react"]:
					_press(lane)
			if _state_t >= _boo_at:
				_state = "boo"
				_state_t = 0.0
				stage.shake(1.0)
				Sfx.play("boo")
		"boo":
			for lane in survivors():
				if not lane["human"] and _state_t >= lane["cpu_react"]:
					_press(lane)
			if survivors().all(func(l): return l["pressed"] >= 0.0 or l["early"]) or _state_t > TOO_SLOW:
				_score_round()
		"result":
			if _state_t >= RESULT_TIME:
				_round += 1
				_new_round()

func _press(lane: Dictionary) -> void:
	if lane["pressed"] >= 0.0 or lane["early"]:
		return
	if _state == "wait" and _boo_at - _state_t <= lane["calm"] and lane["human"]:
		lane["pressed"] = 0.35      # nerves held, just: counts as slow
		stage.pop(lane["n3"], "PHEW!", Color("c8c8e0"), 6.4, 1.2)
	elif _state == "wait":
		lane["early"] = true
		Sfx.play("error")
		stage.pop(lane["n3"], "TOO EARLY!", Color("ff6a6a"), 6.4, 1.2)
	elif _state == "boo":
		lane["pressed"] = maxf(0.0, _state_t - lane["head"])
		_best = minf(_best, lane["pressed"])
		stage.pop(lane["n3"], "%d ms" % int(lane["pressed"] * 1000.0), Color.WHITE, 6.4, 1.4)

# Early pressers lose a heart; if nobody was early, the slowest does. When that
# would be everyone, the round doesn't count.
func _score_round() -> void:
	_state = "result"
	_state_t = 0.0
	var in_play := survivors()
	for lane in in_play:
		lane["total"] += lane["pressed"] if lane["pressed"] >= 0.0 else TOO_SLOW
	var losers: Array = in_play.filter(func(l): return l["early"])
	if losers.is_empty():
		losers = in_play.filter(func(l): return l["pressed"] < 0.0)
		if losers.is_empty():
			var slow: float = in_play.map(func(l): return l["pressed"]).max()
			losers = in_play.filter(func(l): return l["pressed"] >= slow)
	if losers.size() < in_play.size() or lanes.size() == 1:
		for lane in losers:
			lose_heart(lane)
		for lane in in_play:
			if not losers.has(lane) and lane["pressed"] == in_play.map(func(l): return l["pressed"] if l["pressed"] >= 0.0 else 99.0).min():
				stage.pop(lane["n3"], "FIRST!", Color("ffd24d"), 8.2, 1.4, 30)
	result_value = _best if _best < 99.0 else 0.0

func _on_action(lane: Dictionary, _action: String) -> void:
	_press(lane)

# ── 3D ────────────────────────────────────────────────────────────────────────
var _ghost: Node3D
var _peek: Node3D
var _light: MeshInstance3D

func _build_3d(s) -> void:
	s.ground(place, 0.9)
	s.aim(s.LOW_FROM, s.LOW_AT)
	var gap := minf(38.0 / lanes.size(), 9.0)
	# a ring of carved pumpkins round the clearing
	for k in 9:
		var a := PI + PI * k / 8.0
		_pumpkin(s, Vector3(cos(a) * 15.0, 0, sin(a) * 6.5 + 0.5))
	for x in [-18.0, 18.0]:
		_pumpkin(s, Vector3(x, 0, 6.5))
	_light = s.glow(17.0, Color("b48cff"), Vector3(0, 0.1, -3))
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		var x: float = s.lane_x(i, lanes.size(), gap)
		lane["area"] = Rect2(x - gap * 0.5, -14, gap, 28)
		s.glow(3.4, Color(lane["color"]).darkened(0.35), Vector3(x, 0.08, 5))
		add_spirit(s, lane, Vector3(x, 0, 5), clampf(gap / 9.0, 0.6, 1.0) * 0.85, i < lanes.size() / 2)
	_ghost = s.spirit("Wispy", Color("f3e6ff"), Vector3(0, 0, -4.5), 2.0, false)
	_peek = s.spirit("Wispy", Color("8a80a8"), Vector3(0, 0, -5), 0.6, false)
	_peek.visible = false

func _pumpkin(s, at: Vector3) -> void:
	s.glow(2.4, Color("b45a14"), at + Vector3(0, 0.08, 0))
	var p: MeshInstance3D = s.ball(0.75, Color("ff8a20"), at + Vector3(0, 0.6, 0), true)
	p.scale = Vector3(1.1, 0.85, 1.1)
	s.box(Vector3(0.18, 0.4, 0.18), Color("3f7a2a"), at + Vector3(0, 1.35, 0))
	for e in [-0.28, 0.28]:
		s.box(Vector3(0.2, 0.2, 0.1), Color("3a1a08"), at + Vector3(e, 0.75, 0.74), true)
	s.box(Vector3(0.6, 0.12, 0.1), Color("3a1a08"), at + Vector3(0, 0.4, 0.74), true)

func _update_3d(s, delta: float) -> void:
	var out := _state != "wait" and running or ended
	var grow := lerpf(_ghost.scale.x, 1.0 if out else 0.01, minf(1.0, delta * (22.0 if out else 9.0)))
	_ghost.scale = Vector3.ONE * maxf(0.01, grow)
	_ghost.visible = grow > 0.05
	s.set_height(_ghost, 0.6 + sin(t * 5.0) * 0.35)
	_light.visible = _ghost.visible
	var peeking := running and _state == "wait" and _fake_at > 0.0 and _state_t > _fake_at and _state_t < _fake_at + 0.6
	if peeking and not _peek.visible:
		_peek.position.x = [-9.0, 0.0, 9.0].pick_random()
		s.pop(_peek, "psst!", Color("c9c0e8"), 4.5, 0.6, 20)
	_peek.visible = peeking
	for lane in lanes:
		var n: Node3D = lane["n3"]
		var hop := 0.0
		if lane["pressed"] >= 0.0 and _state == "boo":
			hop = sin(clampf((_state_t - lane["pressed"]) * 4.0, 0, 1) * PI) * 2.0
		s.set_height(n, hop)
		s.squash(n, Vector2(1.0 + sin(t * 3.0 + lane["idx"]) * 0.02, 1.0 - sin(t * 3.0 + lane["idx"]) * 0.02))

func _draw_hud(c: Control) -> void:
	if _state == "boo" or (_state == "result" and _state_t < 0.4):
		stage.label(c, "BOO!", Vector2(size.x * 0.5, size.y * 0.33), Color("ffe23a"), 110, 24)
	elif _state == "wait":
		_plate("Round %d — wait for it…" % _round, Vector2(size.x * 0.5, size.y - 26), 17, Color("d3c4ff"), Color("b48cff"))
