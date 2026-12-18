extends MenuWindow
## Competition tile, in three steps:
##   1) Selection — every player enters ONE spirit (CPUs pick the best one for
##      the announced event). Keys 1–6 pick for the first human.
##   2) The event, FULL SCREEN on the place's own ground (see CompGame): a
##      minigame or a stat contest. Last one standing wins, 1:30 at most.
##   3) Podium — revealed 3rd → 2nd → 1st; top 3 earn points, and beating a
##      minigame record pays a bonus.
## present(triggering_player_index); emits closed().

signal closed()

const GAMES := {
	"climb":      {"name": "🧗 Spirit Climb", "script": preload("res://Scenes/UI/Competition/ClimbGame.gd"),
		"hint": "Steer onto the next platform and keep up with the leader, who moves the camera. ATK = higher spring jumps, DEF = falls faster, SPD = faster steering, HP = shorter stuns."},
	"maze":       {"name": "🌀 Dark Maze",  "script": preload("res://Scenes/UI/Competition/DarkMazeGame.gd"),
		"hint": "Find a star in the dark maze — most stars in a minute wins! SPD = walks faster, DEF = a bigger light, ATK = longer stuns, HP = wakes up sooner."},
	"ghost_snap": {"name": "📸 Ghost Snap", "script": preload("res://Scenes/UI/Competition/GhostSnapGame.gd"),
		"hint": "Your frame and the ghost both move: snap when they line up. Most points in a minute wins. ATK + DEF = a bigger frame, SPD = a faster frame, DEF = recharges faster."},
	"scare_off":  {"name": "😱 Scare-Off",  "script": preload("res://Scenes/UI/Competition/ScareOffGame.gd"),
		"hint": "Press your row of buttons in order to keep the scarecrow away. ATK = harder pushes, DEF = it creeps slower, HP = more courage, SPD = shorter freeze after a mistake."},
	"wisp_float": {"name": "👻 Haunted Floor", "script": preload("res://Scenes/UI/Competition/WispFloatGame.gd"),
		"hint": "Get off the tiles that glow red before the ghost takes them, and don't get trapped. SPD = walk speed, DEF = escape a falling tile sooner, ATK = shove more often, HP = shake off shoves."},
	"pumpkin_toss": {"name": "🎃 Pumpkin Toss", "script": preload("res://Scenes/UI/Competition/PumpkinTossGame.gd"),
		"hint": "Throw when the meter is full — the shortest throw loses a heart. SPD + ATK = a slower, easier meter, DEF = bigger PERFECT zone, HP = weak throws fall less short."},
	"boo_reflex": {"name": "👻 Boo Reflex", "script": preload("res://Scenes/UI/Competition/BooReflexGame.gd"),
		"hint": "Wait for the BIG ghost's BOO!, then press first. Too early or slowest loses a heart. SPD = a tiny head start on your time, DEF = a press just before the BOO! is forgiven."},
	"bat_dodge":  {"name": "🦇 Bat Dodge",  "script": preload("res://Scenes/UI/Competition/BatDodgeGame.gd"),
		"hint": "Hop out of the way of the bats. SPD = slower bats, DEF = longer safe time, HP 5+ = an extra heart, ATK = a chance to swat a bat."},
	"lantern_memory": {"name": "🏮 Lantern Memory", "script": preload("res://Scenes/UI/Competition/LanternMemoryGame.gd"),
		"hint": "Watch the lanterns, then repeat the pattern. HP 4+ = an extra heart, SPD = more time to answer, DEF = a chance to shrug off a wrong press."},
}
const CONTESTS := {
	"spd":     {"name": "🏃 Haunted Relay",       "label": "Speed"},
	"beauty":  {"name": "✨ Moonlight Pageant",  "label": "Charm"},
}
const MEDALS := ["🥇", "🥈", "🥉"]
const CONTEST_CHANCE := 0.3   # how often the event is a quick stat contest

# Dev override: a GAMES/CONTESTS key forces that event; "" = random.
static var dev_forced_event := ""

var _title: Label
var _hint: Label     # what to do (one or two short sentences)
var _tip: Label      # which stats help
var _body: VBoxContainer

# Each keyboard player's keys: the ACTION key, then LEFT / MIDDLE / RIGHT.
const SLOT_KEYS := ["W · A S D", "I · J K L", "↑ · ← ↓ →", "Num8 · 4 5 6", "T · F G H", "Home · Del End PgDn"]

# Split a game's hint into "what to do" and the stat tips (the sentences with
# an "=" in them, like "SPD = lift").
static func _split_hint(text: String) -> Array:
	var how: Array = []
	var tips: Array = []
	for part in text.split(". "):
		var p := String(part).strip_edges().trim_suffix(".")
		if p == "":
			continue
		(tips if "=" in p else how).append(p)
	return [". ".join(how) + ".", ("💡 " + ". ".join(tips)) if not tips.is_empty() else ""]
var _next: Button
var _phase := 0       # 1 = selection, 2 = event, 3 = podium
var _place := "grass"   # the ground the event is played on
var _event := ""      # a GAMES or CONTESTS key
var _picks := {}      # player idx -> entered spirit
var _runners := {}    # the relay: player idx -> the 3 spirits they picked, in running order
const RELAY_TEAM := 3
var _chips := {}      # player idx -> Array of SpiritChip
var _ranks: Array = []
var _game: CompGame

func _ready() -> void:
	var col := _init_window(700, 0)
	_title = _title_label("🏅 Competition!", 26)
	col.add_child(_title)
	# what to do, big enough to read from the couch; the stat tip smaller below
	_hint = UIKit.wrap_label("", 20, 660)
	_hint.add_theme_color_override("font_color", Color.WHITE)
	col.add_child(_hint)
	_tip = UIKit.wrap_label("", 14, 660)
	_tip.modulate = Color(1, 1, 1, 0.7)
	col.add_child(_tip)
	_body = UIKit.vbox(8)
	col.add_child(_body)
	_next = _button("Start!", _on_next)
	col.add_child(_next)
	hide()

static func all_events() -> Array:
	return GAMES.keys() + CONTESTS.keys()

static func event_name(key: String) -> String:
	return String(GAMES.get(key, CONTESTS.get(key, {})).get("name", key))

func present(player_index: int) -> void:
	_phase = 1
	var board := get_tree().current_scene
	_place = board.battle_place(player_index) if board and board.has_method("battle_place") else "grass"
	_picks.clear()
	_runners.clear()
	_ranks.clear()
	# only the minigames left on in Game Settings (all of them if none are)
	var games: Array = GAMES.keys().filter(func(k): return not GameState.minigames_off.has(k))
	var contests: Array = CONTESTS.keys().filter(func(k): return not GameState.minigames_off.has(k))
	if games.is_empty() and contests.is_empty():
		games = GAMES.keys()
		contests = CONTESTS.keys()
	var pool: Array = contests if (games.is_empty() or (randf() < CONTEST_CHANCE and not contests.is_empty())) else games
	_event = dev_forced_event if all_events().has(dev_forced_event) else String(pool.pick_random())
	_build_selection()

func _is_game() -> bool:
	return GAMES.has(_event)

# All-CPU game: nobody can press the buttons, so the window drives itself.
func run_cpu_auto() -> void:
	while visible and _phase < 3:
		await get_tree().create_timer(0.6).timeout
		if visible and not _next.disabled:
			_on_next()
	await get_tree().create_timer(1.2).timeout
	if visible and _phase == 3:
		_on_next()

func _on_next() -> void:
	Sfx.play("click")
	match _phase:
		1: _start_event()
		2: _show_podium()
		3: closed.emit()

# ─── Step 1: every player picks a spirit ──────────────────────────────────────
func _build_selection() -> void:
	_title.text = "🏅 %s — pick your spirit!" % event_name(_event)
	if _is_game():
		var parts := _split_hint(String(GAMES[_event]["hint"]))
		_hint.text = parts[0]
		_tip.text = parts[1]
	elif _event == "beauty":
		_hint.text = "Pick your most charming spirit!"
		_tip.text = "💡 3 judges each love one stat · stars and a dice roll help too"
	elif _event == "spd":
		_hint.text = "Pick 3 different spirits for your relay team!"
		_tip.text = "💡 Each runs one lap · SPD = how fast they run · ATK = an easier baton pass · they run in the order you pick them"
	else:
		_hint.text = "Pick your spirit with the best %s!" % CONTESTS[_event]["label"]
		_tip.text = "💡 %s counts double · stars and a dice roll help too" % CONTESTS[_event]["label"]
	_tip.visible = _tip.text != ""
	_next.text = "Start!"
	UIKit.clear(_body)
	var grid := GridContainer.new()
	grid.columns = 2   # wide instead of tall, so Start stays on screen
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 10)
	_body.add_child(grid)
	_chips.clear()
	for i in GameState.players.size():
		var p: PlayerData = GameState.players[i]
		var row := UIKit.hbox(12)
		row.add_child(CompChips.TrainerChip.new(GameData.trainer_texture(GameData.player_trainer(p)), p.color))
		var right := UIKit.vbox(2)
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(right)
		var slot := Controls.slot_of(i)
		right.add_child(UIKit.label(p.player_name, 16, p.color))
		if not p.is_cpu and slot >= 0 and slot < SLOT_KEYS.size() and _is_game():
			right.add_child(UIKit.label("📱 on your phone" if Remote.has_phone(i) else "⌨ %s   (or click your area)" % SLOT_KEYS[slot], 13, Color(1, 1, 1, 0.75)))
		var chips_row := GridContainer.new()   # 2 rows × 3: a team of 6 stays compact
		chips_row.columns = 3
		chips_row.add_theme_constant_override("h_separation", 8)
		chips_row.add_theme_constant_override("v_separation", 4)
		right.add_child(chips_row)
		_chips[i] = []
		for s in p.team:
			var chip := CompChips.SpiritChip.new(s, star_text(fit_stars(_event, s)))
			chip.picked.connect(func(c): _on_chip_picked(c, i))
			chips_row.add_child(chip)
			_chips[i].append(chip)
		if p.team.is_empty():
			chips_row.add_child(UIKit.label("— no spirits —", 14))
		grid.add_child(row)
		if p.is_cpu and not p.team.is_empty():
			if _event == "spd":      # the fastest three
				var order := range(p.team.size())
				order.sort_custom(func(a, b): return rating(_event, p.team[a]) > rating(_event, p.team[b]))
				for k in order.slice(0, RELAY_TEAM):
					_select_chip(i, _chips[i][k])
			else:
				_select_chip(i, _chips[i][_best_index(p.team)])
	_update_next()

# 📱 Phones (see Remote): in the pick step EVERY player picks their own spirit
# at the same time, and anyone can press Start once all have picked. Other
# steps use the normal button mirroring.
func remote_view(idx: int) -> Dictionary:
	if _phase != 1:
		# everyone takes part, so any human may move the awards along — even
		# when the competition started on a CPU's turn
		if GameState.players[idx].is_cpu or _next.disabled or not _next.is_visible_in_tree():
			return {"screen": "wait", "title": _title.text, "text": "🏅 Competition!"}
		return {"screen": "buttons", "title": _title.text, "lines": [],
			"buttons": [{"label": _next.text.get_slice("  [", 0), "gold": true}], "_actions": [_on_next]}
	if not _chips.has(idx):
		return {}
	var buttons: Array = []
	var actions: Array = []
	for chip in _chips[idx]:
		var s: Dictionary = chip.spirit
		buttons.append({"label": "%s  %s%s" % [s.get("name", "?"), star_text(fit_stars(_event, s)), _tick_text(idx, s)],
			"desc": "ATK %d · DEF %d · SPD %d · HP %d" % [int(s.get("atk", 0)), int(s.get("def", 0)), int(s.get("spd", 0)), int(s.get("hp_stat", 0))],
			"img": Remote.sprite_url(s)})
		actions.append(func(): _on_chip_picked(chip, idx))
	if not _next.disabled:
		buttons.append({"label": "▶ Start!", "gold": true})
		actions.append(_on_next)
	return {"screen": "buttons", "title": _title.text, "lines": [_hint.text.get_slice("\n", 0), "★★★ = great pick"],
		"buttons": buttons, "_actions": actions}

func _on_chip_picked(chip, i: int) -> void:
	if not GameState.players[i].is_cpu and _phase == 1:
		Sfx.play("pop")
		_select_chip(i, chip)
		_update_next()

func _tick_text(idx: int, s: Dictionary) -> String:
	if _event == "spd":
		var k: int = _runners.get(idx, []).find(s)
		return "  ✓%d" % (k + 1) if k >= 0 else ""
	return "  ✓" if _picks.get(idx) == s else ""

func _select_chip(i: int, chip) -> void:
	if _event == "spd":
		# the relay: tap to add a runner (up to 3), tap again to take it out
		var team: Array = _runners.get(i, [])
		if team.has(chip.spirit):
			team.erase(chip.spirit)
		elif team.size() < RELAY_TEAM:
			team.append(chip.spirit)
		_runners[i] = team
		for c in _chips[i]:
			c.set_selected(team.has(c.spirit))
		if team.is_empty():
			_picks.erase(i)
		else:
			_picks[i] = team[0]
		return
	for c in _chips[i]:
		c.set_selected(c == chip)
	_picks[i] = chip.spirit

# Start stays disabled until every player with spirits has picked.
func _update_next() -> void:
	_next.disabled = _picks.is_empty() or GameState.players.size() != _picks.size() + \
		GameState.players.filter(func(p): return p.team.is_empty()).size()
	if _event == "spd" and not _next.disabled:      # the relay needs a full team each
		for i in _picks:
			if _runners.get(i, []).size() < mini(RELAY_TEAM, GameState.players[i].team.size()):
				_next.disabled = true

# How well a spirit suits THIS event, 0–10ish. Shown on every chip so the
# pick is informed, and used for the CPU's pick.
static func rating(event: String, s: Dictionary) -> float:
	var g := func(k): return float(s.get(k, 0))
	match event:
		"climb":      return g.call("atk") + g.call("spd") * 0.5
		"maze":       return g.call("spd") + (g.call("atk") + g.call("def") + g.call("hp_stat")) * 0.4
		"ghost_snap": return (g.call("atk") + g.call("def")) * 0.8 + g.call("spd") * 0.5
		"scare_off":  return g.call("atk") + g.call("def") * 0.6
		"wisp_float": return g.call("spd") + (g.call("def") + g.call("atk") + g.call("hp_stat")) * 0.4
		"pumpkin_toss": return (g.call("atk") + g.call("spd")) * 0.8 + (g.call("def") + g.call("hp_stat")) * 0.4
		"boo_reflex": return g.call("spd") * 1.2 + g.call("def") * 0.5
		"bat_dodge":  return g.call("spd") + (g.call("def") + g.call("atk") + g.call("hp_stat")) * 0.5
		"lantern_memory": return g.call("hp_stat") + (g.call("spd") + g.call("def")) * 0.5
		"beauty":     return (g.call("atk") + g.call("def") + g.call("spd") + g.call("hp_stat")) * 0.75 + g.call("stars")
	return g.call(event) * 2.0 + g.call("stars")   # stat contests

# The rating as 1–3 stars: where it falls between the weakest and strongest
# spirit possible for this event (every stat tier 1…6, 0…3 stars).
static func fit_stars(event: String, s: Dictionary) -> int:
	var lo := INF
	var hi := -INF
	for mask in 32:   # every corner of the stat box
		var probe := {}
		var k := 0
		for stat in ["atk", "def", "spd", "hp_stat"]:
			probe[stat] = 6 if mask & (1 << k) else 1
			k += 1
		probe["stars"] = 3 if mask & 16 else 0
		var r := rating(event, probe)
		lo = minf(lo, r)
		hi = maxf(hi, r)
	var f := (rating(event, s) - lo) / maxf(0.001, hi - lo)
	return 3 if f >= 0.6 else (2 if f >= 0.3 else 1)

static func star_text(n: int) -> String:
	return "★".repeat(n) + "☆".repeat(3 - n)

func _best_index(team: Array) -> int:
	var best := 0
	for i in team.size():
		if rating(_event, team[i]) > rating(_event, team[best]):
			best = i
	return best

func _unhandled_key_input(ev: InputEvent) -> void:
	if not visible:
		return
	if Controls.confirm_pressed(ev) and not _next.disabled and _phase != 2:
		get_viewport().set_input_as_handled()
		_on_next()
		return
	# 1–6 pick for the first human who hasn't picked yet
	var n := Controls.number_pressed(ev)
	if _phase == 1 and n >= 0:
		for i in GameState.players.size():
			if not GameState.players[i].is_cpu and n < _chips[i].size():
				get_viewport().set_input_as_handled()
				_on_chip_picked(_chips[i][n], i)
				return

# ─── Step 2: the event ────────────────────────────────────────────────────────
func _start_event() -> void:
	_phase = 2
	_next.disabled = true
	UIKit.clear(_body)
	_center.hide()      # the game has the screen to itself
	BattleArena.board_ui_shown(get_tree(), false)
	var entries: Array = []
	var idxs: Array = _picks.keys()
	idxs.sort()
	for i in idxs:
		var p: PlayerData = GameState.players[i]
		entries.append({"idx": i, "spirit": _picks[i], "human": not p.is_cpu, "color": p.color, "name": p.player_name,
			"runners": _runners.get(i, [_picks[i]])})
	if _event == "spd":
		_game = preload("res://Scenes/UI/Competition/RelayRaceGame.gd").new()
	elif _is_game():
		_game = GAMES[_event]["script"].new()
	else:
		_game = preload("res://Scenes/UI/Competition/StatContestGame.gd").new()
		_game.stat = _event
		_game.label = CONTESTS[_event]["label"]
	_game.title = event_name(_event).get_slice(" ", 1) + " " + event_name(_event).get_slice(" ", 2)
	_game.place = _place
	_game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_game)
	_game.setup(entries)
	_game.finished.connect(func(r):
		_ranks = r
		_show_podium())

# ─── Step 3: podium (revealed 3rd → 2nd → 1st) ────────────────────────────────
func _show_podium() -> void:
	_phase = 3
	_title.text = "🏆 Winners!"
	_hint.text = ""
	_tip.hide()
	_next.text = "OK"
	_next.disabled = true
	var record := _game.beat_record()
	_game.queue_free()
	_center.show()
	BattleArena.board_ui_shown(get_tree(), true)
	UIKit.clear(_body)
	var rows: Array = []
	for rank in mini(Balance.PODIUM_POINTS.size(), _ranks.size()):
		var i: int = _ranks[rank]
		var p: PlayerData = GameState.players[i]
		var pts: int = Balance.PODIUM_POINTS[rank]
		var row := UIKit.hbox(10)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(UIKit.label(MEDALS[rank], 30))
		var chip := CompChips.SpiritChip.new(_picks[i])
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(chip)
		var l := UIKit.label("%s's %s   +%d points!" % [p.player_name, _picks[i]["name"], pts], 18, p.color)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		row.modulate.a = 0.0
		_body.add_child(row)
		rows.append([row, i, pts])
	if _ranks.is_empty():
		_body.add_child(UIKit.label("No winners this time!", 18))
	# reveal from 3rd up to 1st, awarding as each appears (kept brisk)
	for k in range(rows.size() - 1, -1, -1):
		await get_tree().create_timer(0.35).timeout
		if not visible:
			return
		var row: Control = rows[k][0]
		row.modulate.a = 1.0
		Juice.pop(row, 1.12, 0.3)
		Sfx.play("win" if k == 0 else "points")
		GameState.award_points(rows[k][1], rows[k][2])
	if record and not _ranks.is_empty():
		await get_tree().create_timer(0.3).timeout
		GameState.award_points(_ranks[0], Balance.RECORD_BONUS)
		var rec := UIKit.label("🎉 NEW RECORD!  %s gets +%d bonus points!" % [GameState.players[_ranks[0]].player_name,
			Balance.RECORD_BONUS], 18, UIKit.GOLD)
		rec.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_body.add_child(rec)
		Juice.pop(rec)
	_next.disabled = false
