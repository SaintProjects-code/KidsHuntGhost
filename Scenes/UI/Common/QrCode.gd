class_name QrCode
extends Control
## A QR code drawn by the game itself (no plugin, works offline): byte text up
## to 106 characters, error level L, sizes 1–5 (one block each). show_text("")
## hides it.

const DATA := [19, 34, 55, 80, 108]      # data bytes per version 1…5 (level L)
const ECC := [7, 10, 15, 20, 26]         # error-correction bytes
const FORMAT_L := 1                      # the two format bits for level L

var _text := ""
var _grid: Array = []                    # rows of bools (true = dark)

func _init(side: float = 200.0) -> void:
	custom_minimum_size = Vector2(side, side)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func show_text(s: String) -> void:
	if s == _text:
		return
	_text = s
	_grid = encode(s) if s != "" else []
	visible = not _grid.is_empty()
	queue_redraw()

func _draw() -> void:
	if _grid.is_empty():
		return
	var n := _grid.size()
	var px := floorf(minf(size.x, size.y) / (n + 8))      # 4 modules of white all round
	var side := px * (n + 8)
	var at := ((size - Vector2(side, side)) * 0.5).floor()
	draw_rect(Rect2(at, Vector2(side, side)), Color.WHITE)
	for y in n:
		for x in n:
			if _grid[y][x]:
				draw_rect(Rect2(at + Vector2(x + 4, y + 4) * px, Vector2(px, px)), Color.BLACK)

# ── encoding ──────────────────────────────────────────────────────────────────

# The modules for `s`, or [] if it's too long.
static func encode(s: String) -> Array:
	var bytes := s.to_utf8_buffer()
	var v := 0
	while v < DATA.size() and bytes.size() + 2 > DATA[v]:
		v += 1
	if v >= DATA.size():
		return []
	# mode (byte) + length + text + end, then the standard padding
	var bits: Array = []
	_push(bits, 4, 4)
	_push(bits, bytes.size(), 8)
	for b in bytes:
		_push(bits, b, 8)
	_push(bits, 0, mini(4, DATA[v] * 8 - bits.size()))
	while bits.size() % 8 != 0:
		bits.append(0)
	var pad := 0xEC
	while bits.size() < DATA[v] * 8:
		_push(bits, pad, 8)
		pad = 0x11 if pad == 0xEC else 0xEC
	var data: Array = []
	for i in range(0, bits.size(), 8):
		var b := 0
		for k in 8:
			b = b << 1 | bits[i + k]
		data.append(b)
	for e in _ecc(data, ECC[v]):
		_push(bits, e, 8)
	return _place(bits, v + 1)

static func _push(bits: Array, value: int, count: int) -> void:
	for k in range(count - 1, -1, -1):
		bits.append(value >> k & 1)

static func _mul(a: int, b: int) -> int:      # in GF(256), the QR field
	var r := 0
	while b > 0:
		if b & 1:
			r ^= a
		a <<= 1
		if a & 0x100:
			a ^= 0x11D
		b >>= 1
	return r

static func _ecc(data: Array, count: int) -> Array:
	var gen := [1]
	var root := 1
	for i in count:
		var next: Array = []
		next.resize(gen.size() + 1)
		next.fill(0)
		for k in gen.size():
			next[k] ^= gen[k]
			next[k + 1] ^= _mul(gen[k], root)
		gen = next
		root = _mul(root, 2)
	var rem := data.duplicate()
	for i in count:
		rem.append(0)
	for i in data.size():
		var lead: int = rem[i]
		if lead != 0:
			for k in gen.size():
				rem[i + k] ^= _mul(gen[k], lead)
	return rem.slice(data.size())

static func _place(bits: Array, version: int) -> Array:
	var n := 17 + version * 4
	var grid: Array = []
	var fixed: Array = []       # finder / timing / format cells: no data, no mask
	for y in n:
		var a: Array = []
		a.resize(n)
		a.fill(false)
		grid.append(a)
		fixed.append(a.duplicate())
	for c in [Vector2i(3, 3), Vector2i(n - 4, 3), Vector2i(3, n - 4)]:      # corner squares
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				var p: Vector2i = c + Vector2i(dx, dy)
				if p.x >= 0 and p.y >= 0 and p.x < n and p.y < n:
					var d := maxi(absi(dx), absi(dy))
					grid[p.y][p.x] = d != 2 and d != 4
					fixed[p.y][p.x] = true
	if version > 1:                                                         # the small square
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				grid[n - 7 + dy][n - 7 + dx] = maxi(absi(dx), absi(dy)) != 1
				fixed[n - 7 + dy][n - 7 + dx] = true
	for i in range(8, n - 8):                                               # timing lines
		grid[6][i] = i % 2 == 0
		grid[i][6] = i % 2 == 0
		fixed[6][i] = true
		fixed[i][6] = true
	for i in 9:                                                             # room for the format
		fixed[8][i] = true
		fixed[i][8] = true
		if i < 8:
			fixed[8][n - 1 - i] = true
			fixed[n - 1 - i][8] = true
	# the data zigzags up and down in pairs of columns, from the right
	var k := 0
	var up := true
	var x := n - 1
	while x > 0:
		if x == 6:
			x -= 1
		for step in n:
			var y := n - 1 - step if up else step
			for cx in [x, x - 1]:
				if not fixed[y][cx]:
					grid[y][cx] = k < bits.size() and bits[k] == 1
					k += 1
		up = not up
		x -= 2
	# try all 8 masks, keep the one that's easiest to scan
	var best: Array = []
	var low := INF
	for mask in 8:
		var g: Array = []
		for row in grid:
			g.append(row.duplicate())
		for y in n:
			for cx in n:
				if not fixed[y][cx] and _masked(mask, cx, y):
					g[y][cx] = not g[y][cx]
		_format(g, mask)
		var cost := _penalty(g)
		if cost < low:
			low = cost
			best = g
	return best

static func _masked(m: int, x: int, y: int) -> bool:
	match m:
		0: return (x + y) % 2 == 0
		1: return y % 2 == 0
		2: return x % 3 == 0
		3: return (x + y) % 3 == 0
		4: return (y / 2 + x / 3) % 2 == 0
		5: return x * y % 2 + x * y % 3 == 0
		6: return (x * y % 2 + x * y % 3) % 2 == 0
	return ((x + y) % 2 + x * y % 3) % 2 == 0

static func _format(g: Array, mask: int) -> void:
	var n := g.size()
	var data := FORMAT_L << 3 | mask
	var rem := data
	for i in 10:
		rem = rem << 1 ^ (rem >> 9) * 0x537
	var f := (data << 10 | rem) ^ 0x5412
	for i in 15:
		var on := (f >> i & 1) == 1
		# once round the top-left square…
		if i < 6:
			g[i][8] = on
		elif i < 8:
			g[i + 1][8] = on
		elif i == 8:
			g[8][7] = on
		else:
			g[8][14 - i] = on
		# …and once split between the other two
		if i < 8:
			g[8][n - 1 - i] = on
		else:
			g[n - 15 + i][8] = on
	g[n - 8][8] = true

static func _penalty(g: Array) -> float:
	var n := g.size()
	var cost := 0.0
	var dark := 0
	for a in n:
		for flip in 2:
			var run := 0
			var last := false
			for b in n:
				var on: bool = g[a][b] if flip == 0 else g[b][a]
				run = run + 1 if b > 0 and on == last else 1
				last = on
				if run == 5:
					cost += 3
				elif run > 5:
					cost += 1
		for b in n:
			dark += int(g[a][b])
			if a > 0 and b > 0 and g[a][b] == g[a - 1][b] and g[a][b] == g[a][b - 1] and g[a][b] == g[a - 1][b - 1]:
				cost += 3
	return cost + floorf(absf(dark * 100.0 / (n * n) - 50.0) / 5.0) * 10.0
