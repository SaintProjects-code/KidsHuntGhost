extends Node
## Runs the max-star / evolution "bonus reward" flow. When a spirit reaches 3
## stars, SpiritsProgressionSystem calls `await BonusReward.run(idx, spirit)`.
##
## Each spirit tracks a bonus level ("_bonus_lvl") that climbs 1 → 2 → 3, and
## each level grants a fixed reward:
##   1) swap the spirit's ability for a new one (from its type pool)
##   2) +2 to a stat (player-chosen for humans, random for CPUs)
##   3) swap the ability again — a spirit only ever has ONE ability (and one move)
##
## How many bonuses one 3-star grants:
##   • has an evolution        → 1 bonus, then evolve (stats/abilities carry over)
##   • no evo, never rewarded  → 2 bonuses (a basic with nowhere to grow)
##   • no evo, already rewarded → 1 bonus (a fully-evolved final form)

var _win: Control

func _ready() -> void:
	# Bonus rewards pop mid-event (after battles) while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 20   # above the battle screen (12) and other pop-ups
	add_child(layer)
	_scene = preload("res://Scenes/UI/LevelUpScene.gd").new()
	layer.add_child(_scene)
	_win = preload("res://Scenes/UI/BonusRewardWindow.gd").new()
	_win.hide()
	layer.add_child(_win)

var _running := false
var _scene: Control

# Run every reward waiting on this player's spirits (flagged "_reward_pending"
# when they hit 3 stars). The board calls this on the player's own turn, outside
# battles, so evolutions never pop up mid-battle or on someone else's turn.
func run_pending(player_idx: int) -> void:
	if _running or player_idx < 0 or player_idx >= GameState.players.size():
		return
	_running = true
	var p: PlayerData = GameState.players[player_idx]
	var again := true
	while again:
		again = false
		for m in p.team + p.pc:
			m.erase("_reward_pending")   # (old saves: the 3-star flow is gone)
			var n := int(m.get("_levels_pending", 0))
			if n > 0:
				m.erase("_levels_pending")
				var cur: Dictionary = m
				var top := SpiritsProgressionSystem.level_of(m)
				for k in n:
					cur = await _level_one(player_idx, cur, top - n + 1 + k)
				again = true   # the team array may have changed (evolution swaps the dict)
				break
	_running = false

# One level gained, on the owner's turn: the GBA-style level-up box (+10 HP and
# +1 to a random stat), then the level's choice, then the evolution (a stage 1
# spirit evolves reaching Lv 2, a stage 2 reaching Lv 3). Returns the (maybe new) spirit.
func _level_one(player_idx: int, spirit: Dictionary, lvl: int) -> Dictionary:
	var quick: bool = GameState.players[player_idx].is_cpu
	var cur := spirit
	var before := {}
	for k in ["hp", "atk", "def", "spd"]:
		before[k] = int(cur.get(k, 0))
	var stat: String = ["atk", "def", "spd"][randi() % 3]
	cur[stat] = clampi(int(cur.get(stat, 1)) + 1, 1, 6)
	cur["hp"] = int(cur.get("hp", 60)) + 10
	cur["current_hp"] = mini(int(cur["hp"]), int(cur.get("current_hp", 0)) + 10)
	await _scene.play_level_up(cur, lvl, before, quick)
	_win.remote_owner = player_idx
	await _grant_one(player_idx, cur, lvl)
	# then the evolution: a basic evolves reaching Lv 2, a middle form reaching
	# Lv 3; a spirit with no evolution still gets the same flashy moment at
	# Lv 2 and stays itself. (lvl = level-ups earned; shown level = lvl + 1)
	if String(cur.get("evolution", "")) != "" and lvl == int(cur.get("stage", 1)):
		var old_name := String(cur.get("name", ""))
		var evolved := _evolve(player_idx, cur)
		if not evolved.is_empty():
			await _scene.play_evolution(old_name, String(evolved.get("name", "")), quick)
			cur = evolved
	elif String(cur.get("evolution", "")) == "" and lvl == 1:
		await _scene.play_evolution(String(cur.get("name", "")), String(cur.get("name", "")), quick)
	return cur

# Full flow for one spirit that just hit 3 stars. Awaits any human input.
func run(player_idx: int, spirit: Dictionary) -> void:
	_win.remote_owner = player_idx   # the reward card goes to this player's phone
	var has_evo: bool = String(spirit.get("evolution", "")) != ""
	var rewarded: bool = int(spirit.get("_bonus_lvl", 0)) > 0
	var count: int = 2 if (not has_evo and not rewarded) else 1
	for _n in count:
		await _grant_one(player_idx, spirit)
	if has_evo:
		_evolve(player_idx, spirit)

func _grant_one(player_idx: int, spirit: Dictionary, lvl: int = -1) -> void:
	if lvl < 0:
		lvl = int(spirit.get("_bonus_lvl", 0)) + 1
	spirit["_bonus_lvl"] = lvl
	var human: bool = not GameState.players[player_idx].is_cpu
	match lvl:
		2:
			await _reward_stat(player_idx, spirit, lvl, human)
		_:
			await _reward_ability(player_idx, spirit, lvl, human)   # levels 1 and 3

# ── rewards ───────────────────────────────────────────────────────────────────

# Swap the spirit's one ability for a new one (or keep it).
func _reward_ability(player_idx: int, spirit: Dictionary, lvl: int, human: bool) -> void:
	var a1 := String(spirit.get("ability", ""))
	var held: Array = [a1] if a1 != "" else []
	var ptype := String(spirit.get("type", ""))
	var ptype2 := String(spirit.get("type2", ""))   # duals draw from both pools
	var new_ab: String
	if human:
		# Offer 4 abilities to choose from, each shown with its description.
		var options: Array = SpiritsData.ability_options(ptype, held, 4, ptype2)
		if options.is_empty():
			return
		_win.present_ability(spirit, lvl, options, a1)
		_win.show()
		new_ab = await _win.chose_ability
		_win.hide()
	else:
		new_ab = SpiritsData.random_ability_for_type(ptype, held, ptype2)
	if new_ab == "":
		# Player chose "Keep" (or no ability was available) — leave abilities as-is.
		EventBus.emit_signal("log_entry", player_idx,
			"%s kept its ability." % spirit.get("name", "?"), "#7fe0d0")
		return
	spirit["ability"] = new_ab
	spirit.erase("ability2")
	EventBus.emit_signal("log_entry", player_idx, "%s swapped ability: %s" % [
		spirit.get("name", "?"), SpiritsData.ability_of(new_ab).get("name", new_ab)], "#7fe0d0")
	EventBus.emit_signal("star_awarded", player_idx, spirit)

func _reward_stat(player_idx: int, spirit: Dictionary, lvl: int, human: bool) -> void:
	var stat: String
	if human:
		_win.present_stat(spirit, lvl)
		_win.show()
		stat = await _win.chose_stat
		_win.hide()
	else:
		stat = ["hp", "atk", "def", "spd"][randi() % 4]
	if stat == "hp":
		spirit["hp"] = int(spirit.get("hp", 60)) + 60
		spirit["current_hp"] = int(spirit["hp"])
	else:
		spirit[stat] = clampi(int(spirit.get(stat, 1)) + 2, 1, 6)
	EventBus.emit_signal("log_entry", player_idx, "%s gained +2 %s!" % [
		spirit.get("name", "?"), stat.to_upper()], "#7fe0d0")
	EventBus.emit_signal("star_awarded", player_idx, spirit)

# ── evolution ─────────────────────────────────────────────────────────────────

# Force an evolution outside the star flow (e.g. an "evolve" event reward).
func evolve(player_idx: int, spirit: Dictionary) -> void:
	_evolve(player_idx, spirit)

# Turn `spirit` into its evolution IN PLACE: identity (name/type/stage/sprite)
# swaps to the evolved form, but stats, HP, abilities and bonus level all carry
# over; only the stars reset.
func _evolve(player_idx: int, spirit: Dictionary) -> Dictionary:
	var evo_name := String(spirit.get("evolution", ""))
	var base: Dictionary = SpiritsData.get_spirit(evo_name)
	if base.is_empty():
		return {}
	var evolved: Dictionary = spirit.duplicate(true)
	evolved["name"] = evo_name
	evolved["type"] = base["type"]
	evolved["type2"] = base.get("type2", "")   # evolving can unlock a 2nd pool
	evolved["stage"] = base["stage"]
	evolved["evolution"] = base["evolution"]
	evolved["rarity"] = base["rarity"]
	evolved["sprite"] = base["sprite"]
	evolved["sprite_path"] = base["sprite_path"]
	var p: PlayerData = GameState.players[player_idx]
	var i: int = p.team.find(spirit)
	if i != -1:
		p.team[i] = evolved
	else:
		var j: int = p.pc.find(spirit)
		if j != -1:
			p.pc[j] = evolved
	EventBus.emit_signal("spirit_evolved", player_idx, evolved)
	return evolved
