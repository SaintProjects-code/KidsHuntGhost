class_name CardView
extends Button
## A playing card drawn as a button: kind-coloured frame, big icon, name, and
## the effect text (full text in the tooltip). `armed` lifts and glows it —
## used for "this card plays next round" in battle and for selections.
## A face-down card (key "") shows the card back. `face_down` hides a real card
## the same way (a phone player's hand on the TV) while it keeps working.

var key := ""
var face_down := false:
	set(v):
		face_down = v
		tooltip_text = "" if v else tooltip_text
		queue_redraw()
var _tex: Texture2D
var _back: Texture2D
var armed := false:
	set(v):
		armed = v
		_lift()
		queue_redraw()

func _init(card_key: String, card_size := Vector2(84, 112)) -> void:
	key = card_key
	# load icons here, not in _draw (a texture first loaded mid-draw shows as a blank square)
	_tex = CardsData.icon_tex(key) if key != "" else null
	_back = CardsData.gi("ghost")
	custom_minimum_size = card_size
	focus_mode = Control.FOCUS_NONE
	flat = true
	clip_contents = false
	if key != "":
		var c := CardsData.card(key)
		tooltip_text = "%s (%s)\n%s" % [c["name"], c["kind"], c["desc"]]
	mouse_entered.connect(func():
		if not disabled:
			_lift(true))
	mouse_exited.connect(func(): _lift())

# Cards sit in containers (which own their position), so "lifting" is a scale.
func _lift(hover := false) -> void:
	pivot_offset = Vector2(size.x * 0.5, size.y)
	var s := 1.1 if armed else (1.05 if hover else 1.0)
	if is_inside_tree():
		create_tween().tween_property(self, "scale", Vector2(s, s), 0.1)

const INK := Color("2a2030")
const PAPER := Color("f3ead6")
const PLATE := Color("120d1e")

# Trading-card look: dark edge, a frame in the kind's colour, kind + price coin
# on top, a framed picture (drawn icon on a glow with light stripes), a name
# plate, a light rule box (cards 100px+ tall) and a rarity line.
func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var font := ThemeDB.fallback_font
	var rad := int(clampf(size.x * 0.1, 5, 11))
	draw_style_box(UIKit.box(Color(0, 0, 0, 0.4), rad), Rect2(r.position + Vector2(0, 3), r.size))
	if key == "" or face_down:
		draw_style_box(UIKit.box(Color("0d0a16"), rad), r)
		var bi := r.grow(-maxf(2.0, size.x * 0.03))
		draw_style_box(UIKit.box(Color(0.2, 0.14, 0.42), rad - 2, 2, Color(0.66, 0.56, 1.0, 0.9)), bi)
		_grad(bi.grow(-2), Color(0.32, 0.22, 0.62), Color(0.12, 0.08, 0.28))
		_stripes(bi.grow(-3), Color(1, 1, 1, 0.05))
		var gt := _back
		if gt:
			var gs := minf(size.x, size.y) * 0.55
			draw_texture_rect(gt, Rect2(size * 0.5 - Vector2(gs, gs) * 0.5, Vector2(gs, gs)), false, Color(0.85, 0.8, 1.0, 0.55))
		return
	var c := CardsData.card(key)
	var col: Color = CardsData.KIND_COLORS.get(c["kind"], Color.GRAY)
	var light := col.lightened(0.5)
	var dark := col.darkened(0.6)
	var small := size.y < 100
	if armed:
		for k in range(4, 0, -1):
			draw_style_box(UIKit.box(Color(UIKit.GOLD, 0.1), rad + k * 2), r.grow(k * 2.5))
	draw_style_box(UIKit.box(Color("0d0a16"), rad), r)
	var pad := maxf(2.0, size.x * 0.03)
	var inner := r.grow(-pad)
	draw_style_box(UIKit.box(col, rad - 1, 2 if size.x >= 50 else 1, UIKit.GOLD if armed else light), inner)
	_grad(inner.grow(-2), col, dark)
	var x0 := inner.position.x + 3
	var w := inner.size.x - 6
	var y := inner.position.y + 2
	# top line: kind + price coin
	var kfs := int(clampf(size.y * 0.065, 6, 12))
	draw_string(font, Vector2(x0 + 1, y + kfs), String(c["kind"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w, kfs, Color(1, 1, 1, 0.92))
	var cost := int(c.get("cost", 0))
	if not small and cost > 0:
		var cr := clampf(size.y * 0.075, 8, 15)
		var cc := Vector2(inner.end.x - cr + 1, inner.position.y + cr - 1)
		draw_circle(cc, cr, Color("5a3a05"))
		draw_circle(cc, cr - 1.5, Color("e3a21a"))
		draw_circle(cc - Vector2(cr, cr) * 0.18, cr * 0.55, Color("ffe98a", 0.55))
		var cfs := int(cr * 0.95)
		draw_string(font, Vector2(cc.x - cr, cc.y + cfs * 0.36), str(cost), HORIZONTAL_ALIGNMENT_CENTER, cr * 2, cfs, Color("3a2400"))
	y += kfs + 3
	# picture window
	var ah := size.y * (0.42 if small else 0.36)
	var art := Rect2(x0, y, w, ah)
	draw_rect(art, dark)
	var ac := art.get_center()
	for k in range(6, 0, -1):
		draw_circle(ac, ah * 0.12 * k, Color(light, 0.07))
	_stripes(art, Color(1, 1, 1, 0.07))
	draw_rect(art, Color(0, 0, 0, 0.6), false, 2.0)
	draw_rect(art.grow(-2), Color(1, 1, 1, 0.22), false, 1.0)
	var tex := _tex
	if tex:
		var isz := ah * 0.72
		var ir := Rect2(ac - Vector2(isz, isz) * 0.5, Vector2(isz, isz))
		draw_texture_rect(tex, Rect2(ir.position + Vector2(0, 2), ir.size), false, Color(0, 0, 0, 0.55))
		draw_texture_rect(tex, ir, false, Color("fff6e0"))
	y += ah + 3
	# name plate
	var nfs := int(clampf(size.x / 8.5, 7, 15))
	var nh := nfs + 6
	var nb := Rect2(x0, y, w, nh)
	draw_style_box(UIKit.box(PLATE, 3), nb)
	draw_rect(Rect2(nb.position.x, nb.end.y - 2, nb.size.x, 2), light)
	var nm := _fit(font, String(c["name"]), nb.size.x - 4, nfs)
	draw_string(font, Vector2(nb.position.x, nb.end.y - 4.5), nm, HORIZONTAL_ALIGNMENT_CENTER, nb.size.x, nfs, Color.WHITE)
	draw_string(font, Vector2(nb.position.x + 0.6, nb.end.y - 4.5), nm, HORIZONTAL_ALIGNMENT_CENTER, nb.size.x, nfs, Color.WHITE)
	y += nh + 3
	if not small:
		# rule box + rarity line
		var ffs := int(clampf(size.y * 0.055, 7, 11))
		var rb := Rect2(x0, y, w, inner.end.y - y - ffs - 5)
		draw_style_box(UIKit.box(PAPER, 3), rb)
		_wrapped(font, String(c["desc"]), rb.grow(-3), int(clampf(size.y * 0.068, 8, 13)), INK)
		var rar := CardsData.rarity(key)
		var dots := ""
		for k in rar:
			dots += "●"
		draw_string(font, Vector2(x0, inner.end.y - 3), dots + " " + ["", "common", "uncommon", "rare"][rar],
			HORIZONTAL_ALIGNMENT_LEFT, w, ffs, Color(1, 1, 1, 0.78))
	if disabled:
		draw_style_box(UIKit.box(Color(0, 0, 0, 0.5), rad), r)

func _stripes(area: Rect2, color: Color) -> void:
	var step := 7.0
	var t := -area.size.y
	while t < area.size.x:
		var a := Vector2(area.position.x + t, area.end.y)
		var b := Vector2(area.position.x + t + area.size.y, area.position.y)
		# clip the diagonal to the area
		if a.x < area.position.x:
			a = Vector2(area.position.x, area.end.y - (area.position.x - a.x))
		if b.x > area.end.x:
			b = Vector2(area.end.x, area.position.y + (b.x - area.end.x))
		draw_line(a, b, color, 2.0)
		t += step

func _fit(font: Font, text: String, width: float, fs: int) -> String:
	if font.get_string_size(text, 0, -1, fs).x <= width:
		return text
	var t := text
	while t.length() > 1 and font.get_string_size(t + "…", 0, -1, fs).x > width:
		t = t.left(t.length() - 1)
	return t + "…"

func _grad(r: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))

# Word-wrapped, centred text; shrinks the font until it fits the area.
func _wrapped(font: Font, text: String, area: Rect2, fs: int, color := Color(1, 1, 1, 0.85)) -> void:
	var lines: Array = []
	while fs > 6:
		lines = _lines(font, text, area.size.x, fs)
		if lines.size() * (fs + 1) <= area.size.y:
			break
		fs -= 1
	var lh := fs + 1
	var y := area.position.y + maxf(0.0, (area.size.y - lines.size() * lh) * 0.5) + fs - 1
	for ln in lines:
		if y > area.end.y + 2:
			return
		draw_string(font, Vector2(area.position.x, y), ln, HORIZONTAL_ALIGNMENT_CENTER, area.size.x, fs, color)
		y += lh

func _lines(font: Font, text: String, width: float, fs: int) -> Array:
	var out: Array = []
	var line := ""
	for w in text.split(" "):
		var test: String = w if line == "" else line + " " + w
		if font.get_string_size(test, 0, -1, fs).x > width and line != "":
			out.append(line)
			line = w
		else:
			line = test
	if line != "":
		out.append(line)
	return out
