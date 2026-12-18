extends MenuWindow
## Town hub: challenge the gym, shop, the Spirit Box, set out on the Spectral
## Trail (3+ badges), or leave. present(player_index, city);
## emits chose("gym" | "shop" | "pc" | "trail" | "leave"). Keys 1–5 pick.

signal chose(action: String)

var _title: Label
var _buttons: VBoxContainer
var _host: TextureRect

const ROW := {   # action: [icon, colour]
	"gym": ["crossed-swords", Color("d9592a")], "shop": ["shop", Color("2f7fd0")],
	"pc": ["wooden-crate", Color("7a4ad0")], "trail": ["ghost", Color("2b8c9a")],
	"leave": ["exit-door", Color("352c58")],
}

func _ready() -> void:
	var col := _init_window(520, 0)
	# header: the Warden's spirit in a ring + the town name
	var head := UIKit.hbox(14)
	col.add_child(head)
	var ring := PanelContainer.new()
	ring.add_theme_stylebox_override("panel", UIKit.box(Color("1a1330"), 40, 2, Color("ff8a2a")))
	ring.custom_minimum_size = Vector2(76, 76)
	head.add_child(ring)
	_host = UIKit.sprite(null, Vector2(70, 70))
	_host.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ring.add_child(_host)
	_title = _title_label("Town", 28)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_title)
	_buttons = UIKit.vbox(8)
	_buttons.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_buttons)
	hide()

func present(player_index: int, city: String) -> void:
	var p: PlayerData = GameState.players[player_index]
	var gym: Dictionary = GameData.gym_for_city(city)
	_title.text = _town_name(city, gym)
	var team: Array = gym.get("team", [])
	var ace: Dictionary = {}
	for m in team:
		if ace.is_empty() or int(m.get("stars", 0)) > int(ace.get("stars", 0)):
			ace = m
	_host.texture = SpiritsData.sprite_tex(String(ace.get("name", "")), "front") if not ace.is_empty() else null
	UIKit.clear(_buttons)
	var options: Array = []
	if not p.progress.badges.get(gym.get("badge", ""), false):
		options.append(["Challenge the Warden", "%d %s spirits · win: badge, +%d pts, +%d gold" % [
			team.size(), gym.get("type", ""), Balance.PTS_GYM, Balance.GOLD_GYM], "gym"])
	else:
		var got := UIKit.label("✓ %s earned" % GameData.badge_name(gym["badge"]), 18, UIKit.GOOD)
		got.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_buttons.add_child(got)
	options.append(["Shop", "Lanterns + today's cards · your hand %d/%d" % [p.inventory.hand.size(), Balance.HAND_SIZE], "shop"])
	options.append(["Spirit Box", "Swap team spirits · %d stored" % p.pc.size(), "pc"])
	if p.progress.badge_count() >= GameState.trail_badges:
		options.append(["Spectral Trail", "Set out on the final trail", "trail"])
	options.append(["Leave", "Back to the road", "leave"])
	for i in options.size():
		_buttons.add_child(_row(i + 1, options[i][0], options[i][1], options[i][2]))
	Juice.pop(panel, 1.04)

func _town_name(city: String, gym: Dictionary) -> String:
	var board := get_tree().current_scene
	if board and board.get("graph") and board.graph.has_method("label"):
		var s := String(board.graph.label(city))
		if s != "":
			return s
	return String(gym.get("name", "Town"))

# A tall coloured button: icon tile, title, a short line under it, key chip.
# (The line is also the tooltip, which the phone shows under the button.)
func _row(n: int, title: String, sub: String, action: String) -> Button:
	var spec: Array = ROW.get(action, ROW["leave"])
	var col: Color = spec[1]
	var b := Button.new()
	b.text = title
	b.tooltip_text = sub
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 60)
	b.focus_mode = Control.FOCUS_NONE
	var border := Color("8a7fc0") if action == "leave" else UIKit.GOLD
	for st in ["normal", "hover", "pressed", "disabled"]:
		var c := col.lightened(0.12) if st == "hover" else (col.darkened(0.15) if st == "pressed" else col)
		if st == "disabled":
			c = Color(0.3, 0.28, 0.4, 0.8)
		var sb := UIKit.box(c, 12, 2, border)
		sb.border_width_bottom = 4
		sb.content_margin_left = 66
		sb.content_margin_bottom = 20
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.pressed.connect(func(): chose.emit(action))
	# icon tile
	var tile := Panel.new()
	tile.add_theme_stylebox_override("panel", UIKit.box(Color(0, 0, 0, 0.28), 9))
	tile.position = Vector2(10, 8)
	tile.size = Vector2(42, 42)
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(tile)
	var ic := TextureRect.new()
	ic.texture = CardsData.gi(String(spec[0]))
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.position = Vector2(8, 8)
	ic.size = Vector2(26, 26)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(ic)
	# the short line
	var line := UIKit.label(sub, 13, Color(1, 1, 1, 0.85))
	line.position = Vector2(66, 32)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(line)
	# key chip on the right
	var key := PanelContainer.new()
	key.add_theme_stylebox_override("panel", UIKit.box(Color("120d24"), 6, 1, Color(1, 1, 1, 0.3), Vector2(7, 0)))
	key.anchor_left = 1.0; key.anchor_right = 1.0
	key.offset_left = -38; key.offset_right = -12; key.offset_top = 17; key.offset_bottom = 41
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kl := UIKit.label(str(n), 14, UIKit.GOLD)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.add_child(kl)
	b.add_child(key)
	return b

# Spectator view for a CPU's visit: same menu, every button locked.
func present_cpu(player_index: int, city: String) -> void:
	present(player_index, city)
	_title.text += "  (%s visits)" % GameState.players[player_index].player_name
	for c in _buttons.get_children():
		if c is Button:
			c.disabled = true

func _unhandled_key_input(ev: InputEvent) -> void:
	if not visible:
		return
	var buttons: Array = _buttons.get_children().filter(func(c): return c is Button and not c.disabled)
	var n := Controls.number_pressed(ev)
	if n >= 0 and n < buttons.size():
		get_viewport().set_input_as_handled()
		buttons[n].pressed.emit()
