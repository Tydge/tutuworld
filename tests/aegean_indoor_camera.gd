extends SceneTree
## Enter real houses, turn, zoom and stop. Measure the lens relative to the player.
const Land = preload("res://scripts/aegean/layout.gd")
const View = preload("res://scripts/city/interior_view.gd")
var game: Node3D
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label_: String) -> void:
	if not ok:
		failures.append(label_)
		push_error(label_)

func lens_offset() -> Vector3:
	return game.camera.position-game.bunny.get_global_transform_interpolated().origin

func walk(to: Vector2) -> bool:
	var start:Vector3=game.bunny.position
	Input.action_press("move_up")
	for i in 180:
		var toward := to-Vector2(game.bunny.position.x,game.bunny.position.z)
		if toward.length()<.14:
			Input.action_release("move_up")
			return true
		game.yaw=atan2(-toward.x,-toward.y)
		await physics_frame
	Input.action_release("move_up")
	print("BLOCKED from=",start," to=",to," actual=",game.bunny.position," can_move=",game.bunny.can_move," paused=",game.paused)
	for i in game.bunny.get_slide_collision_count():
		print("BLOCKER ",game.bunny.get_slide_collision(i).get_collider().get_path())
	return false

func check_still(room: Node3D, mode: int, yaw: float) -> void:
	game.session.settings.interior_view_mode=mode
	game.yaw=yaw
	for i in 100: await process_frame
	var previous:=lens_offset()
	var peak:=0.
	for i in 40:
		await process_frame
		var now:=lens_offset()
		peak=maxf(peak,previous.distance_to(now))
		previous=now
	var site:=str(room.get_meta("house_id"))
	print("STILL room=",site," mode=",mode," yaw=",yaw," peak_m=",peak," radius_m=",previous.length())
	check(peak<.015,site+" stationary camera moved "+str(peak)+" m")
	if mode!=View.OCCLUSION:
		check(room.get_node("Roof").visible==(mode==View.FULL),site+" indoor roof does not match selected camera mode")
	elif game.camera.global_position.y-room.global_position.y<room.wall_height-.5:
		check(room.get_node("Roof").visible,site+" eye-level view lost the ceiling")
	check(game.bunny.visual.visible,site+" indoor player hidden by lookout camera")

func visit(room: Node3D) -> void:
	var door:=Vector2(room.position.x,room.position.z+room.floor_size.y*.5)
	var outside:=door+Vector2.DOWN*2.
	game.bunny.position=Land.point(outside)+Vector3.UP*.28
	game.bunny.velocity=Vector3.ZERO
	game.bunny.reset_physics_interpolation()
	for i in 18: await physics_frame
	game.distance_=13.5
	game.pitch=.19
	var site:=str(room.get_meta("house_id"))
	check(await walk(door-Vector2.DOWN*1.85),site+" could not walk in")
	check(room.contains_position(game.bunny.position),site+" player did not cross threshold")
	var before:float=game.distance_
	var pinch:=InputEventMagnifyGesture.new()
	pinch.factor=1.3
	game._unhandled_input(pinch)
	check(game.distance_<before,site+" zoom input ignored")
	for mode in [View.OCCLUSION,View.FULL,View.AUTO]:
		await check_still(room,mode,1.37 if mode!=View.AUTO else 3.15)
	game.session.settings.interior_view_mode=View.OCCLUSION
	check(await walk(door+Vector2.DOWN*2.),site+" could not leave")
	for i in 20: await physics_frame
	check(not room.inside and room.get_node("Roof").visible,site+" cutaway remained after exiting")

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):
		quit(2)
		return
	var session:=preload("res://scripts/services/session.gd").new()
	session.name="Session"
	root.add_child(session)
	session.create_character("海城室内视角","bunny","scarf_green")
	session.settings.background_throttle=false
	session.settings.sound=false
	session.state().map_id="aegean"
	session.state().player_position=Land.arrival()
	game=preload("res://scenes/aegean.tscn").instantiate()
	root.add_child(game)
	current_scene=game
	while not is_instance_valid(game.navigation) or not game.navigation.ready_for_paths or game.preparing: await physics_frame
	for path in ["Shop_bread","Shop_fish","House_chapel","House_sania_18"]:
		await visit(game.scenery.get_node(path))
	game.navigation.stop_for_departure()
	game.queue_free()
	await process_frame
	session.queue_free()
	var drained_at:=Time.get_ticks_msec()+200
	while Time.get_ticks_msec()<drained_at: await process_frame
	print("AEGEAN_INDOOR_CAMERA failures=",failures)
	quit(0 if failures.is_empty() else 1)
