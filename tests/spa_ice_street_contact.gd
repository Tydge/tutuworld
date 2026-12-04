extends SceneTree
## Replay the normal walking controller on both sides of the reported snow-town street coordinate.
const Session=preload("res://scripts/services/session.gd")
const Maps=preload("res://scripts/services/map_routes.gd")
const Probe=preload("res://tests/fixtures/spa_street_meeting.gd")
const Evidence=preload("res://tests/test_support.gd")
var results:Array[Dictionary]=[]
var failures:Array[String]=[]

func _initialize() -> void:run.call_deferred()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):quit(2);return
	var session:=Session.new();session.name="Session";root.add_child(session)
	session.create_character("雪镇街面复核","bunny","scarf_red")
	session.settings.sound=false
	session.set_testing_time(14,15)
	session.state().map_id="icefield"
	session.state().player_position=[-47.,2.6,-9.5]
	change_scene_to_file(Maps.scene("icefield"));await scene_changed
	var world:=current_scene
	while world.preparing or not world.navigation.ready_for_paths:await physics_frame
	var probe:=Probe.new()
	var player:CharacterBody3D=world.bunny
	player.run_enabled=true
	var move:=func(direction:Vector3,_tick:int):
		if direction.is_zero_approx():Input.action_release("move_up")
		else:
			world.yaw=atan2(-direction.x,-direction.z)
			Input.action_press("move_up")
	for z:float in [-9.455,-9.565,-9.50,-9.30,-9.70,-9.455]:
		var start:=probe.ground(world,Vector3(-47.,2.8,z))
		var goal:=probe.ground(world,Vector3(-57.96,2.8,-9.5))
		player.position=start;player.velocity=Vector3.ZERO;player.reset_physics_interpolation()
		for i in 12:await physics_frame
		var start_actual:=player.position
		var trace:Array[Dictionary]=[]
		var stopped:=0;var previous:=player.position;var block:={}
		var tick:=0
		while tick<245:
			var toward:=goal-player.position;toward.y=0.
			if toward.length()<.48:break
			move.call(toward.normalized(),tick)
			await physics_frame
			if tick>12 and player.position.distance_to(previous)<.004:stopped+=1
			else:stopped=0
			if stopped==20:block=probe.player_contact(world,player,goal)
			if tick%15==0:trace.append({"tick":tick,"position":str(player.position),"velocity":str(player.velocity)})
			previous=player.position;tick+=1
		move.call(Vector3.ZERO,247)
		var straight:=Vector2(player.position.x-goal.x,player.position.z-goal.z).length()<.52
		var row:={"start":str(start_actual),"target":str(goal),"straight_succeeded":straight,"finish":str(player.position),"duration_physics_ticks":tick,"path":trace,"blockage":block}
		if not straight:
			row.normal_steering_around_obstacle=await probe.try_steering(self,world,player,goal,move)
			failures.append("11m snow-town street from z="+str(z)+" blocked")
		results.append(row)
		print("SPA_ICE_STREET_CONTACT ",JSON.stringify(row))
	var file:=FileAccess.open(Evidence.output_dir().path_join("ice-shop-contact.json"),FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(results,"  "))
	for type_name:String in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for player_:Node in root.find_children("*",type_name,true,false):player_.stop()
	world.queue_free();await process_frame;await process_frame;session.queue_free();await process_frame
	var drained:=Time.get_ticks_msec()+240
	while Time.get_ticks_msec()<drained:await process_frame
	print("SPA_ICE_STREET_CONTACT_RESULT ",JSON.stringify({"runs":results.size(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)
