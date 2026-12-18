extends Node
## DEV TEST ONLY: pictures of the board windows as they are now.
## Args after "--": w=fork|city|shop|catch|board
func _ready() -> void:
	var w := "board"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("w="):
			w = a.substr(2)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/uishots")
	GameState.reset()
	GameState.active_map = 3
	for t in [["Ivy", "Mossprig", Color("5ad26a")], ["Brooke", "Puddleboo", Color("4aa3df")], ["Zap", "Zapkin", Color("ffd24d")]]:
		var p := PlayerData.new()
		p.player_name = t[0]
		p.color = t[2]
		p.is_cpu = t[0] != "Ivy"
		p.team.append(SpiritsData.get_spirit(t[1]))
		for k in 3:
			p.team.append(SpiritsData.random_spirit(1))
		p.inventory.gold = 120
		p.inventory.hand = ["spirit_lantern", "grand_lantern", "ecto_patch", "spirit_shield", "glow_tonic", "boo"]
		GameState.players.append(p)
	var board: Node = load("res://Scenes/Board/Board.tscn").instantiate()
	get_tree().root.add_child.call_deferred(board)
	await _wait(1.2)
	get_tree().current_scene = board
	var tc := _find(get_tree().root, "TileController.gd")
	match w:
		"fork":
			board._moves_left = 3; board._show_road_bar(["Ashen Hollow", "Echo End", "Spectral Trail"])
		"city":
			tc._city.present(0, "A")
			UIManager.open(tc._city)
		"shop":
			tc._shop.present(0)
			UIManager.open(tc._shop)
			await _wait(0.5)
			tc._shop._select("grand_lantern", false)
		"catchwin":
			var sp: Dictionary = SpiritsData.random_spirit(1)
			sp["_beaten"] = true
			tc.get_parent()   # (keeps the match arm simple)
			_find(get_tree().root, "EncounterController.gd")._hunt_it(0, sp, true)
		"catch":
			EventBus.wild_encounter_started.emit(0, SpiritsData.random_spirit(1))
	await _wait(1.5)
	get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/uishots/%s.png" % w)
	print("SHOT ", w)
	get_tree().quit()

func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout

func _find(n: Node, end: String) -> Node:
	if n.get_script() and String(n.get_script().resource_path).ends_with(end):
		return n
	for c in n.get_children():
		var r := _find(c, end)
		if r:
			return r
	return null
