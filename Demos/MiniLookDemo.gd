extends Node
## DEMO / TEST: plays the minigames on their own, without a board.
##   -- ev=climb          one event (default: all of them, one after another)
##   -- players=4  humans=1  place=city:D
##   -- shots=<folder>    save a picture at a few moments of each game
##   -- base=3 test=atk:6   every spirit gets 3 in every stat, player 1 a 6 in ATK
##   -- sim=20            no watching: play each event 20 times as fast as
##                        possible and print how long it lasts and who wins

const Win := preload("res://Scenes/UI/Competition/CompetitionWindow.gd")
const SEATS := [["Ivy", "Mossprig", Color("5ad26a")], ["Brooke", "Puddleboo", Color("4aa3df")], ["Ember", "Cinderwisp", Color("ff7a3a")],
	["Zap", "Zapkin", Color("ffd24d")], ["Rex", "Brawlboo", Color("e0563a")], ["Shade", "Wispy", Color("8e6fd6")]]
const PLACES := ["grass:1", "city:D", "village:A"]

var _args := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		_args[a.get_slice("=", 0)] = a.trim_prefix(a.get_slice("=", 0) + "=")
	if _args.has("shots") or _args.has("sim"):      # tests never take the keyboard
		get_window().unfocusable = true
	GameState.reset()
	GameState.active_map = 3
	for i in int(_args.get("players", "4")):
		var p := PlayerData.new()
		p.player_name = SEATS[i][0]
		p.color = SEATS[i][2]
		p.is_cpu = i >= int(_args.get("humans", "0"))
		var sp: Dictionary = SpiritsData.get_spirit(SEATS[i][1]).duplicate()
		if _args.has("base"):
			for k in ["atk", "def", "spd", "hp_stat"]:
				sp[k] = int(_args["base"])
			if i == 0 and _args.has("test"):
				sp[_args["test"].get_slice(":", 0)] = int(_args["test"].get_slice(":", 1))
		p.team.append(sp)
		for extra in ["Puddleboo", "Cinderwisp", "Zapkin", "Mossprig", "Brawlboo", "Wispy"].filter(func(x): return x != SEATS[i][1]).slice(i % 3, i % 3 + 3):
			p.team.append(SpiritsData.get_spirit(extra).duplicate())
		GameState.players.append(p)
	var events: Array = [_args["ev"]] if _args.has("ev") else Win.all_events()
	if _args.has("sim"):
		for ev in events:
			await _simulate(ev, int(_args["sim"]))
		get_tree().quit()
		return
	var i := 0
	while true:
		await _play(events[i % events.size()], PLACES[i % 3])
		i += 1
		if _args.has("shots") and i >= events.size():
			get_tree().quit()
			return

func _make(ev: String, place: String) -> CompGame:
	var g: CompGame
	if ev == "spd":
		g = preload("res://Scenes/UI/Competition/RelayRaceGame.gd").new()
	elif Win.GAMES.has(ev):
		g = Win.GAMES[ev]["script"].new()
	else:
		g = preload("res://Scenes/UI/Competition/StatContestGame.gd").new()
		g.stat = ev
		g.label = Win.CONTESTS[ev]["label"]
	g.title = Win.event_name(ev).get_slice(" ", 1) + " " + Win.event_name(ev).get_slice(" ", 2)
	g.place = _args.get("place", place)
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(g)
	var entries: Array = []
	for k in GameState.players.size():
		var p: PlayerData = GameState.players[k]
		entries.append({"idx": k, "spirit": p.team[0], "human": not p.is_cpu, "color": p.color, "name": p.player_name, "runners": p.team.slice(0, 3)})
	g.setup(entries)
	g.record_key = ""      # (demo results aren't real records)
	return g

func _play(ev: String, place: String) -> void:
	var g := _make(ev, place)
	var shots: Array = [0.6, 2.5, 7.0, 14.0, 24.0] if _args.has("shots") else []
	if _args.has("shots") and g._start_btn:
		await get_tree().create_timer(0.6).timeout
		await _shot(ev, "intro")
		g._press_start()
	while not g._emitted:
		if not shots.is_empty() and g.running and g.t >= shots[0]:
			await _shot(ev, "%02d" % int(shots.pop_front()))
		if _args.has("shots") and g.ended and g._end_t > 0.8 and g._end_t < 0.9:
			await _shot(ev, "end")
		await get_tree().process_frame
	print("%s: %.1fs  %s" % [ev, g.t, g.end_note])
	g.queue_free()
	await get_tree().process_frame

func _shot(ev: String, when: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_args["shots"], ev, when])

func _simulate(ev: String, times: int) -> void:
	var lasted: Array = []
	var wins := {}
	var timeouts := 0
	for k in times:
		var g := _make(ev, PLACES[k % 3])
		g._intro = 0.0
		g.set_process(false)
		for lane in g.lanes:
			if lane.has("die"):      # (the die's own animation needs real time)
				lane["roll"] = randi_range(1, 6)
				lane["rolled"] = true
		var steps := 0
		while not g.ended and steps < 9000:
			g._process(1.0 / 60.0)
			steps += 1
		lasted.append(g.t)
		timeouts += int(g.survivors().size() > 1)
		var w: String = g._lane_by_idx(g.ranks()[0])["name"]
		wins[w] = int(wins.get(w, 0)) + 1
		g.free()
		await get_tree().process_frame
	print("%-15s min %5.1f  avg %5.1f  max %5.1f  time-ups %d/%d  wins %s" % [ev, lasted.min(), lasted.reduce(func(a, b): return a + b) / times, lasted.max(), timeouts, times, wins])
