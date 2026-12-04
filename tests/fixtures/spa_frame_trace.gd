extends RefCounted
## Keep two frames either side of a hitch, using only public live engine counters.
const Driver=preload("res://scripts/city/npc_driver.gd")
const PIPELINES=[RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]
var world:Node3D
var tree:SceneTree
var drivers:Array[Node]=[]
var physics_marks:Array[int]=[]
var process_start:=0
var before_draw:=0
var history:Array[Dictionary]=[]
var windows:Array[Dictionary]=[]
var before_counts:Dictionary={}
var previous_positions := {}
var previous_phases := {}
var trace_bodies := false
var maximum_local_step := 0.
var maximum_command_reversal := 0.
var maximum_guest_step := 0.
var maximum_visible_guest_step := 0.
var measured_inputs := 0
var real_w_frames := 0
var focused_frames := 0
var body_frames := 0
var command_direction := Vector3.ZERO
var context: Callable

func begin(scene:Node3D) -> void:
	world=scene;tree=scene.get_tree()
	for citizen:CharacterBody3D in scene.npcs:
		for child in citizen.get_children():
			if child is Driver:drivers.append(child)
	tree.physics_frame.connect(physics_mark)
	tree.process_frame.connect(process_mark)
	RenderingServer.frame_pre_draw.connect(draw_mark)
	before_counts=counters()
	previous_positions.clear()
	previous_phases.clear()
	trace_bodies = OS.get_cmdline_user_args().has("--trace-street-bodies")
	maximum_local_step = 0.;maximum_command_reversal = 0.;maximum_guest_step = 0.;measured_inputs = 0
	maximum_visible_guest_step = 0.;real_w_frames = 0;focused_frames = 0;body_frames = 0

func physics_mark() -> void:physics_marks.append(Time.get_ticks_usec())
func process_mark() -> void:process_start=Time.get_ticks_usec()
func draw_mark() -> void:before_draw=Time.get_ticks_usec()

func frame(start:int,end:int,index:int) -> void:
	var duration:=(end-start)/1000.
	var counts:=counters();var first:=start
	if not physics_marks.is_empty():first=maxi(start,physics_marks[0])
	var process_at:=clampi(process_start,first,end);var draw_at:=clampi(before_draw,process_at,end)
	var guest_phases:Dictionary={}
	var local_clock:RefCounted=world.session.local_baths.visits.get(world.map_id)
	var local_guests:Array=local_clock.guests if local_clock else []
	for row:Dictionary in local_guests:
		guest_phases[row.key]=str(row.phase)+"/"+str(row.id)
	var row:={"i":index,"wall_ms":duration,"idle_to_first_physics_ms":(first-start)/1000.,"physics_to_process_signal_ms":(process_at-first)/1000.,"process_to_render_signal_ms":(draw_at-process_at)/1000.,"render_signal_to_present_ms":(end-draw_at)/1000.,"physics_ticks":physics_marks.size(),"completed_routine_repaths":int(counts.repaths)-int(before_counts.repaths),"completed_pipeline_compilations":int(counts.pipelines)-int(before_counts.pipelines),"video_memory_delta_bytes":int(counts.video_memory)-int(before_counts.video_memory),"draws":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),"pending_spa_models":world.spa.pending_models.size(),"visitor_state":guest_phases}
	if context.is_valid():row.live_context=context.call()
	if trace_bodies:
		body_frames += 1
		if tree.root.has_focus():focused_frames += 1
		if Input.is_physical_key_pressed(KEY_W):real_w_frames += 1
		var local: Vector3 = world.bunny.get_global_transform_interpolated().origin + world.bunny.presentation_offset
		var local_step: Vector3 = local - previous_positions.get("@player",local)
		previous_positions["@player"] = local
		maximum_local_step = maxf(maximum_local_step,local_step.length())
		var pressed := Input.is_action_pressed("move_up")
		if pressed:
			measured_inputs += 1
			maximum_command_reversal = maxf(maximum_command_reversal,-local_step.dot(command_direction))
		var live := {}
		for guest: Dictionary in local_guests:
			var actor: CharacterBody3D = guest.actor
			var p: Vector3 = actor.get_global_transform_interpolated().origin
			var prior: Vector3 = previous_positions.get(guest.key,p)
			var step := p.distance_to(prior)
			var same_phase: bool = previous_phases.get(guest.key,"") == guest.phase
			if same_phase:maximum_guest_step = maxf(maximum_guest_step,step)
			var on_screen: bool = actor.is_visible_in_tree() and world.camera.is_position_in_frustum(p+Vector3.UP)
			if on_screen and same_phase:maximum_visible_guest_step=maxf(maximum_visible_guest_step,step)
			live[guest.key] = {"position":str(p),"step_m":step,"in_camera":on_screen,"same_phase":same_phase,"cursor":guest.cursor,"route_points":guest.track.size()}
			previous_positions[guest.key] = p
			previous_phases[guest.key] = guest.phase
		row.displayed = {"local":str(local),"local_step_m":local_step.length(),"forward_input":pressed,
			"signed_m_along_input":local_step.dot(command_direction),"residents":live}
	for window:Dictionary in windows:
		if window.following.size()<2:window.following.append(row)
	if duration>35.:windows.append({"unix_seconds":Time.get_unix_time_from_system(),"preceding":history.duplicate(),"event":row,"following":[]})
	history.append(row)
	if history.size()>2:history.pop_front()
	physics_marks.clear();before_counts=counts

func body_summary() -> Dictionary:
	return {"rendered_intervals_with_input":measured_inputs,"physical_w_frames":real_w_frames,
		"focused_intervals":focused_frames,"display_intervals":body_frames,
		"max_displayed_player_step_m":maximum_local_step,"max_displayed_backwards_while_pressing_m":maximum_command_reversal,
		"max_same_phase_guest_step_m":maximum_guest_step,"max_same_phase_visible_guest_step_m":maximum_visible_guest_step}

func counters() -> Dictionary:
	var queries:=0;var compiled:=0
	for driver:Node in drivers:queries+=int(driver.repath_count)
	for counter in PIPELINES:compiled+=RenderingServer.get_rendering_info(counter)
	return {"repaths":queries,"pipelines":compiled,"video_memory":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)}

func finish() -> void:
	tree.physics_frame.disconnect(physics_mark);tree.process_frame.disconnect(process_mark)
	RenderingServer.frame_pre_draw.disconnect(draw_mark)
