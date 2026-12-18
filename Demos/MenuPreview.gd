extends Control
## PREVIEW ONLY (the real menu is unchanged): a red / orange / black main menu
## with a moonlit haunted sky, drifting fog, embers, floating spirits, a
## flickering title and bouncy glowing buttons. Args after "--": shot=1

const BLACK := Color("0c0707")
const BLOOD := Color("7a0f0f")
const RED := Color("c4261a")
const ORANGE := Color("ff7a1a")
const AMBER := Color("ffb347")
const CREAM := Color("ffe9cf")

# [normal, hover, pressed, border, text]
const KINDS := {
	"primary":   [Color("b8320f"), Color("dc4a16"), Color("8e2409"), Color("ffb347"), Color.WHITE],
	"secondary": [Color("1a0e0c"), Color("2c1611"), Color("120a08"), Color("ff7a1a", 0.75), CREAM],
	"gold":      [Color("ff8c1a"), Color("ffa53a"), Color("d86a08"), Color("fff0c0"), Color("2a0e02")],
}

var t := 0.0
var _sky: Control
var _title: Label
var _ghosts: Array = []
var _buttons: Array = []
var _win: PanelContainer

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = load("res://Scenes/Menu/MenuTheme.tres")
	_sky = Control.new()
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sky)
	_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky.draw.connect(_draw_sky)
	for i in 4:
		var s: Dictionary = SpiritsData.random_spirit(1)
		var r := UIKit.sprite(SpiritsData.sprite_tex(String(s.get("name", ""))), Vector2(84, 84))
		r.modulate = Color(1, 0.85, 0.8, 0.8)
		add_child(r)
		_ghosts.append([r, randf() * TAU, 0.6 + randf() * 0.5, Vector2(0.08 + i * 0.25 + randf() * 0.06, 0.3 + randf() * 0.25)])
	_title = Label.new()
	_title.text = "Kids Hunt Ghost"
	_title.add_theme_font_size_override("font_size", 72)
	_title.add_theme_color_override("font_color", ORANGE)
	_title.add_theme_color_override("font_outline_color", BLACK)
	_title.add_theme_constant_override("outline_size", 14)
	_title.add_theme_color_override("font_shadow_color", Color(RED, 0.8))
	_title.add_theme_constant_override("shadow_offset_y", 6)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title)
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.position = Vector2(0, 70)
	_title.size = Vector2(1152, 100)
	var sub := UIKit.label("🎃  A Spooky Spirit Adventure  🎃", 22, AMBER)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(0, 168)
	sub.size = Vector2(1152, 34)
	add_child(sub)
	var col := UIKit.vbox(14)
	col.position = Vector2(416, 250)
	col.custom_minimum_size.x = 320
	add_child(col)
	for b in [["▶  Continue", "gold", 58], ["✦  New Game", "primary", 54], ["⚙  Settings", "secondary", 44], ["📖  How to Play", "secondary", 44]]:
		var btn := _button(b[0], b[1], b[2])
		col.add_child(btn)
		if b[0].contains("Settings"):
			btn.pressed.connect(func(): _win.visible = not _win.visible)
	_build_window()
	_win.visible = "shot=1" in OS.get_cmdline_user_args()
	if "shot=1" in OS.get_cmdline_user_args():
		_shots()

func _button(text: String, kind: String, h: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, h)
	b.pivot_offset = Vector2(160, h / 2.0)
	var c: Array = KINDS[kind]
	for st in ["normal", "hover", "pressed"]:
		var sb := UIKit.box(c[["normal", "hover", "pressed"].find(st)], 14, 2, c[3], Vector2(20, 4))
		sb.border_width_bottom = 2 if st == "pressed" else 5
		sb.shadow_color = Color(ORANGE, 0.45) if st == "hover" else Color(0, 0, 0, 0.5)
		sb.shadow_size = 14 if st == "hover" else 4
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_size_override("font_size", 22 if h > 50 else 18)
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, c[4])
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_entered.connect(func(): create_tween().tween_property(b, "scale", Vector2(1.06, 1.06), 0.12).set_trans(Tween.TRANS_BACK))
	b.mouse_exited.connect(func(): create_tween().tween_property(b, "scale", Vector2.ONE, 0.12))
	_buttons.append(b)
	return b

func _build_window() -> void:
	_win = PanelContainer.new()
	_win.add_theme_stylebox_override("panel", UIKit.box(Color(0.06, 0.03, 0.03, 0.96), 16, 3, Color(ORANGE, 0.8), Vector2(24, 18)))
	_win.position = Vector2(760, 250)
	_win.custom_minimum_size = Vector2(340, 0)
	add_child(_win)
	var v := UIKit.vbox(10)
	_win.add_child(v)
	var h := UIKit.label("⚙ Settings", 26, ORANGE)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	var row := UIKit.hbox(10)
	row.add_child(UIKit.label("Sound", 18, CREAM))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.value = 70
	bar.custom_minimum_size = Vector2(180, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", UIKit.box(Color("2a1210"), 7))
	bar.add_theme_stylebox_override("fill", UIKit.box(ORANGE, 7))
	row.add_child(bar)
	row.add_child(UIKit.label("70%", 18, AMBER))
	v.add_child(row)
	var note := UIKit.label("A sample pop-up window in the new colors.", 14, Color(CREAM, 0.6))
	v.add_child(note)
	var done := _button("Done", "primary", 40)
	done.custom_minimum_size.x = 160
	done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(done)
	done.pressed.connect(func(): _win.hide())

func _process(d: float) -> void:
	t += d
	var flick := 0.85 + 0.15 * sin(t * 9.0) * sin(t * 3.7)
	_title.add_theme_color_override("font_color", ORANGE.lerp(AMBER, 0.5 + 0.5 * sin(t * 1.6)) * Color(flick, flick, flick))
	_title.position.y = 70 + sin(t * 1.2) * 5.0
	for i in _buttons.size():
		var b: Button = _buttons[i]
		if b.scale.x < 1.01:
			b.rotation = sin(t * 1.5 + i) * 0.006
	for g in _ghosts:
		var r: TextureRect = g[0]
		var base: Vector2 = g[3] * size
		r.position = base + Vector2(sin(t * 0.4 * g[2] + g[1]) * 60.0, sin(t * g[2] + g[1]) * 16.0)
		r.modulate.a = 0.45 + 0.3 * sin(t * 0.8 + g[1])
		r.flip_h = cos(t * 0.4 * g[2] + g[1]) < 0
	_sky.queue_redraw()

func _draw_sky() -> void:
	var s := size
	var bands := 24
	for i in bands:
		var k := float(i) / bands
		_sky.draw_rect(Rect2(0, s.y * k, s.x, s.y / bands + 1), Color("070404").lerp(Color("3a0b08"), pow(k, 1.6)))
	# moon with a soft orange halo
	var m := Vector2(s.x * 0.82, s.y * 0.2)
	for i in 10:
		_sky.draw_circle(m, 70.0 + i * 14.0, Color(1.0, 0.45, 0.1, 0.035))
	_sky.draw_circle(m, 62.0, Color("ffcf7a"))
	_sky.draw_circle(m + Vector2(-18, -10), 12.0, Color("f2b45e"))
	_sky.draw_circle(m + Vector2(20, 16), 8.0, Color("f2b45e"))
	# bats crossing the moon
	for i in 3:
		var p := Vector2(fmod(t * (40.0 + i * 18.0) + i * 260.0, s.x + 200.0) - 100.0, s.y * (0.16 + i * 0.07) + sin(t * 3.0 + i) * 10.0)
		var w := 10.0 + 6.0 * sin(t * 14.0 + i)
		_sky.draw_colored_polygon(PackedVector2Array([p, p + Vector2(-18, -w), p + Vector2(-8, 2), p + Vector2(8, 2), p + Vector2(18, -w)]), BLACK)
	# far and near hills with bare trees and a haunted house
	_hill(s, 0.74, Color("1c0a08"), 0.7)
	_house(Vector2(s.x * 0.16, s.y * 0.72))
	_hill(s, 0.84, Color("0e0505"), 1.3)
	for x in [0.05, 0.3, 0.62, 0.9, 0.97]:
		_tree(Vector2(s.x * x, s.y * 0.86), 1.0 + fmod(x * 7.0, 0.5))
	# fog
	for i in 6:
		var y := s.y * (0.7 + i * 0.05)
		var x := fmod(t * (12.0 + i * 6.0) + i * 380.0, s.x + 900.0) - 700.0
		for j in 9:
			_sky.draw_circle(Vector2(x + j * 90.0, y + sin(j * 1.7 + i) * 8.0), 48.0 + 12.0 * sin(j * 2.3 + i), Color(1.0, 0.85, 0.8, 0.014))
	# embers
	for i in 50:
		var sx := fmod(i * 97.3, 1.0) if false else fposmod(sin(i * 12.9) * 437.5, 1.0)
		var sp := 0.03 + fposmod(sin(i * 4.1) * 91.3, 1.0) * 0.05
		var p := Vector2(sx * s.x + sin(t + i) * 12.0, s.y - fposmod(t * sp * s.y + i * 37.0, s.y))
		var a := 0.3 + 0.4 * sin(t * 3.0 + i)
		_sky.draw_circle(p, 2.0, Color(1.0, 0.55, 0.15, a))
		_sky.draw_circle(p, 5.0, Color(1.0, 0.4, 0.1, a * 0.2))
	# pumpkins on the hill
	for px in [0.24, 0.71, 0.8]:
		_pumpkin(Vector2(s.x * px, s.y * 0.9), 0.8 + 0.2 * sin(t * 6.0 + px * 10.0))

func _hill(s: Vector2, y: float, col: Color, wob: float) -> void:
	var pts := PackedVector2Array([Vector2(0, s.y)])
	for i in 25:
		var x := s.x * i / 24.0
		pts.append(Vector2(x, s.y * y + sin(i * 0.7 * wob + wob) * 22.0 + sin(i * 1.9) * 8.0))
	pts.append(Vector2(s.x, s.y))
	_sky.draw_colored_polygon(pts, col)

func _tree(p: Vector2, k: float) -> void:
	var c := Color("070303")
	_sky.draw_line(p, p + Vector2(0, -120) * k, c, 10 * k)
	for b in [[-0.6, 70, 50], [0.5, 90, 45], [-0.3, 105, 35], [0.8, 60, 40]]:
		var from: Vector2 = p + Vector2(0, -b[1]) * k
		var to: Vector2 = from + Vector2(sin(b[0]), -cos(b[0])).rotated(sin(t * 0.8 + b[1]) * 0.03) * b[2] * k
		_sky.draw_line(from, to, c, 4 * k)
		_sky.draw_line(to, to + Vector2(b[0] * 20, -14) * k, c, 2 * k)

func _house(p: Vector2) -> void:
	var c := Color("120606")
	_sky.draw_rect(Rect2(p + Vector2(-60, -90), Vector2(120, 90)), c)
	_sky.draw_colored_polygon(PackedVector2Array([p + Vector2(-75, -88), p + Vector2(0, -150), p + Vector2(75, -88)]), c)
	_sky.draw_rect(Rect2(p + Vector2(30, -170), Vector2(18, 50)), c)
	var glow := Color(1.0, 0.65, 0.2, 0.6 + 0.35 * sin(t * 7.0) * sin(t * 2.3))
	_sky.draw_rect(Rect2(p + Vector2(-40, -70), Vector2(20, 24)), glow)
	_sky.draw_rect(Rect2(p + Vector2(20, -70), Vector2(20, 24)), glow)
	_sky.draw_rect(Rect2(p + Vector2(-8, -122), Vector2(16, 16)), glow)

func _pumpkin(p: Vector2, glow: float) -> void:
	_sky.draw_circle(p, 30.0, Color(1.0, 0.5, 0.1, 0.12 * glow))
	for dx in [-12, 12, 0]:
		_sky.draw_circle(p + Vector2(dx, 0), 15.0, Color("e8650f") if dx == 0 else Color("c9520b"))
	_sky.draw_rect(Rect2(p + Vector2(-2, -20), Vector2(4, 7)), Color("3a2a12"))
	var eye := Color(1.0, 0.85, 0.3, glow)
	_sky.draw_colored_polygon(PackedVector2Array([p + Vector2(-10, -4), p + Vector2(-4, -4), p + Vector2(-7, -10)]), eye)
	_sky.draw_colored_polygon(PackedVector2Array([p + Vector2(4, -4), p + Vector2(10, -4), p + Vector2(7, -10)]), eye)
	_sky.draw_rect(Rect2(p + Vector2(-9, 3), Vector2(18, 4)), eye)

func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/fallshots")
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/fallshots/menu.png")
	print("SHOT menu")
	get_tree().quit()
