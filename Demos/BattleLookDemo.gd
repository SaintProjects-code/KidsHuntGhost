extends Node
## DEMO: the new arena look. You (Ember, left) fight a CPU (Brooke) again and
## again; tap the cards behind your trainer to play them. Run this scene (F6).
## Command-line extras (after --): auto = your cards and Continue press
## themselves, place=city = always fight there, npc = fight an NPC instead, size=6 = bigger teams, map=1 = 2D map.

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var count := 3
	GameState.reset()
	GameState.active_map = 3
	for a in args:
		if a.begins_with("size="):
			count = int(a.substr(5))
		elif a.begins_with("map="):
			GameState.active_map = int(a.substr(4))
	for t in [["Ember", Color("ff7a3a")], ["Brooke", Color("4aa3df")]]:
		var p := PlayerData.new()
		p.player_name = t[0]
		p.is_cpu = t[0] == "Brooke"
		p.color = t[1]
		GameState.players.append(p)
	var board: Node = load("res://Scenes/Board/Board.tscn").instantiate()
	get_tree().root.add_child.call_deferred(board)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = board
	await get_tree().create_timer(1.0).timeout
	var battle := _find(get_tree().root)
	UIManager.hold_pause()
	if "auto" in args:
		_press_things(battle)
	var places := ["grass:1", "city:D", "village:A", "city:H", "grass:4"]   # a new place every battle
	for a in args:
		if a.begins_with("place="):
			places = [a.substr(6)]
	var round_no := 0
	while true:
		var picks := []
		for k in 2:
			var p: PlayerData = GameState.players[k]
			p.team.clear()
			p.team.append(SpiritsData.get_spirit(["Mossprig", "Puddleboo"][k]))
			for i in count - 1:
				p.team.append(SpiritsData.random_spirit(1))
			p.inventory.hand = [["battle_cry", "spirit_shield"], ["haste", "fury"]][k]
			picks.append({"team": p.team.duplicate(), "cards": p.inventory.hand.duplicate()})
		var setup := BattleSetup.pvp(0, 1, picks[0], picks[1])
		if "npc" in args:
			setup = BattleSetup.vs_npc(0, picks[0]["team"], picks[0]["cards"], picks[1]["team"], "Punk Zane", ["acetrainer"], "gym", ["fury"])
		setup["place"] = places[round_no % places.size()]
		round_no += 1
		await BattleSetup.run(battle, setup, 0)
		UIManager.close()

func _press_things(battle: Node) -> void:
	while true:
		await get_tree().create_timer(0.5).timeout
		if not battle.visible:
			continue
		if battle._over:
			await get_tree().create_timer(2.5).timeout
			battle.finished.emit(battle._won)
		elif battle._round_num in [1, 3] and not battle._hand.is_empty() and battle._armed == "":
			_click(battle._hand_box.get_child(0))

# A real mouse click on the card (so this also checks the cards can be clicked).
func _click(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = c.get_global_rect().position + Vector2(10, 28)
		ev.global_position = ev.position
		get_viewport().push_input(ev, true)

func _find(n: Node) -> Node:
	if n.get_script() and String(n.get_script().resource_path).ends_with("BattleScreen.gd") and n.get_parent().get_script() \
			and String(n.get_parent().get_script().resource_path).ends_with("TileController.gd"):
		return n
	for c in n.get_children():
		var f := _find(c)
		if f:
			return f
	return null
