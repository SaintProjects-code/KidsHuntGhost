extends Node
## Autoloaded. LEVELS (stored in "stars", 0-3, so battle code keeps working):
## every battle a spirit fights in gives 1 EXP ("exp"); Balance.LEVEL_BATTLES
## says how many it takes to go Lv 1 → 2 → 3 → 4 (every spirit starts at Lv 1). Events, Star Candy and
## duplicate catches give a whole level; catching and PvP wins give bonus EXP.
## Level-ups are queued ("_levels_pending") and shown on the owner's turn
## (BonusReward.run_pending): evolution first, then the level-up choices.

func _ready() -> void:
	EventBus.catch_succeeded.connect(_on_catch)

func _on_catch(player_idx: int, spirit: Dictionary) -> void:
	var p := GameState.players[player_idx]
	var existing := _find_owned(p, spirit["name"])
	if not existing.is_empty() and existing != spirit:
		# Duplicate: remove the new one (wherever it landed), the old one levels up
		p.team.erase(spirit)
		p.pc.erase(spirit)
		await award_star(player_idx, existing)

# ── levels ────────────────────────────────────────────────────────────────────

static func level_of(spirit: Dictionary) -> int:
	return clampi(int(floor(float(spirit.get("stars", 0)))), 0, Balance.MAX_LEVEL)

# EXP needed to go from this spirit's level to the next (0 at max level).
static func exp_needed(spirit: Dictionary) -> int:
	var lvl := level_of(spirit)
	return 0 if lvl >= Balance.MAX_LEVEL else int(Balance.LEVEL_BATTLES[lvl])

# One battle fought (win or lose) = 1 EXP.
func add_battles(player_idx: int, spirit: Dictionary, n: int = 1) -> void:
	add_exp(player_idx, spirit, n)

func add_exp(player_idx: int, spirit: Dictionary, n: int) -> void:
	if n <= 0 or level_of(spirit) >= Balance.MAX_LEVEL:
		return
	spirit["exp"] = int(spirit.get("exp", 0)) + n
	while level_of(spirit) < Balance.MAX_LEVEL and int(spirit["exp"]) >= exp_needed(spirit):
		spirit["exp"] = int(spirit["exp"]) - exp_needed(spirit)
		_level_up(player_idx, spirit)
	if level_of(spirit) >= Balance.MAX_LEVEL:
		spirit["exp"] = 0

# A whole level at once (events, Star Candy, duplicate catches).
func award_star(player_idx: int, spirit: Dictionary) -> void:
	if level_of(spirit) >= Balance.MAX_LEVEL:
		return
	spirit["exp"] = 0
	_level_up(player_idx, spirit)

# Old star rewards (catching, PvP wins, Warden losses) now give bonus EXP:
# half a star = 1 EXP, a whole star = 2 EXP.
func award_stars(player_idx: int, spirit: Dictionary, amount: float) -> void:
	add_exp(player_idx, spirit, maxi(1, int(round(amount * 2.0))))

func _level_up(player_idx: int, spirit: Dictionary) -> void:
	spirit["stars"] = level_of(spirit) + 1
	spirit["_levels_pending"] = int(spirit.get("_levels_pending", 0)) + 1
	EventBus.log_entry.emit(player_idx, "%s grew to Lv %d!" % [spirit.get("name", "?"), level_of(spirit) + 1], "#d3a8ff")
	EventBus.emit_signal("star_awarded", player_idx, spirit)

func _find_owned(p: PlayerData, name: String) -> Dictionary:
	for mon in p.team:
		if mon["name"] == name: return mon
	for mon in p.pc:
		if mon["name"] == name: return mon
	return {}
