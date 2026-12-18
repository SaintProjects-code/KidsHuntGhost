extends Control
## DEV TEST ONLY: every card at the sizes the game uses.
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/uishots")
	var bg := ColorRect.new(); bg.color = Color("1a1430"); bg.size = Vector2(1152, 648); add_child(bg)
	var keys: Array = CardsData.CARDS.keys()
	var x := 8.0; var y := 8.0
	for k in keys.slice(0, 10):
		var cv := CardView.new(k, Vector2(112, 156)); cv.position = Vector2(x, y); add_child(cv); x += 114
	x = 8; y = 172
	for k in keys.slice(10, 21):
		var cv := CardView.new(k, Vector2(96, 128)); cv.position = Vector2(x, y); add_child(cv); x += 100
	x = 8; y = 310
	for k in keys.slice(21, 40):
		var cv := CardView.new(k, Vector2(57, 76)); cv.position = Vector2(x, y); add_child(cv); x += 60
	x = 8; y = 400
	for k in keys.slice(0, 12) + [""]:
		var cv := CardView.new(k, Vector2(84, 112)); cv.position = Vector2(x, y); add_child(cv); x += 88
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/uishots/cards.png")
	print("SHOT cards")
	get_tree().quit()
