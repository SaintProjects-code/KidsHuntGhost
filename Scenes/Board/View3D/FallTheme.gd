extends RefCounted
## Fall / ghost-night look for a 3D board (maps with "theme": "fall" in
## GameData.MAPS): autumn leaves, dry grass, a dark sky, murky water, pumpkins,
## gravestones, drifting fog and embers. It repaints what MapMeshBuilder made,
## so the builder itself stays the same for the other 3D maps.

const ORANGE := Color("ff7a1a")

var _shift := 0.5   # per-tree colour variety

func _apply(view: Node) -> void:
	var vp: SubViewport = view._viewport
	view._camera.environment.background_color = Color("140909")
	for n in _all(vp):
		if n is MeshInstance3D:
			var terrain := String(n.name) == "Terrain"
			var mat = n.material_override
			if mat is StandardMaterial3D and mat.albedo_texture:
				mat = mat.duplicate()
				var img: Image = mat.albedo_texture.get_image()
				img.convert(Image.FORMAT_RGBA8)
				for y in img.get_height():
					for x in img.get_width():
						img.set_pixel(x, y, _fall(img.get_pixel(x, y), terrain))
				mat.albedo_texture = ImageTexture.create_from_image(img)
				n.material_override = mat
			elif mat is ShaderMaterial and String(n.name) == "Water":
				mat = mat.duplicate()
				var sh: Shader = mat.shader.duplicate()
				sh.code = sh.code.replace("vec3(0.27, 0.53, 0.80)", "vec3(0.05, 0.04, 0.07)") \
					.replace("vec3(0.40, 0.68, 0.90)", "vec3(0.11, 0.08, 0.13)").replace("vec3(0.84, 0.95, 1.0)", "vec3(0.42, 0.36, 0.44)")
				mat.shader = sh
				n.material_override = mat
			if n.mesh is ArrayMesh and String(n.name) != "Tiles":
				n.mesh = _recolor_mesh(n.mesh)
	var root: Node3D = vp.get_node_or_null("Board3D")
	if root:
		_decorate(view._builder, root)
	var fx := CanvasLayer.new()
	fx.layer = -1
	view.add_child(fx)
	var c := _Atmos.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _recolor_mesh(m: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in m.get_surface_count():
		var arr := m.surface_get_arrays(i)
		var cols = arr[Mesh.ARRAY_COLOR]
		if cols is PackedColorArray and cols.size() > 0:
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for k in cols.size():
				var cell := Vector2(floor(vs[k].x / 2.2), floor(vs[k].z / 2.2))
				_shift = fposmod(sin(cell.x * 12.99 + cell.y * 78.23) * 43758.5, 1.0)
				cols[k] = _fall(cols[k], false)
			arr[Mesh.ARRAY_COLOR] = cols
		out.add_surface_from_arrays(m.surface_get_primitive_type(i), arr)
	return out

# Green → autumn; everything → night. Warm bright windows keep their glow.
func _fall(c: Color, ground: bool) -> Color:
	if c.a < 0.01:
		return c
	var h := c.h
	var s := c.s
	var v := c.v
	if not ground and s > 0.3 and h > 0.47 and h < 0.55:
		return Color.from_hsv(0.09, 0.55, v * 0.75, c.a)   # tall grass → dry straw
	if s > 0.12 and h > 0.16 and h < 0.55:
		if ground:
			c = Color.from_hsv(0.07 + fmod(v * 7.0, 1.0) * 0.03, s * 0.6, v * 0.62, c.a)   # dry brown grass
		else:
			var t := clampf((v - 0.35) / 0.6, 0.0, 1.0)
			c = Color.from_hsv(fposmod(lerpf(-0.02, 0.12, t) + (_shift - 0.5) * 0.09, 1.0), clampf(s * 1.15, 0.55, 0.92), maxf(v, 0.45) * 0.98, c.a)  # red → orange → gold leaves
	elif h > 0.08 and h < 0.17 and s > 0.35 and v > 0.85:
		return Color(1.0, 0.72, 0.3, c.a)   # lit windows / lamps
	return Color(c.r * 0.64, c.g * 0.54, c.b * 0.56, c.a)

func _decorate(builder, root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var spots: Array = []
	for cell in builder._kind:
		if builder._kind[cell] != &"grass":
			continue
		var ok := true
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				if builder._kind.get(cell + Vector2i(dx, dz), &"") not in [&"grass", &"water"]:
					ok = false
		if ok:
			spots.append(cell)
	spots.shuffle()
	var pumpkin := _pumpkin_mesh()
	var grave := _grave_mesh()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	var count := mini(spots.size(), 140)
	for i in count:
		var cell: Vector2i = spots[i]
		var mi := MeshInstance3D.new()
		mi.mesh = pumpkin if i % 3 != 0 else grave
		mi.material_override = mat
		var o: Vector2 = builder._origin
		mi.position = Vector3(cell.x + o.x + 0.5 + rng.randf_range(-0.3, 0.3), builder._height(cell), cell.y + o.y + 0.5)
		mi.rotation.y = rng.randf_range(-0.5, 0.5)
		mi.scale = Vector3.ONE * rng.randf_range(1.5, 2.0)
		root.add_child(mi)

func _pumpkin_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sph := SphereMesh.new()
	sph.radius = 0.34
	sph.height = 0.48
	sph.radial_segments = 10
	sph.rings = 5
	var a := sph.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in idx:
		var p: Vector3 = v[i]
		var rib := 0.85 + 0.15 * absf(sin(atan2(p.z, p.x) * 4.0))
		st.set_color(ORANGE * Color(rib, rib, rib))
		st.add_vertex(p + Vector3(0, 0.22, 0))
	_box(st, Vector3(-0.03, 0.44, -0.03), Vector3(0.03, 0.56, 0.03), Color("3a2a12"))
	for ex in [-0.11, 0.11]:
		_box(st, Vector3(ex - 0.05, 0.27, 0.3), Vector3(ex + 0.05, 0.33, 0.35), Color("ffe36a"))
	_box(st, Vector3(-0.12, 0.13, 0.29), Vector3(0.12, 0.18, 0.34), Color("ffe36a"))
	return st.commit()

func _grave_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(-0.28, 0.0, -0.08), Vector3(0.28, 0.62, 0.08), Color("5e5866"))
	_box(st, Vector3(-0.2, 0.62, -0.08), Vector3(0.2, 0.72, 0.08), Color("5e5866"))
	_box(st, Vector3(-0.04, 0.3, 0.081), Vector3(0.04, 0.52, 0.09), Color("2a2630"))
	_box(st, Vector3(-0.12, 0.42, 0.081), Vector3(0.12, 0.47, 0.09), Color("2a2630"))
	_box(st, Vector3(-0.36, 0.0, -0.1), Vector3(0.36, 0.05, 0.4), Color("3b2416"))
	return st.commit()

func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, col: Color) -> void:
	var c := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z),
		Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	for f in [[4, 5, 6, 7, 1.0], [1, 0, 3, 2, 0.6], [5, 1, 2, 6, 0.75], [0, 4, 7, 3, 0.85], [7, 6, 2, 3, 1.1], [0, 1, 5, 4, 0.5]]:
		var k: float = f[4]
		st.set_color(Color(minf(col.r * k, 1), minf(col.g * k, 1), minf(col.b * k, 1)))
		for j in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(c[f[j]])

func _all(n: Node) -> Array:
	var r: Array = [n]
	for c in n.get_children():
		r.append_array(_all(c))
	return r

# Drifting fog bands, rising embers and a dark vignette over the 3D map.
class _Atmos extends Control:
	var t := 0.0
	var embers: Array = []
	func _ready() -> void:
		var rng := RandomNumberGenerator.new()
		for i in 60:
			embers.append([rng.randf(), rng.randf(), rng.randf_range(0.02, 0.06), rng.randf_range(1.5, 3.5), rng.randf() * 6.0])
	func _process(d: float) -> void:
		t += d
		queue_redraw()
	func _draw() -> void:
		var s := size
		for i in 7:
			var y := s.y * (0.15 + i * 0.13) + sin(t * 0.3 + i) * 18.0
			var x := fmod(t * (14.0 + i * 5.0) + i * 300.0, s.x + 900.0) - 600.0
			draw_rect(Rect2(x, y - 26, 700, 52), Color(0.85, 0.75, 0.8, 0.045))
			draw_rect(Rect2(x + 120, y - 12, 420, 24), Color(0.9, 0.8, 0.85, 0.05))
		for e in embers:
			var p := Vector2(fmod(e[0] + sin(t * 0.5 + e[4]) * 0.01, 1.0) * s.x, s.y - fmod(e[1] * s.y + t * e[2] * s.y, s.y))
			var a := 0.35 + 0.35 * sin(t * e[3] + e[4])
			draw_circle(p, 2.2, Color(1.0, 0.55, 0.15, a))
			draw_circle(p, 5.0, Color(1.0, 0.45, 0.1, a * 0.25))
		var steps := 14
		for i in steps:
			var k := float(i) / steps
			var w := s * (0.5 * k * 0.35)
			var col := Color(0.03, 0.0, 0.0, 0.07)
			draw_rect(Rect2(0, 0, s.x, w.y), col)
			draw_rect(Rect2(0, s.y - w.y, s.x, w.y), col)
			draw_rect(Rect2(0, 0, w.x, s.y), col)
			draw_rect(Rect2(s.x - w.x, 0, w.x, s.y), col)
