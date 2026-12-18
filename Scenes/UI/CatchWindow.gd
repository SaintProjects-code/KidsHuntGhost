extends MenuWindow
## The wild-ghost CATCH, a dice roll:
##   pick which Lantern cards to spend (click them, or press 1–7) — each adds
##   dice to your 1 free die — then ROLL. Add the dice up; reach the target and
##   it's caught. Two tries: a miss raises the target, a second miss and it
##   flees. A Soul Lantern is a sure catch. Your chance is shown before you roll.
##   Or fight it 1v1 with your lead first (once per ghost): see EncounterController.
## present(idx, spirit, already_fought); emits done("caught" | "fled" | "left" | "fight").
## CPU catches play themselves in the same window.

signal done(outcome: String)

const CARD := Vector2(60, 82)

var _idx := -1
var _spirit: Dictionary
var _cpu := false
var _busy := false
var _over := false
var _picked: Array = []   # Lantern cards chosen for the next roll
var _title: Label
var _sprite: TextureRect
var _info: Label
var _target_lbl: Label
var _cards_row: HBoxContainer
var _odds: Label
var _roll_row: HBoxContainer
var _dice_row: HBoxContainer
var _sum: Label
var _result: Label
var _roll_btn: Button
var _fight_btn: Button
var _leave_btn: Button
var _tags: HBoxContainer
var _tries: HBoxContainer
var _meter: ProgressBar
var _pct: Label

func _ready() -> void:
	var col := _init_window(620, 0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	var head := UIKit.hbox(10)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(head)
	head.add_child(_icon("ghost", 28, UIKit.GOLD))
	_title = _title_label("", 26)
	head.add_child(_title)
	# the ghost on a glowing platform, its facts and odds beside it
	var top := UIKit.hbox(18)
	col.add_child(top)
	var stage := Control.new()
	stage.custom_minimum_size = Vector2(180, 150)
	stage.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(stage)
	var plat := Panel.new()
	var psb := UIKit.box(Color("2a1f55"), 60, 2, Color(0.6, 0.48, 1.0, 0.55))
	psb.shadow_color = Color(0.54, 0.42, 1.0, 0.45)
	psb.shadow_size = 14
	plat.add_theme_stylebox_override("panel", psb)
	plat.position = Vector2(18, 104)
	plat.size = Vector2(144, 26)
	stage.add_child(plat)
	_sprite = UIKit.sprite(null, Vector2(116, 116))
	_sprite.position = Vector2(32, 16)
	_sprite.size = Vector2(116, 116)
	stage.add_child(_sprite)
	var facts := UIKit.vbox(6)
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(facts)
	_tags = UIKit.hbox(6)
	facts.add_child(_tags)
	var trow := UIKit.hbox(8)
	facts.add_child(trow)
	_target_lbl = UIKit.label("", 18)
	_target_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trow.add_child(_target_lbl)
	var tl := UIKit.label("Tries", 13, Color(0.78, 0.75, 0.92))
	tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	trow.add_child(tl)
	_tries = UIKit.hbox(2)
	trow.add_child(_tries)
	var mrow := UIKit.hbox(10)
	facts.add_child(mrow)
	_meter = ProgressBar.new()
	_meter.show_percentage = false
	_meter.custom_minimum_size = Vector2(0, 14)
	_meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_meter.add_theme_stylebox_override("background", UIKit.box(Color("0d0a18"), 7, 1, Color(1, 1, 1, 0.2)))
	_meter.add_theme_stylebox_override("fill", UIKit.box(Color("ffb02e"), 7))
	mrow.add_child(_meter)
	_pct = UIKit.label("", 22, UIKit.GOLD)
	_pct.custom_minimum_size.x = 64
	_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mrow.add_child(_pct)
	_odds = UIKit.label("", 13, Color(0.78, 0.75, 0.92))
	facts.add_child(_odds)
	var lrow := UIKit.hbox(8)
	facts.add_child(lrow)
	var al := UIKit.label("Add\nlanterns:", 13, Color(0.78, 0.75, 0.92))
	al.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lrow.add_child(al)
	_cards_row = UIKit.hbox(6)
	_cards_row.custom_minimum_size.y = CARD.y + 8
	lrow.add_child(_cards_row)
	# the dice and the result line only take room once there's something to show
	# (they used to leave a big empty gap above the buttons)
	_roll_row = UIKit.hbox(16)
	_roll_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_roll_row.custom_minimum_size.y = 60
	col.add_child(_roll_row)
	_dice_row = UIKit.hbox(10)
	_roll_row.add_child(_dice_row)
	_sum = UIKit.label("", 22)
	_sum.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_roll_row.add_child(_sum)
	_result = UIKit.wrap_label("", 17, 580)
	col.add_child(_result)
	var actions := UIKit.hbox(10)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(actions)
	_roll_btn = _button("Roll!", _roll, 50, "gold")
	_roll_btn.custom_minimum_size.x = 240
	_with_icon(_roll_btn, "dice-six-faces-four")
	for st in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		_roll_btn.add_theme_color_override(st, Color(0.18, 0.1, 0.02))
	actions.add_child(_roll_btn)
	_fight_btn = _button("Fight 1v1", _fight, 50, "primary")
	_fight_btn.custom_minimum_size.x = 190
	_with_icon(_fight_btn, "sword-clash")
	actions.add_child(_fight_btn)
	_leave_btn = _button("Leave", func(): _finish("left"), 50)
	_leave_btn.custom_minimum_size.x = 130
	_with_icon(_leave_btn, "run")
	actions.add_child(_leave_btn)
	EventBus.catch_succeeded.connect(_on_succeeded)
	EventBus.catch_failed.connect(_on_failed)
	hide()

func _player() -> PlayerData:
	return GameState.players[_idx]

func present(idx: int, spirit: Dictionary, already_fought: bool = false) -> void:
	_idx = idx
	_spirit = spirit
	_cpu = _player().is_cpu
	_fight_btn.visible = not already_fought
	_busy = false
	_over = false
	_picked = []
	_result.text = ""
	_result.hide()
	_sum.text = ""
	UIKit.clear(_dice_row)
	_roll_row.hide()
	_sprite.texture = SpiritsData.sprite_tex(spirit.get("name", ""), "front")
	_sprite.modulate = Color.WHITE
	_sprite.scale = Vector2.ONE
	_sprite.rotation = 0.0
	_title.text = "A wild %s appeared!" % spirit.get("name", "?")
	UIKit.clear(_tags)
	for t in [String(spirit.get("type", "")), String(spirit.get("type2", ""))]:
		if t != "":
			_tags.add_child(_tag(t.to_upper(), SpiritsData.type_color(t)))
	_tags.add_child(_tag("Stage %d" % int(spirit.get("stage", 1)), Color(0, 0, 0, 0.35)))
	if spirit.get("_lured", false):
		_tags.add_child(_tag("Lured +%d" % Balance.CATCH_LURE_BONUS, Color("b05a9a")))
	_refresh()
	if _cpu:
		_cpu_run()

func _refresh() -> void:
	var tries := Balance.CATCH_THROWS - int(_spirit.get("catch_fails", 0))
	var need_dice := CatchSystem.min_dice(_spirit)
	_target_lbl.text = "Roll %d+ to catch it%s" % [
		CatchSystem.target_for(_spirit) - CatchSystem.bonus_for(_spirit),
		"  (needs %d+ dice)" % need_dice if need_dice > 1 else ""]
	UIKit.clear(_tries)
	for k in Balance.CATCH_THROWS:
		_tries.add_child(_icon("lantern-flame", 20, UIKit.GOLD if k < tries else Color(1, 1, 1, 0.2)))
	UIKit.clear(_cards_row)
	var lanterns: Array = _player().inventory.lanterns()
	var claimed := _picked.duplicate()
	for key in lanterns:
		var cv := CardView.new(key, CARD)
		cv.armed = claimed.has(key)
		if cv.armed:
			claimed.erase(key)
		cv.disabled = _cpu or _busy or _over
		cv.pressed.connect(_toggle.bind(key, cv))
		_cards_row.add_child(cv)
	if lanterns.is_empty():
		_cards_row.add_child(UIKit.label("none: you roll just the free dice", 13))
	var dice := CatchSystem.dice_for(_picked, _spirit)
	var free := 2 if _spirit.get("_beaten", false) else 1
	var sure := CatchSystem.is_sure(_picked)
	var pct := 100 if sure else CatchSystem.chance(_spirit, _picked)
	_meter.value = pct
	_pct.text = "%d%%" % pct
	if sure:
		_odds.text = "Soul Lantern: a sure catch!"
	else:
		_odds.text = "%d %s: %d free%s%s" % [dice, "die" if dice == 1 else "dice", free,
			(" + %d from Lanterns" % (dice - free)) if dice > free else "",
			"  (+1 for winning the fight)" if free > 1 else ""]
	_roll_btn.text = ("Catch!" if sure else "Roll %d %s" % [dice, "die" if dice == 1 else "dice"])
	_roll_btn.disabled = _cpu or _busy or _over
	_fight_btn.disabled = _cpu or _busy or _over or _player().living_team().is_empty()
	_leave_btn.disabled = _cpu or _busy or _over

func _fight() -> void:
	if not (_busy or _over):
		_finish("fight")

func _toggle(key: String, cv: CardView) -> void:
	if _busy or _over:
		return
	if cv.armed:
		_picked.erase(key)
	else:
		_picked.append(key)
	Sfx.play("card", 1.2)
	_refresh()

func _roll() -> void:
	if _busy or _over:
		return
	_busy = true
	var used := _picked.duplicate()
	_picked = []
	for k in used:
		CardSystem.remove(_idx, k)   # Lanterns are spent, hit or miss
	_refresh()
	Sfx.play("whoosh")
	var total := 0
	UIKit.clear(_dice_row)
	_roll_row.show()
	if not CatchSystem.is_sure(used):
		var dice: Array = []
		var faces: Array = []
		for d in CatchSystem.dice_for(used, _spirit):
			var die := DiceView.new(54)
			_dice_row.add_child(die)
			dice.append(die)
			faces.append(randi_range(1, 6))
			total += faces.back()
		await get_tree().process_frame
		for k in dice.size() - 1:
			dice[k].roll(faces[k], 0.8)
		await dice.back().roll(faces.back(), 0.8)
		var bonus := CatchSystem.bonus_for(_spirit)
		_sum.text = "%s%s = %d   vs   %d" % [" + ".join(faces.map(func(f): return str(f))),
			(" + %d lure" % bonus) if bonus > 0 else "", total + bonus, CatchSystem.target_for(_spirit)]
		Juice.pop(_sum)
	for k in 3:   # the lantern's glow pulls at the ghost…
		Sfx.play("wobble", 1.0 + k * 0.08)
		_sprite.pivot_offset = _sprite.size * 0.5
		var tw := _sprite.create_tween()
		tw.tween_property(_sprite, "rotation", 0.25, 0.08)
		tw.tween_property(_sprite, "rotation", -0.25, 0.12)
		tw.tween_property(_sprite, "rotation", 0.0, 0.08)
		await tw.finished
		await get_tree().create_timer(0.1).timeout
	_spirit["_roll"] = total
	EventBus.catch_attempted.emit(_idx, _spirit, used)

func _on_succeeded(idx: int, spirit: Dictionary) -> void:
	if not visible or idx != _idx or spirit != _spirit:
		return
	_over = true
	Sfx.play("caught")
	var tw := _sprite.create_tween().set_parallel(true)
	tw.tween_property(_sprite, "scale", Vector2(0.2, 0.2), 0.25)
	tw.tween_property(_sprite, "modulate", Color(1.5, 1.5, 2.0, 0.0), 0.25)
	var where := "sent to the Spirit Box (team full)" if _player().pc.has(spirit) else "caught"
	_result.text = "Gotcha! %s was %s!" % [spirit.get("name", "?"), where]
	_result.show()
	_result.add_theme_color_override("font_color", UIKit.GOOD)
	_refresh()
	await get_tree().create_timer(1.3).timeout
	_finish("caught")

func _on_failed(idx: int, s: Dictionary) -> void:
	if not visible or idx != _idx or s != _spirit:
		return
	Sfx.play("escape")
	Juice.shake(_sprite, 10.0)
	_busy = false
	_result.add_theme_color_override("font_color", UIKit.BAD)
	_result.show()
	if int(s.get("catch_fails", 0)) >= Balance.CATCH_THROWS:
		_over = true
		_result.text = "Oh no! %s slipped away into the mist!" % _spirit.get("name", "?")
		_refresh()
		var tw := _sprite.create_tween().set_parallel(true)
		tw.tween_property(_sprite, "modulate:a", 0.0, 0.6)
		await get_tree().create_timer(1.3).timeout
		_finish("fled")
		return
	_result.text = "Missed! Target +%d — one more try." % Balance.CATCH_FAIL_PENALTY
	_refresh()

func _finish(outcome: String) -> void:
	_over = true
	if outcome == "fled" or outcome == "left":
		EventBus.log_entry.emit(_idx, "The wild %s got away." % _spirit.get("name", "?") if outcome == "fled"
			else "%s leaves the wild %s alone." % [_player().player_name, _spirit.get("name", "?")], "#aaaaaa")
	done.emit(outcome)

# ── CPU ───────────────────────────────────────────────────────────────────────

# CPU: a Soul Lantern for legendaries; otherwise the fewest Lanterns that give
# good odds (all of them if it never gets there).
func _cpu_pick() -> Array:
	var lanterns: Array = _player().inventory.lanterns()
	if lanterns.has("soul_lantern") and SpiritsData.is_legendary(String(_spirit.get("name", ""))):
		return ["soul_lantern"]
	var pool: Array = lanterns.filter(func(k): return k != "soul_lantern")
	pool.sort_custom(func(a, b): return CardsData.card(a)["dice"] < CardsData.card(b)["dice"])
	var pick: Array = []
	for k in pool:
		if CatchSystem.chance(_spirit, pick) >= 65:
			break
		pick.append(k)
	return pick

func _cpu_run() -> void:
	await get_tree().process_frame   # present() runs before UIManager shows us
	while visible and not _over:
		await get_tree().create_timer(1.0).timeout
		if _over or not visible:
			return
		_picked = _cpu_pick()
		if CatchSystem.chance(_spirit, _picked) <= 0:
			_finish("left")   # out of reach with these Lanterns: keep them for later
			return
		_refresh()
		await get_tree().create_timer(0.7).timeout
		await _roll()
		while _busy and visible and not _over:
			await get_tree().process_frame

func _unhandled_key_input(ev: InputEvent) -> void:
	if not visible or _cpu or _busy or _over:
		return
	if Controls.confirm_pressed(ev):
		get_viewport().set_input_as_handled()
		_roll()
		return
	var n := Controls.number_pressed(ev)
	if n >= 0 and n < _cards_row.get_child_count() and _cards_row.get_child(n) is CardView:
		get_viewport().set_input_as_handled()
		(_cards_row.get_child(n) as CardView).pressed.emit()

func _icon(name: String, px: int, tint: Color) -> TextureRect:
	var r := TextureRect.new()
	r.texture = CardsData.gi(name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.custom_minimum_size = Vector2(px, px)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.modulate = tint
	return r

func _tag(text: String, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.box(col, 6, 1, Color(1, 1, 1, 0.3), Vector2(9, 1)))
	p.add_child(UIKit.label(text, 13))
	return p

func _with_icon(b: Button, name: String) -> void:
	b.icon = CardsData.gi(name)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 22)
