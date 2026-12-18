extends "res://Scenes/Board/View3D/MapMeshBuilder.gd"
## The ground a 3D battle is fought on (and the minigames are played on), built from the same pieces as the 3D
## map so it looks like the place the players are standing in:
##   "grass"   — out on the road: a clearing in the woods, tall grass, a pond
##   "village" — one of the small towns: a sandy square with houses behind
##   "city"    — a big town: a paved square with towers and shops behind
## A seed (which town / which road) varies the trees and buildings.
##
## The court is centred on the origin with its floor at y = 0. (World units are
## map tiles, as on the board.)

const X0 := -34
const X1 := 34
const Z0 := -24
const Z1 := 17
const COURT := Vector2i(19, 9)          # the clear floor reaches this far from the middle
const BACK := -11                       # trees and buildings start behind this row
const LINES := preload("res://Assets/Battle/court_lines.png")   # 40 x 20 units

# `court` = paint the battle court's lines (the minigames draw their own).
func build_ground(place: String, court := true) -> Node3D:
	var kind := place.get_slice(":", 0)
	_rng.seed = hash(place)
	var props := Batch.new()
	for x in range(X0, X1):
		for z in range(Z0, Z1):
			var c := Vector2i(x, z)
			_variant[c] = _rng.randi() % TERRAIN_GRASS.size() if _rng.randf() < 0.45 else 0
			_kind[c] = &"grass"
	match kind:
		"city": _city(props)
		"village": _village(props)
		_: _woods(props)
	var root := Node3D.new()
	# grass and paving stand GRASS_H above a road: put whichever the court is on at 0
	if kind != "village":
		root.position.y = -GRASS_H
	root.add_child(_mesh_node("Terrain", _build_terrain(), _terrain_material()))
	if kind != "city":      # (no water in the city)
		root.add_child(_mesh_node("Water", _build_water(), _water_material()))
	root.add_child(_mesh_node("Props", props.commit(), _props_material()))
	if not court:
		return root
	var lines := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 20)
	lines.mesh = pm
	var mat := _base_material(LINES, false)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = -2   # under scorch marks and shadows
	lines.material_override = mat
	lines.position.y = 0.012 - root.position.y
	root.add_child(lines)
	return root

func _area(x0: int, x1: int, z0: int, z1: int, kind: StringName) -> void:
	for x in range(x0, x1):
		for z in range(z0, z1):
			_kind[Vector2i(x, z)] = kind

# Rows of trees wherever the ground is still grass and nothing stands there.
func _trees(b: Batch, x0: int, x1: int, z0: int, z1: int) -> void:
	for z in range(z0, z1, 2):
		for x in range(x0, x1, 2):
			var off := 1.0 if posmod(z, 4) == 0 else 0.0
			var cell := Vector2i(int(x + off), z)
			if _kind.get(cell, &"") == &"grass" and _kind.get(cell + Vector2i(1, 0), &"") == &"grass" and not _taken.has(cell):
				_tree(b, Vector3(x + off + 0.5, GRASS_H, z + 0.5))

func _meadow(b: Batch, x0: int, x1: int, z0: int, z1: int) -> void:
	for x in range(x0, x1):
		for z in range(z0, z1):
			if _kind[Vector2i(x, z)] == &"grass":
				_tall_grass(b, Vector2i(x, z))
				_taken[Vector2i(x, z)] = true

# ── out on the road ───────────────────────────────────────────────────────────
func _woods(b: Batch) -> void:
	var pond := _rng.randi_range(-12, 6)          # somewhere along the back
	_area(pond, pond + 8, BACK - 2, BACK + 1, &"water")
	var road := pond + 14 if pond < -2 else pond - 9   # the road leads off into the trees
	_area(road, road + 4, Z0, BACK + 2, &"path")
	_area(X0, X1, BACK + 1, BACK + 2, &"path")
	_meadow(b, -30, -20, -9, -5)
	_meadow(b, 20, 30, -9, -5)
	_meadow(b, -27, -20, 5, 10)
	_meadow(b, 20, 27, 5, 10)
	_meadow(b, pond - 6, pond - 1, BACK - 2, BACK + 1)
	_trees(b, X0, X1, Z0, BACK)
	_trees(b, X0, -26, -8, 14)
	_trees(b, 26, X1, -8, 14)
	_trees(b, X0, -11, 12, Z1)
	_trees(b, 11, X1, 12, Z1)

# ── a village ─────────────────────────────────────────────────────────────────
func _village(b: Batch) -> void:
	_area(-25, 25, BACK, 12, &"path")
	var road := _rng.randi_range(-2, 1)
	_area(road, road + 4, Z0, BACK, &"path")
	_area(-18, -10, 12, 15, &"water")
	var spots := [-23, -16, -9, 6, 13, 20]
	var lab: int = _rng.randi() % spots.size()
	for i in spots.size():
		var cell := Vector2i(spots[i], BACK - 5)
		for dx in 7:
			for dz in 5:
				_taken[cell + Vector2i(dx - 1, dz)] = true
		if i == lab:
			_lab(b, cell - Vector2i(1, 0), 99.0)
		else:
			_house(b, cell + Vector2i(0, _rng.randi() % 2 - 1), 99.0)
	_trees(b, X0, X1, Z0, BACK)
	_trees(b, X0, -26, BACK, Z1)
	_trees(b, 26, X1, BACK, Z1)
	_meadow(b, 6, 24, 12, 14)

# ── a city ────────────────────────────────────────────────────────────────────
func _city(b: Batch) -> void:
	_area(X0, X1, Z0, Z1, &"plaza")
	_area(X0, X1, 11, 14, &"street")                     # a street along the front,
	for side in [-1, 1]:                                 # one down each side…
		_area(-30 if side < 0 else 26, -26 if side < 0 else 30, Z0, Z1, &"street")
	var mid := _rng.randi_range(-1, 2)
	var gap := -8 if _rng.randf() < 0.5 else 8           # …and one leading off between the buildings
	_area(gap - 2, gap + 2, Z0, BACK + 1, &"street")
	var walls := CITY_WALLS.duplicate()
	for row in 2:
		var front := BACK - row * 5 + 1
		var x := -26 + row
		var n := _rng.randi() % BUILDING_ORDER.size()
		var landmark_up := row == 0
		while x < 25:
			var kind: String = BUILDING_ORDER[n % BUILDING_ORDER.size()]
			if landmark_up and x >= mid - 4 and absi(x + 3 - gap) > 5:
				kind = "landmark"
				landmark_up = false
			var size: Vector2i = BUILDING_SIZE[kind]
			if x < gap + 2 and x + size.x > gap - 2:     # keep the side street open
				x = gap + 2
				continue
			var lo := Vector3(x + 0.15, GRASS_H, front - size.y + 0.15)
			var body: float = {"landmark": 2.6, "tower": _rng.randf_range(3.6, 5.2), "shop": 2.1, "row": 2.0}[kind]
			if row == 1:
				body += 1.6
			var hi := Vector3(x + size.x - 0.15, GRASS_H + body, front - 0.15)
			var wall: Color = walls[_rng.randi() % walls.size()]
			var accent: Color = AWNINGS[_rng.randi() % AWNINGS.size()]
			match kind:
				"landmark": _landmark(b, lo, hi)
				"tower": _tower(b, lo, hi, wall, accent)
				"shop": _shop(b, lo, hi, wall, accent)
				_: _row_house(b, lo, hi, wall, accent)
			x += size.x
			n += 1
	# lamps and planters round the square
	_city_plan.clear()
	_lamps = []
	_planters = []
	for x in [-20, -10, 9, 19]:
		_lamps.append(Vector2i(x, 14))
		_planters.append(Vector2i(x + (2 if x < 0 else -2), BACK + 1))
	for z in [-9, 8]:
		for x in [-24, 23]:
			_lamps.append(Vector2i(x, z))
			_planters.append(Vector2i(x, z - 3 if z > 0 else z + 3))
	var mesh := _build_cities()      # (the map's own lamp / planter drawing)
	var arrays := mesh.surface_get_arrays(0)
	b.verts.append_array(arrays[Mesh.ARRAY_VERTEX])
	b.cols.append_array(arrays[Mesh.ARRAY_COLOR])
	b.uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
