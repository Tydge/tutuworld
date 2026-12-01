extends SceneTree

func _initialize() -> void:
	call_deferred("start")

func start() -> void:
	var session:=preload("res://scripts/services/session.gd").new()
	session.test_mode=true
	session.name="Session"
	root.add_child(session)
	session.create_character("海风试车手","bunny","scarf_red")
	var marshal:=preload("res://scripts/kart/track.gd").MARSHAL
	session.set_player_position(marshal+Vector3(-.65,.05,1.55))
	var city:=preload("res://scenes/city.tscn").instantiate()
	root.add_child(city)
	current_scene=city
	city.update_target()
	city.hud.notify("棋盘旗下是发车员阿浪。按 E 报名，跑完三圈再回广场。")
	print("LOCAL_KART_PREVIEW_READY target=",city.current_target)

