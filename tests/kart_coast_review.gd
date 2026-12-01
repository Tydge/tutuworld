extends SceneTree
## Fixed four-kart replay for like-for-like background GPU measurements.
## Set TUTU_QA_OUTPUT to retain screenshots and JSON timing.
const Session = preload("res://scripts/services/session.gd")
const Evidence = preload("res://tests/test_support.gd")
const FRAMES := 300
const STEPS_PER_SAMPLE := 6
var session: Node
var race: Node3D
var replay: Array[Dictionary] = []
var failed := false
var output := ""
var summary := {}
var readings := {}
var frame_start_usec := 0
var pre_draw_usec := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test") or DisplayServer.get_name()=="headless":
		push_error("Use an isolated GPU process with --test.")
		quit(1)
		return
	root.size=Vector2i(1280,800)
	output=Evidence.output_dir()
	session=Session.new()
	session.test_mode=true
	session.name="Session"
	root.add_child(session)
	session.create_character("海岸试车手","bunny","scarf_red")
	session.settings.sound=false
	session.settings.background_throttle=false
	session.state().time=1800.
	session.apply_audio_settings()
	Engine.max_fps=60
	var source:=OS.get_environment("KART_REVIEW_SCENE")
	if source.is_empty():source="res://scenes/kart_race.tscn"
	race=load(source).instantiate()
	root.add_child(race)
	current_scene=race
	race.set_physics_process(false)
	make_replay()
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	process_frame.connect(func():frame_start_usec=Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func():pre_draw_usec=Time.get_ticks_usec())
	summary={"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"size":str(root.size),"scale_3d":root.scaling_3d_scale,"msaa_3d":root.msaa_3d,"screen_space_aa":root.screen_space_aa,"quality":session.settings.render_quality,"fps_cap":Engine.max_fps,"replay_frames":FRAMES}
	for period in ["day","night"]:
		session.state().time=1800. if period=="day" else 3450.
		session.time_adjusted.emit()
		for i in FRAMES:
			apply_sample(i)
			await RenderingServer.frame_post_draw
		var intervals:Array[float]=[]
		var game_start:Array[float]=[]
		var game_update:Array[float]=[]
		var render_submit:Array[float]=[]
		var spikes:Array=[]
		var gpu:Array[float]=[]
		var submission:Array[float]=[]
		var visible_draws:Array[float]=[]
		var shadow_draws:Array[float]=[]
		var draw_counts:Array[float]=[]
		var start:=Time.get_ticks_usec()
		var last:=start
		for i in FRAMES:
			apply_sample(i)
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			intervals.append((now-last)*.001)
			game_start.append((frame_start_usec-last)*.001)
			game_update.append((pre_draw_usec-frame_start_usec)*.001)
			render_submit.append((now-pre_draw_usec)*.001)
			if intervals.back()>50.:
				spikes.append([i,snappedf(intervals.back(),.1),snappedf(game_start.back(),.1),snappedf(game_update.back(),.1),snappedf(render_submit.back(),.1)])
			last=now
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			submission.append(RenderingServer.get_frame_setup_time_cpu())
			visible_draws.append(RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
			shadow_draws.append(RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
			draw_counts.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var elapsed:=Time.get_ticks_usec()-start
		summary[period]={"frame_ms":distribution(intervals),"gpu_ms":distribution(gpu),"cpu_setup_ms":distribution(submission),"draw_calls_p50":distribution(draw_counts).p50,"visible_draws_p50":distribution(visible_draws).p50,"shadow_draws_p50":distribution(shadow_draws).p50,"elapsed_s":elapsed*1e-6}
		summary[period].frame_segments_ms={"post_draw_to_process_frame":distribution(game_start),"process_frame_to_pre_draw":distribution(game_update),"pre_draw_to_post_draw":distribution(render_submit)}
		summary[period].over50_ms_samples=spikes
		print("KART_COAST_MEASURE ",period," ",JSON.stringify(summary[period]))
		for location in [[38,"straight"],[93,"bend"],[200,"back-straight"]]:
			for frame in 25:
				apply_sample(location[0])
				# Portraits seek to the named corner. Suppress a stale lap banner after the seek.
				race.hud.flash_time=0.
				await RenderingServer.frame_post_draw
			var image:=root.get_texture().get_image()
			if image!=null:reading(image,period,location[1])
			if image==null or image.save_png(output.path_join(period+"-"+location[1]+".png"))!=OK:failed=true
	summary["pixel_samples"]=readings
	var file:=FileAccess.open(output.path_join("performance.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(summary,"  "))
	file.close()
	print("KART_COAST_REVIEW ",JSON.stringify(summary))
	race.queue_free()
	session.queue_free()
	await process_frame
	var until:=Time.get_ticks_msec()+200
	while Time.get_ticks_msec()<until:await process_frame
	quit(1 if failed else 0)

func make_replay() -> void:
	var model=race.model
	model.phase="racing"
	for i in FRAMES:
		for step in STEPS_PER_SAMPLE:
			var bits:int=model.bot_input(model.cars[race.self_id])
			model.tick(1./60.,{race.self_id:bits})
		replay.append({"cars":model.cars.duplicate(true),"clock":model.clock})

func apply_sample(i:int) -> void:
	race.model.cars=replay[i].cars
	race.model.clock=replay[i].clock

func distribution(values:Array[float]) -> Dictionary:
	var sorted:=values.duplicate()
	sorted.sort()
	var slow:=values.filter(func(ms):return ms>33.333).size()
	var long:=values.filter(func(ms):return ms>50.).size()
	return {"p50":snappedf(sorted[ceili(sorted.size()*.5)-1],.01),"p95":snappedf(sorted[ceili(sorted.size()*.95)-1],.01),
		"p99":snappedf(sorted[ceili(sorted.size()*.99)-1],.01),"max":snappedf(sorted[-1],.01),"over_33ms":slow,"over_50ms":long}


func reading(image:Image, period:String, label:String) -> void:
	# Measure in the rendered image at known kerb and asphalt locations.
	var road:Array[float]=[]
	var kerb:Array[float]=[]
	var car:Dictionary=race.model.cars[race.self_id]
	for distance in [9.,11.,13.,15.,18.]:
		var s:float=car.s+distance
		var center:Vector2=race.model.track.at_distance(s)
		var side:Vector2=race.model.track.tangent_at(s).orthogonal()
		for offset in [-7.42,-6.2,-4.8,4.8,6.2,7.42]:
			var pos:Vector3=race.model.track.xyz(center+side*offset,.07)
			if race.camera.is_position_behind(pos):continue
			var uv:Vector2=race.camera.unproject_position(pos)/root.get_visible_rect().size
			if uv.x<.19 or uv.x>.79 or uv.y<.21 or uv.y>.79:continue
			var pixel:=Vector2i(uv*Vector2(image.get_size()))
			var light:Color=image.get_pixelv(pixel)
			var brightness:=.2126*light.r+.7152*light.g+.0722*light.b
			if absf(offset)>7.:kerb.append(brightness)
			else:road.append(brightness)
	if not road.is_empty() and not kerb.is_empty():
		road.sort()
		kerb.sort()
		readings[period+"-"+label]={"asphalt_srgb_y":road[road.size()>>1],"kerb_srgb_y":kerb[kerb.size()>>1],"asphalt_n":road.size(),"kerb_n":kerb.size()}
