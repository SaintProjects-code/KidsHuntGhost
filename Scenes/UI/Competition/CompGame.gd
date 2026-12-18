class_name CompGame
extends Control
## Base for the competition minigames. Every game is LAST ONE STANDING:
##   • each entrant has a lane (idx, spirit, human, color, name, slot + whatever
##     the game adds) with `hearts`; lose_heart() / knock_out() put it out
##   • one player left → they win at once. The clock stops everything at 1:30;
##     if more than one is still in, score() decides
##   • it plays full screen on a MiniStage3D that looks like the auto battle
##
## Shared here: the how-to card, 3-2-1-GO, the HUD (player cards, clock, result),
## records, the bot fast-forward once every human is out, and input: each human
## plays on their phone, their shared-keyboard keys (Controls) or by tapping
## their own area of the screen (lane["area"], in world units).
##
## A game overrides _init_game(), _tick(delta), _on_action(lane, action),
## score(lane), _build_3d(stage), _update_3d(stage, delta) and maybe
## _draw_hud(canvas). `finished(ranks)` follows a beat after the result.

signal finished(ranks: Array)

const Stage := preload("res://Scenes/UI/Competition/MiniStage3D.gd")
const ORDINAL := ["1st", "2nd", "3rd", "4th", "5th", "6th"]
const TIME_LIMIT := 90.0      # the longest a game lasts…
const INTRO_TIME := 3.2       # the how-to card stays this long when only CPUs play
const END_HOLD := 3.0         # the result stays this long
const FAST_FORWARD := 3       # game speed once no human is left in
const RECORDS_PATH := "user://comp_records.save"
const DIRS := ["left", "middle", "right"]
const INK := Color("12121c")
const RED := Color("e5323c")
const GOLD := Color("f2b632")

var lanes: Array = []          # one Dictionary per entrant
var t := 0.0                   # seconds since GO
var running := false
var ended := false
var title := ""                # the event's name
var place := "grass"           # the ground to play on (Board.battle_place)
var how_to := ""               # the rules, in one or two short lines
var use_countdown := true
var has_clock := true
var time_limit := TIME_LIMIT   # …unless it sets its own (the maze: 60)
var uses := ["action"]         # the buttons this game uses…
var action_name := "ACTION"    # …and what the big one is called on phones
var pad_names := {}            # other names for buttons on phones (the maze's ▲ ▼)
var wall := false              # areas are on the upright plane, not the ground
var record_key := ""           # "" = this game keeps no record
var record_lower_better := false
var record := 0.0              # the stored all-time best (0 = none yet)
var result_value := 0.0        # this run's record-able score
var end_note := ""             # the small line under "IVY WINS!"
var stage: Control
var _intro := INTRO_TIME
var _countdown := 3.0
var _last_beep := 4
var _end_t := 0.0
var _emitted := false
var _hud: Control
var _start_btn: Button
var _feed: Array = []          # "Zap is out!" lines: {text, col, life}

func setup(entries: Array) -> void:
	for e in entries:
		var lane: Dictionary = e.duplicate()
		lane["slot"] = Controls.slot_of(e["idx"]) if e["human"] else -1
		lane["hearts"] = 3
		lane["max_hearts"] = 3
		lane["out_t"] = -1.0
		lane["hurt"] = 0.0
		lane["area"] = Rect2()
		lane["face"] = GameData.trainer_texture(GameData.player_trainer(GameState.players[e["idx"]]))
		lanes.append(lane)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_init_game()
	for lane in lanes:
		lane["max_hearts"] = lane["hearts"]
	stage = Stage.new()
	add_child(stage)
	_build_3d(stage)
	_hud = Control.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.draw.connect(_draw_all)
	add_child(_hud)
	if not use_countdown:
		_countdown = 0.0
	if lanes.any(func(l): return l["human"]):
		# people are playing: the how-to card waits for Start so they can read it
		_start_btn = Button.new()
		_start_btn.text = "START!"
		_start_btn.focus_mode = Control.FOCUS_NONE
		_start_btn.add_theme_font_size_override("font_size", 24)
		_start_btn.custom_minimum_size = Vector2(230, 56)
		for state in ["normal", "hover", "pressed"]:
			var sb := UIKit.box(RED.lightened(0.15) if state == "hover" else RED, 3, 4, INK, Vector2(14, 6))
			sb.skew = Vector2(0.2, 0)
			_start_btn.add_theme_stylebox_override(state, sb)
		_start_btn.pressed.connect(_press_start)
		add_child(_start_btn)
	if record_key != "":
		record = float(_load_records().get(record_key, 0.0))

# ── for games to override ─────────────────────────────────────────────────────

func _init_game() -> void:
	pass

func _on_start() -> void:
	pass

func _tick(_delta: float) -> void:
	pass

func _on_action(_lane: Dictionary, _action: String) -> void:
	pass

func _build_3d(_s) -> void:
	pass

func _update_3d(_s, _delta: float) -> void:
	pass

func _draw_hud(_c: Control) -> void:
	pass

# Who's ahead among players who went out together (or are still in at 1:30).
func score(_lane: Dictionary) -> float:
	return 0.0

# The small plate under a player's card: hearts unless the game says otherwise.
func status(lane: Dictionary) -> String:
	return "♥".repeat(maxi(0, lane["hearts"])) + "♡".repeat(maxi(0, lane["max_hearts"] - lane["hearts"]))

# What this game's buttons do, for the how-to card: "SNAP!" → "press", …
func keys_text(lane: Dictionary) -> String:
	if uses.has("action"):
		return "press  %s" % btn(lane, "action")
	return "press  " + "   ".join(uses.map(func(a): return btn(lane, a)))

# ── last one standing ─────────────────────────────────────────────────────────

func alive(lane: Dictionary) -> bool:
	return lane["out_t"] < 0.0

func survivors() -> Array:
	return lanes.filter(alive)

func lose_heart(lane: Dictionary) -> void:
	if not alive(lane):
		return
	lane["hearts"] -= 1
	lane["hurt"] = 1.0
	if lane.get("n3"):
		stage.pop(lane["n3"], "−1 ♥", Color("ff5a5a"), lane["tag_h"] + 0.9)
	if lane["human"]:
		stage.shake(0.4)
	Sfx.play("hit")
	if lane["hearts"] <= 0:
		knock_out(lane)

func knock_out(lane: Dictionary) -> void:
	if not alive(lane) or ended:
		return
	lane["out_t"] = maxf(0.001, t)
	lane["hearts"] = 0
	_feed.append({"text": "%s IS OUT!" % String(lane["name"]).to_upper(), "col": lane["color"], "life": 2.0})
	stage.shake(0.8)
	if lane.get("n3"):
		stage.burst(lane["n3"].position + Vector3(0, 1.5, 0), lane["color"], 14)
	Sfx.play("faint")

# One left wins; alone, you play until you're out.
func _check_end() -> void:
	if ended:
		return
	var n := survivors().size()
	if n <= (0 if lanes.size() == 1 else 1):
		finish()
	elif has_clock and t >= time_limit:
		end_note = "Time's up!"
		finish()

# Still in beats out, later out beats earlier, then score().
func ranks() -> Array:
	var sorted := lanes.duplicate()
	sorted.sort_custom(func(a, b):
		var ta: float = INF if alive(a) else a["out_t"]
		var tb: float = INF if alive(b) else b["out_t"]
		return ta > tb if ta != tb else score(a) > score(b))
	return sorted.map(func(l): return l["idx"])

func finish() -> void:
	if ended:
		return
	ended = true
	running = false
	_feed.clear()
	if end_note == "":
		end_note = "Last one standing!" if lanes.size() > 1 else "You lasted %d seconds" % int(t)
	Sfx.play("win")

# ── shared flow ───────────────────────────────────────────────────────────────

func _process(delta: float) -> void:
	_hud.queue_redraw()
	if _emitted:
		return
	for lane in lanes:
		lane["hurt"] = maxf(0.0, lane["hurt"] - delta * 2.5)
	for f in _feed:
		f["life"] -= delta
	_feed = _feed.filter(func(f): return f["life"] > 0.0)
	if ended:
		_end_t += delta
		if _end_t > END_HOLD:
			_emitted = true
			_save_record_if_beaten()
			finished.emit(ranks())
	elif _intro > 0.0:
		if _start_btn == null:
			_intro -= delta
		else:
			_start_btn.size = _start_btn.custom_minimum_size
			_start_btn.position = Vector2((size.x - _start_btn.size.x) * 0.5, _intro_rect().end.y - 28.0)
	elif _countdown > 0.0:
		_countdown -= delta
		var n := int(ceil(_countdown))
		if n != _last_beep:
			_last_beep = n
			Sfx.play("go" if n <= 0 else "beep")
	else:
		if not running:
			running = true
			_on_start()
		for k in speed():
			if not ended:
				t += delta
				_tick(delta)
				_check_end()
	_update_3d(stage, delta * speed())
	for lane in lanes:
		_tint(lane)

# Once every human is out, the bots' finish is played in fast forward.
func speed() -> int:
	if ended or not lanes.any(func(l): return l["human"]) or lanes.any(func(l): return l["human"] and alive(l)):
		return 1
	return FAST_FORWARD

# Flashes red when hurt; grey and flattened once out.
func _tint(lane: Dictionary) -> void:
	var n = lane.get("n3")
	if n == null:
		return
	var spr: Sprite3D = stage.sprite_of(n)
	if not alive(lane):
		spr.modulate = Color(0.42, 0.42, 0.48)
		stage.set_height(n, 0.0)
		stage.squash(n, Vector2(1.15, 0.45))
	else:
		spr.modulate = Color(1.8, 0.6, 0.6) if lane["hurt"] > 0.0 and int(lane["hurt"] * 12.0) % 2 == 0 else Color.WHITE

func beat_record() -> bool:
	if record_key == "" or result_value <= 0.0:
		return false
	if record <= 0.0:
		return true
	return result_value < record if record_lower_better else result_value > record

func _save_record_if_beaten() -> void:
	if beat_record():
		var all := _load_records()
		all[record_key] = result_value
		var f := FileAccess.open(RECORDS_PATH, FileAccess.WRITE)
		if f:
			f.store_var(all)

func _load_records() -> Dictionary:
	var f := FileAccess.open(RECORDS_PATH, FileAccess.READ)
	if f == null:
		return {}
	var d = f.get_var()
	return d if d is Dictionary else {}

# ── input ─────────────────────────────────────────────────────────────────────

# What a player presses, as they see it: their phone's button, or their key.
func btn(lane: Dictionary, action: String = "action") -> String:
	if Remote.has_phone(lane["idx"]):
		return _pad_name(action)
	return Controls.key_name(lane["slot"], action)

const PHONE_DIRS := {"left": "◀", "middle": "●", "right": "▶", "attack": "⚔ ATTACK"}

# The gamepad a phone shows for this game: only the buttons it uses.
func phone_pad() -> Array:
	return uses.map(func(a): return [a, _pad_name(a)])

func _pad_name(action: String) -> String:
	return String(pad_names.get(action, action_name if action == "action" else PHONE_DIRS[action]))

func _unhandled_key_input(ev: InputEvent) -> void:
	var hit := Controls.lookup(ev)
	if _start_btn and ev.is_pressed() and not ev.is_echo():
		# Enter / Space, or any player's own key, also starts
		var k := (ev as InputEventKey).keycode if ev is InputEventKey else 0
		if k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] or (not hit.is_empty() and lanes.any(func(l): return l["human"] and l["slot"] == hit[0])):
			get_viewport().set_input_as_handled()
			_press_start()
		return
	if hit.is_empty() or not running:
		return
	for lane in lanes:
		if lane["human"] and lane["slot"] == hit[0]:
			get_viewport().set_input_as_handled()
			if alive(lane) and (hit[1] != "attack" or uses.has("attack")):
				_on_action(lane, hit[1])

# Which lane's area is under a screen point, and how far across it (0…1).
func _touched(pos: Vector2) -> Array:
	var p: Vector3 = stage.point_at(pos, wall)
	var q := Vector2(p.x, p.y if wall else p.z)
	for lane in lanes:
		var r: Rect2 = lane["area"]
		if r.has_point(q):
			return [lane, (q.x - r.position.x) / r.size.x]
	return []

# Tapping your own area = your ACTION, or the left / middle / right third.
func _gui_input(ev: InputEvent) -> void:
	var pressed: bool = (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) \
		or (ev is InputEventScreenTouch and ev.pressed)
	if not pressed or not running:
		return
	var hit := _touched(ev.position)
	if not hit.is_empty() and hit[0]["human"] and alive(hit[0]):
		_on_action(hit[0], "action" if uses.has("action") else DIRS[clampi(int(hit[1] * 3.0), 0, 2)])

# Held input: the player's button, or the mouse held on their area (for "left"
# / "right": on that half).
func is_held(lane: Dictionary, action: String = "action") -> bool:
	if not lane["human"] or not running:
		return false
	if Controls.is_held(lane["slot"], action):
		return true
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var hit := _touched(get_local_mouse_position())
		if hit.is_empty() or hit[0] != lane:
			return false
		return action == "action" or (hit[1] < 0.5) == (action == "left")
	return false

# -1 / 0 / +1 from the lane's held left/right.
func steer(lane: Dictionary) -> float:
	return (1.0 if is_held(lane, "right") else 0.0) - (1.0 if is_held(lane, "left") else 0.0)

func _press_start() -> void:
	if _start_btn == null:
		return
	Sfx.play("click")
	_start_btn.queue_free()
	_start_btn = null
	_intro = 0.0   # on to the countdown

func _lane_by_idx(idx: int) -> Dictionary:
	for lane in lanes:
		if lane["idx"] == idx:
			return lane
	return {"name": "?"}

# ── helpers for the games' 3D side ────────────────────────────────────────────

# The player's spirit, with their name (and buttons) over its head.
func add_spirit(s, lane: Dictionary, at: Vector3, sz := 0.7, face_right := false, tag_h := -1.0, fs := 16) -> Node3D:
	var n: Node3D = s.spirit(String(lane["spirit"].get("name", "")), lane["color"], at, sz, face_right)
	lane["n3"] = n
	lane["tag_h"] = 5.4 * sz if tag_h < 0.0 else tag_h
	var l := lane
	s.tag(n, func(): return name_tag(l), lane["color"].lightened(0.45), lane["tag_h"], fs)
	return n

# "IVY [W]" until the game gets going, then just the name.
func name_tag(lane: Dictionary) -> String:
	if not alive(lane):
		return ""
	var nm := String(lane["name"]).to_upper()
	if lane["human"] and t < 12.0:
		nm += "  [%s]" % " ".join(uses.map(func(a): return btn(lane, a)))
	return nm

# ── the HUD ───────────────────────────────────────────────────────────────────
const FACE := 54.0
const ICON := 40.0
const CARD_W := 112.0

func _draw_all() -> void:
	_draw_cards()
	if has_clock:
		_draw_clock()
	if running:
		_draw_hud(_hud)
		for i in _feed.size():
			var f: Dictionary = _feed[i]
			var a := clampf(f["life"] * 3.0, 0.0, 1.0)
			_plate(f["text"], Vector2(size.x * 0.5, 138 + i * 40), 22, Color.WHITE, Color(f["col"], a), a)
		if speed() > 1:
			_plate("▶▶  FAST FORWARD", Vector2(size.x * 0.5, size.y - 22), 14, Color.WHITE, RED, 0.85)
	if _intro > 0.0:
		_draw_intro()
	elif _countdown > 0.0:
		var frac: float = ceil(_countdown) - _countdown          # 0 → 1 within each second
		var fs := int(110 + 60 * (1.0 - frac))
		stage.label(_hud, "%d" % int(ceil(_countdown)), Vector2(size.x * 0.5, size.y * 0.5 + fs * 0.35), Color.WHITE.lerp(GOLD, frac), fs, 22)
	elif running and t < 0.7:
		stage.label(_hud, "GO!", Vector2(size.x * 0.5, size.y * 0.5 + 40), Color(GOLD, 1.0 - t / 0.7), 130, 22)
	elif ended:
		_draw_result()

# A slanted dark plate with a coloured underline.
func _plate(s: String, p: Vector2, fs: int, col: Color, line: Color, a := 1.0) -> void:
	var w: float = stage.text_w(s, fs) + 34
	stage.slab(_hud, Rect2(p.x - w / 2, p.y - fs * 1.05, w, fs * 1.5), Color(INK, 0.92 * a))
	stage.slab(_hud, Rect2(p.x - w / 2 - 2, p.y + fs * 0.45, w, 4), line)
	stage.label(_hud, s, p, Color(col, a), fs, 0)

# Players along the top, half on each side of the clock: portrait, spirit and
# hearts. Out = grey, like the battle's team icons.
func _draw_cards() -> void:
	var n := lanes.size()
	var left := ceili(n / 2.0)
	for i in n:
		var lane: Dictionary = lanes[i]
		var x := 14.0 + i * CARD_W if i < left else size.x - 14.0 - (n - i) * CARD_W + 10.0
		var out := not alive(lane)
		var col: Color = lane["color"] if not out else Color("7a7a84")
		var r := Rect2(x, 10, FACE, FACE)
		_hud.draw_style_box(UIKit.box(col.darkened(0.45), 10, 3, INK), r)
		if lane["face"]:
			var pic: Texture2D = BattleArena._icon(lane["face"].resource_path, lane["face"], true, out)
			_hud.draw_texture_rect(pic, r.grow(-5), false)
		_hud.draw_style_box(UIKit.box(Color.TRANSPARENT, 8, 3, col), r.grow(-3))
		var q := Rect2(r.end.x + 4, 14, ICON, ICON)
		_hud.draw_style_box(UIKit.box(Color(0.5, 0.5, 0.54, 0.95) if out else Color(0.96, 0.96, 0.92, 0.95), 8, 3, INK), q)
		var nm := String(lane["spirit"].get("name", ""))
		var icon: Texture2D = BattleArena._icon(nm, SpiritsData.sprite_tex(nm, "front"), false, out)
		if icon:
			_hud.draw_texture_rect(icon, q.grow(-4), false, Color(1, 1, 1, 0.8) if out else Color.WHITE)
		var plate := Rect2(x, 68, CARD_W - 12, 20)
		stage.slab(_hud, plate, INK)
		stage.label(_hud, "OUT" if out else status(lane), plate.get_center() + Vector2(2, 6), Color("9a9aa4") if out else Color("ff6a78"), 15, 0)

func _draw_clock() -> void:
	var left := maxf(0.0, time_limit - t)
	var mid := size.x * 0.5
	var hot := running and left <= 10.0
	stage.slab(_hud, Rect2(mid - 66, 14, 128, 40), INK)
	stage.slab(_hud, Rect2(mid - 68, 54, 128, 5), RED)
	stage.label(_hud, "%d:%02d" % [int(ceil(left)) / 60, int(ceil(left)) % 60], Vector2(mid, 45), RED.lightened(0.25) if hot and int(t * 4.0) % 2 else Color.WHITE, 30, 0)

func _intro_lines() -> Array:
	var lines: Array = []
	for lane in lanes:
		if lane["human"]:
			lines.append([("📱 " if Remote.has_phone(lane["idx"]) else "") + String(lane["name"]), keys_text(lane), lane["color"]])
	return lines

func _intro_rect() -> Rect2:
	var rules: int = how_to.split("\n").size()
	var h := 92.0 + rules * 28.0 + _intro_lines().size() * 34.0 + (40.0 if _start_btn else 14.0)
	var w := minf(size.x - 60.0, 760.0)
	return Rect2((size.x - w) * 0.5, maxf(110.0, (size.y - h) * 0.5), w, h)

# The how-to-play card: the rules and every human's buttons.
func _draw_intro() -> void:
	var r := _intro_rect()
	var mid := r.get_center().x
	stage.slab(_hud, r, Color(INK, 0.94), 0.06)
	stage.slab(_hud, Rect2(r.position + Vector2(r.size.y * 0.06, -6), Vector2(r.size.x, 6)), RED)
	stage.label(_hud, title.to_upper(), Vector2(mid, r.position.y + 50), Color.WHITE, 36, 0)
	var y := r.position.y + 84
	for line in how_to.split("\n"):
		stage.label(_hud, line, Vector2(mid, y), Color("d3d6e8"), 18, 0)
		y += 28
	y += 12
	for line in _intro_lines():
		var s := "%s   %s" % [line[0], line[1]]
		var w: float = stage.text_w(s, 18) + 40
		stage.slab(_hud, Rect2(mid - w / 2, y - 20, w, 29), Color(line[2].darkened(0.55), 0.95))
		stage.label(_hud, s, Vector2(mid, y + 1), line[2].lightened(0.55), 18, 0)
		y += 34

func _draw_result() -> void:
	var win := _lane_by_idx(ranks()[0])
	var a := clampf(_end_t / 0.25, 0.0, 1.0)
	var y := size.y * 0.46
	var dx := (1.0 - a) * -size.x
	stage.slab(_hud, Rect2(-60 + dx, y - 62, size.x + 120, 116), Color(INK, 0.9))
	stage.slab(_hud, Rect2(-60 - dx, y - 68, size.x + 120, 7), win["color"])
	stage.label(_hud, "%s WINS!" % String(win["name"]).to_upper(), Vector2(size.x * 0.5 + dx, y), Color.WHITE, 54, 0)
	var note := end_note
	if beat_record():
		note += "    🎉 NEW RECORD  +%d pts" % Balance.RECORD_BONUS
	stage.label(_hud, note, Vector2(size.x * 0.5 + dx, y + 36), Color(win["color"]).lightened(0.4), 20, 0)
