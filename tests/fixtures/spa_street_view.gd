extends RefCounted
## Observe the actual predicted avatar, the other player and the original resident in the game camera.
const Evidence=preload("res://tests/test_support.gd")
var game:Node3D
var walker:CharacterBody3D
var resident:CharacterBody3D
var second_resident:CharacterBody3D
var prior_second:=Vector3.INF
var four_on_screen:=0
var second_peak_step:=0.
var forward_x:=1.
var nearby:CharacterBody3D
var prediction:RefCounted
var prior_player:=Vector3.INF
var prior_resident:=Vector3.INF
var previous_time:=0
var capture_frame:=-1
var captured:Image
var best_separation := -1.
var readbacks := 0
var four_uncropped_frames:=0
var recorded_frames:=0
var focused_frames:=0
var both_on_screen:=0
var peak_observations:={}
var peak_player_step:=0.;var peak_resident_step:=0.;var largest_reverse:=0.;var greatest_prediction_gap:=0.
var starting_corrections:=0
var wall:Array[float]=[]
var trace:RefCounted
var frame_context:Callable
var photo_events:Array[Dictionary]=[]
var capture_radius:=4.5
var extra_camera_distance:=0.

func begin(scene:Node3D,authoritative:CharacterBody3D,guest:CharacterBody3D,peer_id:String,first:Dictionary,other_original:="",walk_x:=1.) -> void:
	game=scene;walker=authoritative;resident=game.targets[str(guest.name)].node
	nearby=game.online_view.replicas[peer_id].actor
	forward_x=walk_x
	if other_original!="":second_resident=game.targets[other_original].node
	prediction=game.online_view.prediction
	# Both start on the saved test spot. All subsequent motion is the normal game-client controller.
	prediction.reset(game.bunny,first);starting_corrections=prediction.hard_corrections
	game.bunny.run_enabled=true
	game.pitch=.72 if second_resident else .84
	game.distance_=(14.5 if second_resident else 9.)+extra_camera_distance
	game.yaw=PI/2. if second_resident else -PI/2.
	var focus:=authoritative.position+Vector3.UP*1.35+Vector3.LEFT*2.3 if second_resident else authoritative.position+Vector3.UP*1.35
	game.camera_focus=focus
	game.camera.position=game.camera_safe_position(focus,focus+Vector3(-cos(game.pitch),sin(game.pitch),0.)*game.distance_)
	game.camera.look_at(focus)
	if frame_context.is_valid():
		trace=preload("res://tests/fixtures/spa_frame_trace.gd").new()
		trace.context=frame_context
		trace.begin(game)
	RenderingServer.frame_post_draw.connect(observe)

func observe() -> void:
	recorded_frames+=1
	if game.get_tree().root.has_focus():focused_frames+=1
	var now:=Time.get_ticks_usec()
	if trace and previous_time:trace.frame(previous_time,now,recorded_frames)
	var local:Vector3=game.bunny.get_global_transform_interpolated().origin+game.bunny.presentation_offset
	var npc:=resident.get_global_transform_interpolated().origin
	if recorded_frames>10:
		var interval_ms:=(now-previous_time)/1000. if previous_time>0 else 0.
		if prior_player.is_finite() and local.distance_to(prior_player)>peak_player_step:
			peak_observations.player={"frame":recorded_frames,"interval_ms":interval_ms,"metres":local.distance_to(prior_player),"from":str(prior_player),"to":str(local),"engine_physics_tick":Engine.get_physics_frames()}
		if prior_resident.is_finite() and npc.distance_to(prior_resident)>peak_resident_step:
			peak_observations.first={"frame":recorded_frames,"interval_ms":interval_ms,"metres":npc.distance_to(prior_resident),"from":str(prior_resident),"to":str(npc),"engine_physics_tick":Engine.get_physics_frames()}
		greatest_prediction_gap=maxf(greatest_prediction_gap,local.distance_to(walker.position))
		if prior_player.is_finite():
			peak_player_step=maxf(peak_player_step,local.distance_to(prior_player));largest_reverse=maxf(largest_reverse,(prior_player.x-local.x)*forward_x)
		if second_resident:
			var point:=second_resident.get_global_transform_interpolated().origin
			if prior_second.is_finite():
				var moved:=point.distance_to(prior_second)
				if moved>second_peak_step:peak_observations.second={"frame":recorded_frames,"interval_ms":interval_ms,"metres":moved,"from":str(prior_second),"to":str(point),"engine_physics_tick":Engine.get_physics_frames()}
				second_peak_step=maxf(second_peak_step,moved)
			prior_second=point
		if prior_resident.is_finite():peak_resident_step=maxf(peak_resident_step,npc.distance_to(prior_resident))
		if previous_time>0 and (capture_frame<0 or recorded_frames-capture_frame>2):wall.append((now-previous_time)/1000.)
		if game.camera.is_position_in_frustum(npc+Vector3.UP) and game.camera.is_position_in_frustum(nearby.global_position+Vector3.UP) and resident.is_visible_in_tree() and nearby.is_visible_in_tree():
			both_on_screen+=1
			var all_visible:bool=not second_resident or (game.camera.is_position_in_frustum(second_resident.global_position+Vector3.UP) and second_resident.is_visible_in_tree())
			if second_resident and all_visible:four_on_screen+=1
			var uncropped:=all_visible and (not second_resident or all_heads_and_feet_in_frame())
			if second_resident and uncropped:four_uncropped_frames+=1
			if uncropped and Vector2(npc.x-local.x,npc.z-local.z).length()<capture_radius and readbacks<4:
				var score:=head_separation()
				if capture_frame<0 or score>best_separation+.30:
					capture_frame=recorded_frames;best_separation=score;readbacks+=1
					var before_read:=Time.get_ticks_usec()
					captured=game.get_viewport().get_texture().get_image()
					photo_events.append({"frame":recorded_frames,"readback_ms":(Time.get_ticks_usec()-before_read)/1000.})
	previous_time=now;prior_player=local;prior_resident=npc

func all_heads_and_feet_in_frame() -> bool:
	var bounds:=game.get_viewport().get_visible_rect()
	var usable:=Rect2(bounds.position+Vector2(22.,24.),bounds.size-Vector2(44.,119.))
	for actor:CharacterBody3D in [game.bunny,nearby,resident,second_resident]:
		var highest:Vector3=actor.head.global_position+Vector3.UP*(actor.rig_profile.head_radii.y+1.)
		var top:Vector2=game.camera.unproject_position(highest)
		var bottom:Vector2=game.camera.unproject_position(actor.global_position)
		if not usable.has_point(top) or not usable.has_point(bottom):return false
		if top.y<122. and (top.x<315. or top.x>bounds.size.x-275.):return false
	return true

func head_separation() -> float:
	var centers: Array[Vector2] = []
	var radii: Array[float] = []
	var actors:Array[CharacterBody3D]=[game.bunny,nearby,resident]
	if second_resident:actors.append(second_resident)
	for actor: CharacterBody3D in actors:
		var head: Vector3 = actor.head.global_position
		var center: Vector2 = game.camera.unproject_position(head)
		var edge: Vector3 = head + game.camera.global_basis.x * actor.rig_profile.head_radii.x
		centers.append(center)
		radii.append(maxf(1., center.distance_to(game.camera.unproject_position(edge))))
	var nearest := INF
	for i in centers.size():
		for j in i:
			nearest = minf(nearest, centers[i].distance_to(centers[j]) / (radii[i] + radii[j]))
	return nearest

func finish(qa:SceneTree) -> Dictionary:
	RenderingServer.frame_post_draw.disconnect(observe)
	if captured:
		var image_name:="two-players-pass-two-original-residents.png" if second_resident else "two-players-pass-original-resident.png"
		captured.save_png(Evidence.output_dir().path_join(image_name))
	wall.sort()
	var result:={"peak_steps_and_display_intervals":peak_observations,"displayed_frames":recorded_frames,"simultaneous_visible_frames":both_on_screen,"screen_capture_frame":capture_frame,"closest_projected_heads_in_summed_radii":best_separation,"hard_corrections_after_initial_test_spawn":prediction.hard_corrections-starting_corrections,"maximum_local_vs_authoritative_m":greatest_prediction_gap,"largest_displayed_player_step_m":peak_player_step,"largest_displayed_resident_step_m":peak_resident_step,"largest_displayed_backwards_m":largest_reverse}
	result["native_display"]={"mode":OS.get_environment("TUTU_QA_DISPLAY"),"focus_frames":focused_frames,"size":str(game.get_viewport().get_visible_rect().size),"method":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name()}
	if second_resident:
		result.merge({"second_original_id":str(second_resident.name),"frames_all_four_visible":four_on_screen,"frames_four_heads_and_feet_uncropped":four_uncropped_frames,"largest_second_resident_step_m":second_peak_step})
		qa.check(four_on_screen>12 and four_uncropped_frames>4 and second_peak_step<.48,"另一名真实原居民也进入同伴视野，四具身体同时可见且移动连续")
	if not wall.is_empty():result.merge({"native_intervals":wall.size(),"native_p95_ms":wall[ceili(wall.size()*.95)-1],"native_max_ms":wall[-1]})
	if trace:
		trace.finish()
		result["applied_frame_trace"]={"over_35ms":trace.windows,"photo_readbacks":photo_events,"over_50ms_excluding_photo_intervals":wall.filter(func(ms:float):return ms>50.).size()}
	qa.check(recorded_frames>80 and both_on_screen>10 and captured!=null,"原生相机同时拍到迎面让行的本岛居民和另一位真实玩家")
	qa.check(peak_resident_step<.45 and peak_player_step<.65,"实际显示的两具身体以连续的小步完成会车")
	qa.check(result.hard_corrections_after_initial_test_spawn==0 and largest_reverse<.36,"下坡的本地预测画面连续向前，经过居民与同伴时没有硬纠正")
	return result
