extends Control
## Level-up moments in a window-sized square (the same size as the level
## reward window), over the dimmed board, shown on the owner's turn (BonusReward):
##   play_evolution(): the GBA-style "What? X is evolving!" — the sprite turns
##   white, flickers between the old and new shapes faster and faster, a white
##   flash, then the new form in colour and "Congratulations!".
##   play_level_up(): "X grew to Lv 2!" with the stat gains, GBA style.
## Click / any key moves on; it also moves on by itself (CPUs, phone players).

const SHADER := """
shader_type canvas_item;
uniform float white = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	COLOR = vec4(mix(c.rgb, vec3(1.0), white), c.a);
}
"""
const STAT_KEYS := ["hp", "atk", "def", "spd"]
const STAT_NAMES := {"hp": "HP", "atk": "ATK", "def": "DEF", "spd": "SPD"}

var _t := 0.0
var _glow := 0.0          # how bright the background rays are
var _pressed := false
var _old: TextureRect
var _new: TextureRect
var _flash: ColorRect
var _box: PanelContainer
var _text: Label
var _stats: PanelContainer
var _stat_grid: GridContainer
var _sparks: Array = []
var _frame: Control        # the square everything happens in
const FRAME := Vector2(440, 400)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)   # same dim as the other pop-ups
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame = Control.new()
	_frame.clip_contents = true
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.anchor_left = 0.5; _frame.anchor_right = 0.5
	_frame.anchor_top = 0.5; _frame.anchor_bottom = 0.5
	_frame.offset_left = -FRAME.x / 2; _frame.offset_right = FRAME.x / 2
	_frame.offset_top = -FRAME.y / 2; _frame.offset_bottom = FRAME.y / 2
	_frame.draw.connect(_draw_frame)
	add_child(_frame)
	var border := Panel.new()   # purple window border on top of everything
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	border.add_theme_stylebox_override("panel", UIKit.box(Color(0, 0, 0, 0), 14, 4, Color("8a6cff")))
	_old = _sprite_rect()
	_new = _sprite_rect()
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_flash)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# the GBA text box: white, dark outline, a coloured inner line
	_box = PanelContainer.new()
	_box.add_theme_stylebox_override("panel", UIKit.box(Color("fbf7ee"), 10, 3, Color("2b2340"), Vector2(6, 6)))
	_frame.add_child(_box)
	_box.anchor_left = 0.0
	_box.anchor_right = 1.0
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_left = 14
	_box.offset_right = -14
	_box.offset_top = -96
	_box.offset_bottom = -14
	var inner := PanelContainer.new()
	inner.add_theme_stylebox_override("panel", UIKit.box(Color(0, 0, 0, 0), 7, 2, Color("ff8a2a"), Vector2(12, 6)))
	_box.add_child(inner)
	_text = UIKit.label("", 19, Color("2b2340"))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(_text)
	# the level-up stat box (top right, like the GBA games)
	_stats = PanelContainer.new()
	_stats.add_theme_stylebox_override("panel", UIKit.box(Color("fbf7ee"), 10, 3, Color("2b2340"), Vector2(14, 10)))
	_frame.add_child(_stats)
	_stats.anchor_left = 1.0
	_stats.anchor_right = 1.0
	_stats.offset_left = -196
	_stats.offset_right = -16
	_stats.offset_top = 40
	_stat_grid = GridContainer.new()
	_stat_grid.columns = 3
	_stat_grid.add_theme_constant_override("h_separation", 14)
	_stat_grid.add_theme_constant_override("v_separation", 4)
	_stats.add_child(_stat_grid)
	_frame.add_child(border)
	border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func _sprite_rect() -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = Vector2(170, 170)
	r.pivot_offset = r.size * 0.5
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = SHADER
	r.material = m
	_frame.add_child(r)
	return r

func _place(r: TextureRect, at_x := 0.5) -> void:
	r.position = Vector2(FRAME.x * at_x, FRAME.y * 0.38) - r.size * 0.5

func _white(r: TextureRect, v: float) -> void:
	(r.material as ShaderMaterial).set_shader_parameter("white", v)

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		_pressed = true

func _unhandled_input(ev: InputEvent) -> void:
	if visible and ev is InputEventKey and ev.pressed:
		_pressed = true
		get_viewport().set_input_as_handled()

func _process(d: float) -> void:
	_t += d
	for s in _sparks:
		s[1] += d
	_sparks = _sparks.filter(func(s): return s[1] < 1.4)
	_frame.queue_redraw()

func _draw_frame() -> void:
	var f := _frame
	var s := FRAME
	f.draw_rect(Rect2(Vector2.ZERO, s), Color("0c0710"))
	var c := Vector2(s.x * 0.5, s.y * 0.38)
	# slow turning light rays behind the spirit
	for i in 16:
		var a := _t * 0.35 + i * TAU / 16.0
		var col := Color(1.0, 0.55, 0.15, 0.05 + 0.13 * _glow) if i % 2 == 0 else Color(0.6, 0.4, 1.0, 0.04 + 0.1 * _glow)
		f.draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a - 0.09) * 500.0, c + Vector2.from_angle(a + 0.09) * 500.0]), col)
	for k in 6:
		f.draw_circle(c, 100.0 - k * 15.0, Color(1.0, 0.7, 0.3, 0.035 + 0.05 * _glow))
	for sp in _sparks:
		var p: Vector2 = c + Vector2.from_angle(sp[0]) * (40.0 + sp[1] * 170.0)
		var al: float = 1.0 - sp[1] / 1.4
		f.draw_circle(p, 5.0 * al + 1.0, Color(1.0, 0.9, 0.5, al))

# Waits until clicked or `limit` seconds pass.
func _hold(limit: float) -> void:
	_pressed = false
	var start := Time.get_ticks_msec()
	while not _pressed and (Time.get_ticks_msec() - start) < limit * 1000.0:
		await get_tree().process_frame

func _sleep(sec: float) -> void:
	var start := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - start) < sec * 1000.0:
		await get_tree().process_frame

func _tween() -> Tween:
	var tw := create_tween()
	tw.set_process_mode(Tween.TWEEN_PROCESS_IDLE)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	return tw

# ── evolution ─────────────────────────────────────────────────────────────────

func play_evolution(old_name: String, new_name: String, quick: bool) -> void:
	show()
	_stats.hide()
	_glow = 0.0
	_old.texture = SpiritsData.sprite_tex(old_name, "front")
	_new.texture = SpiritsData.sprite_tex(new_name, "front")
	for r in [_old, _new]:
		_place(r)
		r.scale = Vector2.ONE
		_white(r, 0.0)
	_old.show()
	_new.hide()
	_text.text = "What? %s is evolving!" % old_name
	Sfx.play("whoosh")
	await _hold(1.0 if quick else 2.2)
	# the old form turns into a white silhouette
	var tw := _tween()
	tw.tween_method(func(v): _white(_old, v), 0.0, 1.0, 0.7)
	tw.parallel().tween_property(self, "_glow", 1.0, 0.7)
	await tw.finished
	_white(_new, 1.0)
	# flicker between the two shapes, faster and faster (old big / new small, then swap)
	var gap := 0.42
	var showing_new := false
	var total := 0.0
	while total < (2.2 if quick else 3.4):
		showing_new = not showing_new
		_old.visible = not showing_new
		_new.visible = showing_new
		(_new if showing_new else _old).scale = Vector2.ONE
		Sfx.play("click", 0.8 + total * 0.2)
		await _sleep(gap)
		total += gap
		gap = maxf(0.045, gap * 0.8)
	# white flash, then the new form in colour
	_old.hide()
	_new.show()
	_new.scale = Vector2(1.15, 1.15)
	_flash.color.a = 1.0
	for i in 24:
		_sparks.append([randf() * TAU, randf() * 0.3])
	var tw2 := _tween()
	tw2.tween_property(_flash, "color:a", 0.0, 0.7)
	tw2.parallel().tween_method(func(v): _white(_new, v), 1.0, 0.0, 0.9)
	tw2.parallel().tween_property(_new, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK)
	tw2.parallel().tween_property(self, "_glow", 0.4, 0.9)
	await tw2.finished
	Sfx.play("whoosh")
	_text.text = ("Congratulations! Your %s evolved into %s!" % [old_name, new_name]) if old_name != new_name \
		else "Congratulations! Your %s powered up!" % old_name
	await _hold(1.6 if quick else 4.0)
	hide()

# ── level up ──────────────────────────────────────────────────────────────────

func play_level_up(spirit: Dictionary, lvl: int, before: Dictionary, quick: bool) -> void:
	show()
	_glow = 0.35
	_new.hide()
	_old.show()
	_old.texture = SpiritsData.sprite_tex(String(spirit.get("name", "")), "front")
	_white(_old, 0.0)
	_place(_old, 0.27)
	_old.scale = Vector2.ONE
	UIKit.clear(_stat_grid)
	for k in STAT_KEYS:
		var gain := int(spirit.get(k, 0)) - int(before.get(k, 0))
		_stat_grid.add_child(UIKit.label(STAT_NAMES[k], 18, Color("2b2340")))
		_stat_grid.add_child(UIKit.label(str(spirit.get(k, 0)), 18, Color("2b2340")))
		_stat_grid.add_child(UIKit.label(("+%d" % gain) if gain > 0 else "", 18, Color("2f9a3a")))
	_stats.show()
	_stats.pivot_offset = Vector2(90, 60)
	_stats.scale = Vector2(0.8, 0.8)
	var tw := _tween()
	tw.tween_property(_stats, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	var hop := _tween()
	hop.tween_property(_old, "position:y", _old.position.y - 18, 0.15)
	hop.tween_property(_old, "position:y", _old.position.y, 0.2).set_trans(Tween.TRANS_BOUNCE)
	Sfx.play("whoosh")
	_text.text = "%s grew to Lv %d!" % [spirit.get("name", "?"), lvl + 1]
	await _hold(1.6 if quick else 4.0)
	hide()
