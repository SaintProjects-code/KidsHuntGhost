extends Node
## PREVIEW ONLY (nothing in the game is changed): starts a DEV game on a 3D map,
## then repaints the board for a fall / ghost-night look — autumn leaves, dead
## grass, dark sky, pumpkins, gravestones, drifting fog and embers.
## Args after "--": map=2|3  shot=1 (save pictures and quit)

const ORANGE := Color("ff7a1a")
const EMBER := Color("ffb347")

var _args := {}
var _shift := 0.5   # per-tree colour variety

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var menu: Node = load("res://Scenes/Menu/MainMenu.tscn").instantiate()
	get_tree().root.add_child.call_deferred(menu)
	await _wait(0.4)
	get_tree().current_scene = menu
	menu._on_dev_pressed()
	GameState.active_map = int(_args.get("map", "2"))
	await _wait(2.0)
	var board := get_tree().current_scene
	var view: Node = board.get_node_or_null("Board3DView")
	if view == null:
		push_error("no 3D view on this map")
		return
	if not _args.has("plain"):
		pass   # the fall look now comes from GameData ("theme": "fall")
	if _args.has("shot"):
		DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/fallshots")
		await _wait(1.0)
		_shot("map_a")
		var cam: Camera2D = board.camera
		cam.zoom = Vector2(0.8, 0.8)
		await _wait(0.6)
		_shot("map_wide")
		cam.zoom = Vector2(2.4, 2.4)
		await _wait(0.6)
		_shot("map_close")
		get_tree().quit()

func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout

func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/fallshots/%s.png" % n)
	print("SHOT ", n)
