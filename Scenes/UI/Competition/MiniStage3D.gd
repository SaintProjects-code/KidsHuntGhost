extends Control
## The full-screen 3D stage every minigame plays on. It looks like the auto
## battle: the ground is the place the players are standing in (woods, village
## or city, see BattleGround), spirits have a thin outline in their player's
## colour, and labels are slanted and drawn flat on top.
##
## It owns the SubViewport, camera, lights and text, plus small builders. The
## rules live in the game: its _update_3d just moves things to match its lanes.
## World units are map tiles; the play area is about x -19…19, z -9…9.

const Ground := preload("res://Scenes/UI/Battle/BattleGround.gd")
const INK := Color("12121c")
const CAM_FROM := Vector3(0, 47.5, 29.2)     # the battle's camera
const CAM_AT := Vector3(0, 0, -0.5)
const LOW_FROM := Vector3(0, 30, 40)         # a lower one, for games with tall things
const LOW_AT := Vector3(0, 2.2, -1.5)

var vp: SubViewport
var world: Node3D
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var font: FontVariation
var night := 0.0             # 0 = day … 1 = dark
var _overlay: Control
var _fov := 25.0
var _shake := 0.0
var _cam_home := Transform3D.IDENTITY
var tags: Array = []         # {at: Node3D|Vector3, text: Callable|String, col, h, size}
var pops: Array = []         # {at, text, col, h, life, size}
var _bits: Array = []        # flying confetti: {n, v, life}
static var _glow_tex: GradientTexture2D

func _init() -> void:
	font = FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.7
	font.variation_transform = Transform2D(Vector2(1, 0.18), Vector2(0, 1), Vector2.ZERO)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var view := SubViewportContainer.new()
	view.stretch = true
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(view)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	view.add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("3f9a78")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.82, 0.8)
	env.ambient_light_energy = 0.75
	we.environment = env
	world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	world.add_child(sun)
	cam = Camera3D.new()
	cam.near = 1.0
	world.add_child(cam)
	aim(CAM_FROM, CAM_AT)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

# Camera placed with a transform (works before the stage is in the tree).
func aim(from: Vector3, at: Vector3, fov := 25.0) -> void:
	_cam_home = Transform3D(Basis(), from).looking_at(at, Vector3.UP)
	cam.transform = _cam_home
	_fov = fov

# The ground for `place`; `dark` 0…1 tints it towards night (lamps then glow).
func ground(place: String, dark := 0.0) -> Node3D:
	night = dark
	var tint := Color.WHITE.lerp(Color(0.2, 0.22, 0.44), dark)
	env.background_color = Color("3f9a78") * tint
	env.ambient_light_energy = lerpf(0.75, 0.5, dark)
	sun.light_energy = lerpf(1.0, 0.35, dark)
	var g: Node3D = Ground.new().build_ground(place, false)
	for n in g.get_children():
		if n.material_override is StandardMaterial3D:
			n.material_override.albedo_color = tint
		elif dark > 0.0:
			n.material_override = mat(Color("4f93c8") * tint, true)   # still water at night
	world.add_child(g)
	return g

func _process(delta: float) -> void:
	# keep the whole play area in view whatever the window's shape
	var narrow := size.y > 0.0 and size.x / size.y < 1.77
	cam.keep_aspect = Camera3D.KEEP_WIDTH if narrow else Camera3D.KEEP_HEIGHT
	cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(_fov) * 0.5) * 1.777)) if narrow else _fov
	_shake = maxf(0.0, _shake - delta * 2.2)
	cam.transform = _cam_home
	cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.5
	for p in pops:
		p["life"] -= delta
		p["h"] += delta * 1.6
	pops = pops.filter(func(p): return p["life"] > 0.0)
	for b in _bits:
		b["life"] -= delta
		b["v"].y -= 22.0 * delta
		b["n"].position += b["v"] * delta
		if b["n"].position.y < b["floor"]:
			b["n"].position.y = b["floor"]
			b["v"] = Vector3.ZERO
		b["n"].scale = Vector3.ONE * clampf(b["life"] * 3.0, 0.01, 1.0)
		if b["life"] <= 0.0:
			b["n"].queue_free()
	_bits = _bits.filter(func(b): return b["life"] > 0.0)
	_overlay.queue_redraw()

func shake(amount := 0.6) -> void:
	_shake = maxf(_shake, amount)

# ── builders ──────────────────────────────────────────────────────────────────
static func mat(c: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _mesh(mesh: Mesh, c: Color, at: Vector3, unshaded: bool, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat(c, unshaded)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	(parent if parent else world).add_child(mi)
	return mi

func box(sz: Vector3, c: Color, at: Vector3, unshaded := false, parent: Node = null) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = sz
	return _mesh(b, c, at, unshaded, parent)

func ball(r: float, c: Color, at: Vector3, unshaded := false, parent: Node = null) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = 20
	s.rings = 10
	return _mesh(s, c, at, unshaded, parent)

func cone(r0: float, r1: float, h: float, c: Color, at: Vector3, parent: Node = null, unshaded := false) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.bottom_radius = r0
	m.top_radius = r1
	m.height = h
	m.radial_segments = 16
	m.rings = 1
	return _mesh(m, c, at, unshaded, parent)

# A flat patch painted on the ground (x/z size); `level` stacks patches.
func patch(sz: Vector2, c: Color, at: Vector3, level := 0, parent: Node = null) -> MeshInstance3D:
	var p := PlaneMesh.new()
	p.size = sz
	var mi := _mesh(p, c, at + Vector3(0, 0.02 + level * 0.02, 0), true, parent)
	mi.material_override.render_priority = level - 4
	return mi

# White chalk lines round a patch, like the battle court.
func frame(sz: Vector2, c: Color, at: Vector3, w := 0.18, level := 3, parent: Node = null) -> Array:
	var out: Array = []
	for s in [-1.0, 1.0]:
		out.append(patch(Vector2(sz.x + w, w), c, at + Vector3(0, 0, s * sz.y * 0.5), level, parent))
		out.append(patch(Vector2(w, sz.y + w), c, at + Vector3(s * sz.x * 0.5, 0, 0), level, parent))
	return out

# A soft pool of light: a glowing disc, flat on the ground or facing the camera.
func glow(r: float, c: Color, at: Vector3, flat := true, parent: Node = null) -> MeshInstance3D:
	if _glow_tex == null:
		_glow_tex = GradientTexture2D.new()
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(0.4, 0.4, 0.4), Color.BLACK])
		_glow_tex.gradient = g
	var q := PlaneMesh.new() if flat else QuadMesh.new()
	q.size = Vector2(r, r) * 2.0
	var mi := _mesh(q, Color(c, 0.99), at, true, parent)
	var m: StandardMaterial3D = mi.material_override
	m.albedo_texture = _glow_tex
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.render_priority = -1
	if not flat:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
	return mi

# A spirit: its sprite (facing the camera, thin outline in `col`) and a shadow.
# `size` 1 = as big as in the battle. Moving the node keeps the shadow on the
# ground (set_height lifts only the sprite).
func spirit(nm: String, col: Color, at: Vector3, size := 0.7, face_right := false, outline := 1) -> Node3D:
	return figure(SpiritsData.sprite_tex(nm, "front"), nm, col, at, size, face_right, outline)

func figure(tex: Texture2D, key: String, col: Color, at: Vector3, size := 0.7, face_right := false, outline := 1) -> Node3D:
	var n := Node3D.new()
	n.position = at
	world.add_child(n)
	var pic: Array = BattleArena._outlined(tex, outline, "%s %s %d" % [key, col.to_html(), outline], col)
	var s := Sprite3D.new()
	s.name = "Sprite"
	s.texture = pic[0]
	s.offset.y = pic[1]
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = false
	s.flip_h = face_right        # front sprites face left
	s.pixel_size = BattleArena.SPIRIT_PIX * size
	n.add_child(s)
	var sh := cone(1.5 * size, 1.5 * size, 0.01, Color(0.05, 0.06, 0.15, 0.35), Vector3(0, 0.1, 0), n, true)
	sh.name = "Shadow"
	return n

static func sprite_of(n: Node3D) -> Sprite3D:
	return n.get_node("Sprite") as Sprite3D

static func set_height(n: Node3D, h: float) -> void:
	n.get_node("Sprite").position.y = h
	n.get_node("Shadow").scale = Vector3.ONE * clampf(1.0 - h * 0.12, 0.4, 1.0)

static func squash(n: Node3D, v: Vector2) -> void:
	n.get_node("Sprite").scale = Vector3(v.x, v.y, 1)

# For things that fly or are aimed at: the sprite's MIDDLE is where the node is.
static func center(n: Node3D) -> void:
	n.get_node("Sprite").offset.y = 0.0
	n.get_node("Shadow").visible = false

# The same spot on the screen, but `d` nearer the camera (so a centred sprite
# isn't half buried in the ground).
func toward(at: Vector3, d := 4.0) -> Vector3:
	return at + (_cam_home.origin - at).normalized() * d

# x of lane i of n, `gap` apart, centred on 0.
static func lane_x(i: int, n: int, gap: float) -> float:
	return (i - (n - 1) * 0.5) * gap

# Confetti: little cubes thrown up from `at`.
func burst(at: Vector3, col: Color, n := 10, speed := 6.0, floor_y := 0.1) -> void:
	if _bits.size() > 160:
		return
	for k in n:
		var a := randf() * TAU
		var s := randf_range(0.18, 0.4)
		var b := box(Vector3.ONE * s, col.lightened(randf() * 0.35), at, true)
		_bits.append({"n": b, "life": randf_range(0.5, 1.0), "floor": floor_y,
			"v": Vector3(cos(a) * speed * randf_range(0.3, 1.0), randf_range(0.5, 1.5) * speed, sin(a) * speed * randf_range(0.3, 1.0))})

# ── flat text ─────────────────────────────────────────────────────────────────
# A label that follows a node (or sits at a point); `text` can be a Callable
# so it updates every frame.
func tag(at, text, col: Color, h := 5.0, size := 15) -> void:
	tags.append({"at": at, "text": text, "col": col, "h": h, "size": size})

func pop(at, text: String, col: Color, h := 5.0, life := 1.0, size := 26) -> void:
	pops.append({"at": at, "text": text, "col": col, "h": h, "life": life, "size": size})

func _pos(at) -> Vector3:
	if at is Node3D:
		return (at as Node3D).global_position if is_instance_valid(at) and (at as Node3D).is_inside_tree() else Vector3(0, -999, 0)
	return at

# Where a 3D point lands on the screen (this stage's own coordinates).
func screen(at: Vector3) -> Vector2:
	if not cam.is_inside_tree() or vp.size.x <= 0:
		return Vector2.ZERO
	return cam.unproject_position(at) * (size / Vector2(vp.size))

# The point under the finger: on the ground, or (wall) on the plane z = 0.
func point_at(pos: Vector2, wall := false) -> Vector3:
	var p := pos * Vector2(vp.size) / size
	var plane := Plane(Vector3.BACK, 0.0) if wall else Plane(Vector3.UP, 0.0)
	var hit = plane.intersects_ray(cam.project_ray_origin(p), cam.project_ray_normal(p))
	return hit if hit != null else Vector3(0, -999, 0)

# Slanted, outlined text centred on p.
func label(c: CanvasItem, s: String, p: Vector2, col: Color, fs: int, outline := 5) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if outline > 0:
		c.draw_string_outline(font, p - Vector2(w / 2, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, Color(INK, 0.95 * col.a))
	c.draw_string(font, p - Vector2(w / 2, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

func text_w(s: String, fs: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

# A slanted bar: the HUD's building block.
static func slab(c: CanvasItem, r: Rect2, col: Color, lean := 0.25) -> void:
	if r.size.x < 0.5 or r.size.y < 0.5:
		return
	var d := r.size.y * lean
	c.draw_colored_polygon(PackedVector2Array([r.position + Vector2(d, 0), Vector2(r.end.x + d, r.position.y),
		r.end, Vector2(r.position.x, r.end.y)]), col)

# A slanted meter centred on p.
static func meter(c: CanvasItem, p: Vector2, w: float, h: float, fill: float, col: Color) -> void:
	slab(c, Rect2(p.x - w / 2 - 3, p.y - 3, w + 6, h + 6), INK)
	slab(c, Rect2(p.x - w / 2, p.y, w, h), Color("3a3b4c"))
	slab(c, Rect2(p.x - w / 2, p.y, w * clampf(fill, 0, 1), h), col)

func _draw_overlay() -> void:
	for list in [tags, pops]:
		for p in list:
			var at := _pos(p["at"])
			if at.y < -900.0:
				continue
			# `h` is measured up the screen, so labels clear the sprite's head
			var w3: Vector3 = at + cam.global_transform.basis.y * p["h"]
			if cam.is_position_behind(w3):
				continue
			var txt := String(p["text"].call() if p["text"] is Callable else p["text"])
			if txt == "":
				continue
			var c: Color = p["col"]
			if p.has("life"):
				c.a = minf(1.0, p["life"] * 2.5)
			var s := screen(w3)
			var half := text_w(txt, p["size"]) * 0.5 + 8.0
			s.x = clampf(s.x, half, maxf(half, size.x - half))
			s.y = maxf(s.y, 118.0) if p.has("life") else s.y
			label(_overlay, txt, s, c, p["size"], 7 if p.has("life") else 5)
