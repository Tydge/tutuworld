extends RefCounted
## Follow the first visible bath ripple after an ordinary cold scene load and a walk from the south beach.
const Evidence = preload("res://tests/test_support.gd")
const PIPELINES = {
	"canvas": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
	"mesh": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	"surface": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	"draw": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	"specialization": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION,
}

func pipelines() -> Dictionary:
	var counters := {}
	for name: String in PIPELINES:
		counters[name] = RenderingServer.get_rendering_info(PIPELINES[name])
	return counters

func visible_bathers(world: Node3D) -> Dictionary:
	var result := {"towels": 0, "residents": {}}
	for id: String in world.spa.guests:
		var guest: Dictionary = world.spa.guests[id]
		var actor: CharacterBody3D = guest.actor
		if actor.head.has_node("SpaTowel"):
			result.towels += 1
		var ring := actor.get_node_or_null("BathRipples") as MeshInstance3D
		if is_instance_valid(ring) and ring.is_visible_in_tree() and guest.row.phase == "use":
			result.residents[id] = {
				"pool": guest.row.kind, "water": guest.row.water, "ring": str(ring.global_position),
				"in_camera": world.camera.is_position_in_frustum(ring.global_position)
			}
	return result

func watch(qa: SceneTree, world: Node3D, outward: Vector3) -> Dictionary:
	world.distance_ = 13.
	world.pitch = .36
	var camera_direction := outward
	for id: String in world.spa.rows:
		if world.spa.rows[id].kind.begins_with("pool_") and world.spa.nodes.has(id):
			camera_direction = world.bunny.global_position - world.spa.nodes[id].global_position
			break
	var facing_pool := atan2(camera_direction.x, camera_direction.z)
	world.yaw = facing_pool
	var frames: Array[Dictionary] = []
	var preceding: Array[Dictionary] = []
	var first_ring := -1
	var pipeline_frames := 0
	var residents := {}
	var preceding_counters := pipelines()
	var previous_time := Time.get_ticks_usec()
	var maximum := 0.
	for i in 2400:
		world.yaw = facing_pool + sin(i * .004) * .055
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var ms := (now - previous_time) / 1000.
		previous_time = now
		var counters := pipelines()
		var compiled := {}
		for name: String in counters:
			var delta := int(counters[name]) - int(preceding_counters[name])
			if delta:
				compiled[name] = delta
		preceding_counters = counters
		var view := visible_bathers(world)
		var row := {
			"tick": i, "unix_seconds": Time.get_unix_time_from_system(), "wall_ms": ms,
			"compiled": compiled, "visible_towels": view.towels, "residents": view.residents,
			"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		}
		if first_ring < 0 and not view.residents.is_empty():
			first_ring = i
			frames.assign(preceding)
		if first_ring < 0:
			preceding.append(row)
			if preceding.size() > 7:
				preceding.pop_front()
			continue
		residents.merge(view.residents, true)
		frames.append(row)
		maximum = maxf(maximum, ms)
		if not compiled.is_empty():
			pipeline_frames += 1
		if i >= first_ring + 9:
			break
	var report := {
		"complete_normal_scene_preparation": OS.get_cmdline_user_args().has("--warmup-test"),
		"ring_first_frame": first_ring, "capture_max_from_first_10_frames_ms": maximum,
		"pipeline_frames_from_first_10": pipeline_frames, "original_residents": residents, "frames": frames
	}
	print("SPA_FIRST_OCCUPIED_POOL ", JSON.stringify(report))
	qa.check(first_ring > 0 and not residents.is_empty(), "从南滩走入海岛庭院时确实拍到该进程第一名原居民入座、水纹从无到有")
	qa.check(residents.values().any(func(info: Dictionary): return info.in_camera), "首个泡澡水圈在真实相机取景范围内")
	if first_ring >= 0 and OS.get_cmdline_user_args().has("--require-warm-ripple"):
		var first: Dictionary = frames.filter(func(row: Dictionary): return row.tick == first_ring)[0]
		qa.check(report.complete_normal_scene_preparation and first.compiled.get("surface", 0) == 0,
			"首位居民落座时已在正常加载画面里预热了真实水纹的表面管线")
		qa.check(maximum <= 50., "首次水纹及随后九个显示间隔均不超过 50 毫秒")
	if first_ring >= 0:
		# Reading back a screenshot can block the renderer. Do it after the final timed frame.
		var photo := qa.root.get_texture().get_image()
		qa.check(photo.save_png(Evidence.output_dir().path_join("first-occupied-pool.png")) == OK, "留存第一位真实居民坐泡时的原生画面")
	var file := FileAccess.open(Evidence.output_dir().path_join("first-seat.json"), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "  "))
	return report
