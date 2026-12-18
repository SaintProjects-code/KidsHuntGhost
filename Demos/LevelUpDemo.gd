extends Node
## DEV TEST ONLY: the new level system. Args after "--":
##   shot=team|stats|evo|lvl|choice  (take one picture and quit), or none to
##   play it live: Ivy's Mossprig is 1 battle from Lv 2; a battle-count is
##   added and her turn starts, so the evolution and level-up run on screen.
func _ready() -> void:
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shot="):
			shot = a.substr(5)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/uishots")
	GameState.reset()
	GameState.active_map = 3
	for t in [["Ivy", "Mossprig", Color("5ad26a")], ["Brooke", "Puddleboo", Color("4aa3df")]]:
		var p := PlayerData.new()
		p.player_name = t[0]
		p.color = t[2]
		p.is_cpu = t[0] != "Ivy"
		p.team.append(SpiritsData.get_spirit(t[1]))
		p.team.append(SpiritsData.get_spirit("Cinderwisp"))
		p.team.append(SpiritsData.get_spirit("Zapkin"))
		p.team.append(SpiritsData.get_spirit("Fossilwing"))
		GameState.players.append(p)
	var ivy: PlayerData = GameState.players[0]
	if "noevo=1" in OS.get_cmdline_user_args():
		ivy.team[0] = SpiritsData.get_spirit("Mossmonarch")   # a final form
	# Mossprig: Lv 1, 2 of 3 battles. Cinderwisp: Lv 1, 2/3. Zapkin: Lv 3, 3/7. Fossilwing: Lv 4 (max).
	ivy.team[0]["stars"] = 0; ivy.team[0]["exp"] = 2
	ivy.team[1]["exp"] = 2
	ivy.team[2]["stars"] = 2; ivy.team[2]["exp"] = 3
	ivy.team[3]["stars"] = 3
	var board: Node = load("res://Scenes/Board/Board.tscn").instantiate()
	get_tree().root.add_child.call_deferred(board)
	await _wait(1.5)
	get_tree().current_scene = board
	var hud := _find(get_tree().root, "BoardHUD.gd")
	match shot:
		"team":
			hud._team_menu.present(0)
			UIManager.open_overlay(hud._team_menu)
		"stats":
			hud._stats_menu.show_spirit(ivy.team[0])
			UIManager.open_overlay(hud._stats_menu)
		"", "evo", "lvl", "choice":
			SpiritsProgressionSystem.add_battles(0, ivy.team[0])   # the 3rd battle → Lv 2
			BonusReward.run_pending(0)
	var when := {"team": 1.5, "stats": 1.5, "evo": 2.0, "lvl": 3.0, "choice": 8.0}
	if shot == "":
		return
	if shot == "evo":
		await _wait(6.0)
		BonusReward._win.chose_ability.emit("")   # pick "keep" in the choice
		await _wait(1.5)
		_save("evo_a")
		await _wait(2.4)
		_save("evo_b")
		await _wait(5.2)
		_save("evo_c")
	else:
		await _wait(when.get(shot, 2.0))
		_save(shot)
	get_tree().quit()

func _save(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/uishots/lv_%s.png" % n)
	print("SHOT ", n)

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
