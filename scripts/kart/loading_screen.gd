extends CanvasLayer
## Own the transition across both scenes. Keep the 2D status visible while
## streaming resources and disposing of the previous map between frames.
signal uncovered
const UI=preload("res://scripts/ui/ui_kit.gd")
var detail:Label
var meter:=ProgressBar.new()
var prepared:Array[Resource]=[]
var source_msaa:=-1
var loading_heat:=""
var next_report:=0
var last_percent:=0
var online_session:Node

func open(message:String) -> void:
	name="KartLoading"
	layer=110
	var shade:=ColorRect.new()
	shade.color=Color("204b56")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.focus_mode=Control.FOCUS_ALL
	shade.grab_focus()
	var center:=CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var words:=UI.column(10)
	words.theme=UI.theme()
	center.add_child(words)
	words.add_child(UI.label("海 风 杯",40,Color("fff0c8")))
	words.add_child(UI.label(message,20,Color("b3e6d3")))
	meter.custom_minimum_size=Vector2(270,7)
	meter.show_percentage=false
	words.add_child(meter)
	detail=UI.label("正在离开当前场景",16,Color("d4e6e3"))
	words.add_child(detail)

func _process(_dt:float) -> void:
	if loading_heat.is_empty() or not online_session.online_joined:return
	var now:=Time.get_ticks_msec()
	var percent:=int(meter.value)
	if percent>last_percent and now>=next_report:
		online_session.remote.send({"type":"kart_loading","heat_id":loading_heat,"percent":percent})
		last_percent=percent
		next_report=now+750

func stage(message:String,progress:float) -> void:
	detail.text=message
	meter.value=progress

func transfer(origin:Node,path:String,assets:Array[String],entering:bool) -> void:
	var tree:=get_tree()
	var viewport:=tree.root
	var paths:Array[String]=[path]
	paths.append_array(assets)
	var fallback:=origin.scene_file_path
	var session:Node=origin.session
	if entering and session.online_joined:
		online_session=session
		loading_heat=str(session.get_meta("kart_ticket",{}).get("heat_id",""))
	for file in paths:
		if not ResourceLoader.exists(file):
			if entering:
				await withdraw_ticket(session)
				if is_instance_valid(origin) and origin.is_inside_tree():
					origin.preparing=false
					origin.hud.notify("未能读取赛道，可以重新报名。")
			else:
				# The driver has already left the heat. A second leave request
				# would strand them in a race that no longer owns a server slot.
				if session.is_online():await session.leave_online()
				tree.change_scene_to_file("res://scenes/title.tscn")
			queue_free()
			return
	if entering:
		# Physics-frame continuations outlive a disabled map. Cancel the old
		# walk survey before the first frame of the transition.
		origin.navigation.stop_for_departure()
		origin.process_mode=Node.PROCESS_MODE_DISABLED
	if DisplayServer.get_name()!="headless":
		if is_instance_valid(origin.camera):origin.camera.cull_mask=0
		await RenderingServer.frame_post_draw
	stage("正在离开当前场景",4.)
	await tree.process_frame
	# Exit normally so world and network callbacks finish while all their nodes
	# still exist. Free the detached hierarchy a few milliseconds at a time.
	# Detached nodes live across several frames. Autoload signals must stop
	# targeting their HUD and actors before any children are deleted.
	for entry in session.get_signal_list():
		for connection in session.get_signal_connection_list(entry.name):
			var callback:Callable=connection.callable
			var target:=callback.get_object() as Node
			if is_instance_valid(target) and (target==origin or origin.is_ancestor_of(target)):
				session.disconnect(entry.name,callback)
	var total_nodes:=tree.get_node_count()
	var pending:Array[Node]=[]
	if entering:
		# A city has thousands of active meshes. Disconnect small branches over
		# several frames before exiting the map root. Keep the nodes alive until
		# all exit callbacks have run, including the map's own cleanup.
		var branches:Array[Node]=[]
		branches.append_array(origin.npcs)
		branches.append_array(origin.scenery.get_children())
		var next_frame:=Time.get_ticks_usec()+5000
		var removed:=0
		for branch:Node in branches:
			var parent:=branch.get_parent()
			if parent!=null and branch.is_inside_tree():
				parent.remove_child(branch)
				pending.append(branch)
			removed+=1
			if Time.get_ticks_usec()>=next_frame:
				meter.value=4.+8.*removed/branches.size()
				await tree.process_frame
				next_frame=Time.get_ticks_usec()+5000
	tree.current_scene=null
	viewport.remove_child(origin)
	var departing_count:=maxi(1,total_nodes-tree.get_node_count())
	var cleared:=0
	pending.append(origin)
	var deadline:=Time.get_ticks_usec()+8000
	while not pending.is_empty():
		var node:Node=pending.back()
		# Mesh outlines and collision shapes have short, passive subtrees.
		# Let the engine dispose of these together instead of walking every leaf.
		if node.get_child_count()>0 and not (node is MeshInstance3D or node is CollisionObject3D and not node.get_script()):
			pending.append(node.get_child(-1))
		else:
			pending.pop_back()
			cleared+=1+node.get_child_count()
			node.free()
		if Time.get_ticks_usec()>=deadline:
			meter.value=12.+18.*minf(1.,float(cleared)/departing_count)
			await tree.process_frame
			deadline=Time.get_ticks_usec()+8000
	# Load only after releasing the city's meshes. Loading both worlds together
	# can force the GPU and the OS to page them in and out at the same time.
	if entering and session.settings.get("render_quality","balanced")=="balanced" and viewport.msaa_3d>Viewport.MSAA_2X:
		source_msaa=viewport.msaa_3d
		viewport.msaa_3d=Viewport.MSAA_2X
		await tree.process_frame
	for index in paths.size():
		var asset:=paths[index]
		stage("正在读取场景",31.+34.*index/paths.size())
		await tree.process_frame
		ResourceLoader.load_threaded_request(asset)
		var progress:Array=[]
		while ResourceLoader.load_threaded_get_status(asset,progress)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var part:=float(progress[0]) if not progress.is_empty() else 0.
			meter.value=31.+34.*(index+part)/paths.size()
			await tree.process_frame
		if ResourceLoader.load_threaded_get_status(asset)!=ResourceLoader.THREAD_LOAD_LOADED:
			if entering:await withdraw_ticket(session)
			elif session.is_online():await session.leave_online()
			# Returning has already relinquished the heat. The title offers the
			# saved character again if its destination map could not be read.
			tree.change_scene_to_file(fallback if entering else "res://scenes/title.tscn")
			queue_free()
			return
		prepared.append(ResourceLoader.load_threaded_get(asset))
	stage("正在布置赛道" if entering else "正在进入地图",65.)
	await tree.process_frame
	tree.change_scene_to_packed(prepared[0] as PackedScene)
	await tree.scene_changed
	var next:=tree.current_scene
	if entering and is_instance_valid(next) and next.scene_file_path==path:
		# A reconnect can redirect a lost lobby back to its map during loading.
		while is_instance_valid(next) and next.is_inside_tree() and not next.grid_built:
			await tree.process_frame
	prepared.clear()
	stage("准备就绪",100.)
	# Let the warmed grid draw underneath before exposing the controls.
	if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
	hide()
	uncovered.emit()
	queue_free()

func withdraw_ticket(session:Node) -> void:
	loading_heat=""
	if not session.has_meta("kart_ticket"):return
	var ticket:Dictionary=session.get_meta("kart_ticket")
	session.remove_meta("kart_ticket")
	if session.online_joined and ticket.has("heat_id"):
		await session.request_online("kart_leave",{"heat_id":ticket.heat_id})

func _exit_tree() -> void:
	# A failed load can return to the map before a race takes ownership.
	if source_msaa>=0:get_viewport().msaa_3d=source_msaa as Viewport.MSAA
