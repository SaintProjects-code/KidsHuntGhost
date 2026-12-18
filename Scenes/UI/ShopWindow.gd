extends MenuWindow
## Spend gold on cards — Lanterns (catching cards) on the top shelf, a rotating
## rack of special cards (rerolled each visit) below — or pay to scrub a trait
## off a spirit. Everything for sale is shown as a card with its price.
## present(player_index); emits closed(). cpu_shop(idx) is the CPU's list.

signal closed()

const TRAIT_REMOVAL_COST := 10

var _gold_lbl: Label
var _cards_lbl: Label
var _lanterns: HBoxContainer
var _list: VBoxContainer
var _rack: HBoxContainer
var _player_index := -1
var _offers: Array = []   # card keys on the rack this visit
var _sel := ""            # the card picked for the detail bar
var _sel_once := false
var _detail: PanelContainer
var _d_icon: TextureRect
var _d_name: Label
var _d_desc: Label
var _d_buy: Button

const CARD := Vector2(112, 156)

func _ready() -> void:
	var col := _init_window(720, 0)
	# title bar: Shop + gold and hand pills
	var head := UIKit.hbox(10)
	col.add_child(head)
	head.add_child(_icon("shop", 30, UIKit.GOLD))
	var t := _title_label("Shop", 28)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	_gold_lbl = _pill(head, "two-coins", UIKit.GOLD)
	_cards_lbl = _pill(head, "card-random", Color("c8b6ff"))
	# lanterns and today's cards side by side
	var shelves := UIKit.hbox(26)
	shelves.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(shelves)
	var left := UIKit.vbox(6)
	shelves.add_child(left)
	left.add_child(_heading("LANTERNS · always here"))
	_lanterns = UIKit.hbox(10)
	left.add_child(_lanterns)
	var right := UIKit.vbox(6)
	shelves.add_child(right)
	right.add_child(_heading("TODAY'S CARDS · new every visit"))
	_rack = UIKit.hbox(10)
	right.add_child(_rack)
	_list = UIKit.vbox(6)
	col.add_child(_list)
	# detail bar: the picked card's full rule and the Buy button
	_detail = PanelContainer.new()
	_detail.add_theme_stylebox_override("panel", UIKit.box(Color(0, 0, 0, 0.3), 10, 1, Color(1, 0.82, 0.3, 0.35), Vector2(12, 8)))
	col.add_child(_detail)
	var drow := UIKit.hbox(12)
	_detail.add_child(drow)
	_d_icon = TextureRect.new()
	_d_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_d_icon.custom_minimum_size = Vector2(32, 32)
	_d_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	drow.add_child(_d_icon)
	var dtext := UIKit.vbox(0)
	dtext.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drow.add_child(dtext)
	_d_name = UIKit.label("", 17)
	dtext.add_child(_d_name)
	_d_desc = UIKit.label("", 13, Color(0.85, 0.82, 0.95))
	_d_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_desc.custom_minimum_size.x = 420
	dtext.add_child(_d_desc)
	_d_buy = Button.new()
	UIKit.style_button(_d_buy, "gold", "m")
	_d_buy.custom_minimum_size.x = 140
	_d_buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_d_buy.pressed.connect(func(): _buy_card(_sel, _sel_once))
	drow.add_child(_d_buy)
	col.add_child(_button("Done", func(): closed.emit()))
	hide()

func present(player_index: int) -> void:
	_player_index = player_index
	_offers = CardsData.shop_pool()
	_offers.shuffle()
	_offers = _offers.slice(0, Balance.SHOP_CARD_OFFERS)
	_sel = ""
	_refresh()

func _inv() -> PlayerData.Inventory:
	return GameState.players[_player_index].inventory

func _refresh() -> void:
	var inv := _inv()
	_gold_lbl.text = "%d gold" % inv.gold
	_cards_lbl.text = "%d / %d cards" % [inv.hand.size(), Balance.HAND_SIZE]
	UIKit.clear(_lanterns)
	for key in ["spirit_lantern", "grand_lantern"]:
		_lanterns.add_child(_for_sale(key, "own %d" % inv.hand.count(key), false))
	UIKit.clear(_list)
	var team: Array = GameState.players[_player_index].team
	if team.any(func(m): return not m.get("traits", []).is_empty()):
		_list.add_child(_heading("TRAIT REMOVAL"))
		for m in team:
			for key in m.get("traits", []):
				var info: Dictionary = EventsData.trait_of(String(key))
				_list.add_child(_row("%s: ✦%s (%d turns left) — %dg" % [m["name"], info["name"],
					EventsData.trait_turns_left(m, String(key)), TRAIT_REMOVAL_COST], TRAIT_REMOVAL_COST,
					_remove_trait.bind(m, String(key))))
	UIKit.clear(_rack)
	for key in _offers:
		_rack.add_child(_for_sale(key, "", true))
	if _offers.is_empty():
		_rack.add_child(UIKit.label("— sold out —", 13))
	if _sel != "" and _sel != "spirit_lantern" and _sel != "grand_lantern" and not _offers.has(_sel):
		_sel = ""
	_show_detail()

# The detail bar for the picked card (or a hint when nothing is picked).
func _show_detail() -> void:
	if _sel == "":
		_d_icon.texture = CardsData.gi("card-random")
		_d_icon.modulate = Color(1, 1, 1, 0.5)
		_d_name.text = "Pick a card"
		_d_desc.text = "Click a card to read it, then press Buy."
		_d_buy.text = "Buy"
		_d_buy.disabled = true
		return
	var c := CardsData.card(_sel)
	var cost := int(c["cost"])
	_d_icon.texture = CardsData.icon_tex(_sel)
	_d_icon.modulate = CardsData.KIND_COLORS.get(c["kind"], Color.WHITE).lightened(0.5)
	_d_name.text = "%s  ·  %s" % [c["name"], String(c["kind"]).to_upper()]
	var room := Balance.HAND_SIZE - _inv().hand.size()
	_d_desc.text = "%s.%s" % [String(c["desc"]).trim_suffix("."),
		"" if room <= 0 else "  You can hold %d more card%s." % [room, "" if room == 1 else "s"]]
	_d_buy.text = "Buy %dg" % cost
	_d_buy.disabled = _inv().gold < cost

func _select(key: String, once: bool) -> void:
	_sel = key
	_sel_once = once
	Sfx.play("click")
	_refresh()

# A card on the shelf: the card, then a price chip and a note under it.
func _for_sale(key: String, note: String, once: bool) -> Control:
	var cost := int(CardsData.card(key)["cost"])
	var short := _inv().gold < cost
	var col := UIKit.vbox(4)
	var cv := CardView.new(key, CARD)
	cv.armed = key == _sel
	cv.set_meta("price", cost)   # 📱 the phone shows "— 10g" on the card
	cv.set_meta("off_reason", "Not enough gold")
	cv.pressed.connect(_select.bind(key, once))
	col.add_child(cv)
	var row := UIKit.hbox(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", UIKit.box(Color("120d24"), 10, 1,
		Color("6b2a2a") if short else Color("6b5a1a"), Vector2(9, 0)))
	chip.add_child(UIKit.label("%dg" % cost, 14, Color("ff8a8a") if short else UIKit.GOLD))
	row.add_child(chip)
	var extra := ("need %d more" % (cost - _inv().gold)) if short else note
	if extra != "":
		row.add_child(UIKit.label(extra, 13, Color(0.73, 0.69, 0.85)))
	col.add_child(row)
	return col

func _icon(name: String, px: int, tint: Color) -> TextureRect:
	var r := TextureRect.new()
	r.texture = CardsData.gi(name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.custom_minimum_size = Vector2(px, px)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.modulate = tint
	return r

func _pill(parent: Control, icon: String, tint: Color) -> Label:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.box(Color(0, 0, 0, 0.35), 14, 1, Color(1, 1, 1, 0.14), Vector2(12, 3)))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var r := UIKit.hbox(6)
	p.add_child(r)
	r.add_child(_icon(icon, 16, tint))
	var l := UIKit.label("", 16)
	r.add_child(l)
	parent.add_child(p)
	return l

func _heading(text: String) -> Label:
	var head := UIKit.label(text, 14, Color("d9d0ff"))
	return head

func _row(text: String, cost: int, cb: Callable) -> Control:
	var row := UIKit.hbox(8)
	var lbl := UIKit.label(text, 15)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var buy := UIKit.small_button("Remove", cb)
	buy.disabled = _inv().gold < cost
	row.add_child(buy)
	return row

func _pay(cost: int) -> bool:
	if _inv().gold < cost:
		Sfx.play("error")
		return false
	_inv().gold -= cost
	Sfx.play("coin")
	return true

func _buy_card(key: String, once := true) -> void:
	if key == "":
		return
	if _pay(int(CardsData.card(key)["cost"])):
		if once:
			_offers.erase(key)   # one of each special per visit; Lanterns restock
		await CardSystem.give(_player_index, key)
	_refresh()

func _remove_trait(mon: Dictionary, key: String) -> void:
	if not _pay(TRAIT_REMOVAL_COST):
		return
	mon.get("traits", []).erase(key)
	mon.get("trait_turns", {}).erase(key)
	EventBus.log_entry.emit(_player_index, "%s had ✦%s removed at the shop (−%dg)." % [
		mon["name"], EventsData.trait_of(key)["name"], TRAIT_REMOVAL_COST], "#7fe0d0")
	_refresh()

# CPU shopping list: keep 4 Lanterns (stage-3 ghosts need 3+), then buy one
# useful card if it can afford it.
func cpu_shop(idx: int) -> void:
	var inv: PlayerData.Inventory = GameState.players[idx].inventory
	var bought: Array = []
	while inv.lanterns().size() < 4 and inv.gold >= 10 and not inv.hand_full():
		inv.gold -= 10
		inv.hand.append("spirit_lantern")
		bought.append("Spirit Lantern")
	if inv.gold >= 60 and not inv.hand.has("grand_lantern") and not inv.hand_full():
		inv.gold -= 25
		inv.hand.append("grand_lantern")
		bought.append("Grand Lantern")
	if not inv.hand_full() and inv.gold >= 40:
		var key: String = ["ecto_patch", "spirit_shield", "glow_tonic", "battle_cry", "wake_bell"].pick_random()
		inv.gold -= int(CardsData.card(key)["cost"])
		inv.hand.append(key)
		bought.append(CardsData.card(key)["name"])
		EventBus.hand_changed.emit(idx)
	if not bought.is_empty():
		EventBus.log_entry.emit(idx, "%s shops: %s" % [GameState.players[idx].player_name, ", ".join(bought)], "#f0c36a")
