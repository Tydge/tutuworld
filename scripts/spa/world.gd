extends Node3D
const Sites=preload("res://scripts/spa/sites.gd")
const Catalog=preload("res://scripts/spa/catalog.gd")
const Models=preload("res://scripts/spa/models.gd")
const Grounds=preload("res://scripts/spa/grounds.gd")
const Paths=preload("res://scripts/spa/paths.gd")
const Visitors=preload("res://scripts/spa/visitors.gd")
const Bathers=preload("res://scripts/spa/bathers.gd")
const Animals=preload("res://scripts/characters/animal_factory.gd")
const Outfit=preload("res://scripts/city/outfit.gd")
const UI=preload("res://scripts/ui/ui_kit.gd")
const G=preload("res://scripts/geometry.gd")
var city:Node3D
var objects:Node3D
var editor:Node3D
var host_only:=false
var revision:=-1
var rows:Dictionary={}
var nodes:Dictionary={}
var models:Dictionary={}
var pool_cells:Dictionary={}
var pending_models:Array[String]=[]
var active_models:Dictionary={}
var guests:Dictionary={}
var guest_rows:Array=[]
var local_use:Dictionary={}
var remote_uses:Dictionary={}
var pending_action:=false
var builder:=""
var box:Node3D
var closure:Node3D
var site_name:Label3D
var tips_label:Label
var bath_list:Label
var guest_book:Label
var begin_button:Button
var collect_button:Button
var last_tips:=-1
var menu_revision:=-1
var timer:=0.
var current_wet:=""
var desk_position:Vector3
var box_position:Vector3
var spring_audio:AudioStreamPlayer3D

func install(owner_city:Node3D, server_side:=false) -> void:
	city=owner_city;host_only=server_side
	name="PublicSpa";city.add_child(self)
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	Grounds.build(self,city.map_id,not host_only)
	objects=Node3D.new();objects.name="Placed";add_child(objects)
	var dir:=Sites.shore_direction(city.map_id)
	desk_position=Sites.entrance(city.map_id)
	box_position=desk_position+dir.cross(Vector3.UP)*3.0
	if not host_only:
		var gate:=Models.make("entrance");gate.name="Entrance"
		gate.position=desk_position-dir*1.65
		gate.rotation.y=atan2(dir.x,dir.z);add_child(gate)
		site_name=gate.get_node("VenueSign")
		site_name.text=Sites.MAPS[city.map_id].name
		site_name.visibility_range_end=32.
		box=Models.make("tip_box");box.name="TipBox";box.position=box_position
		box.rotation.y=atan2(dir.x,dir.z);add_child(box)
		editor=preload("res://scripts/spa/editor.gd").new()
		editor.name="SpaEditor";editor.city=city;editor.spa=self;add_child(editor);editor.set_process(false)
		closure=Node3D.new();closure.position=gate.position;closure.rotation.y=gate.rotation.y
		closure.name="ConstructionRibbon";add_child(closure)
		G.box(closure,Vector3(0,.83,0),Vector3(4.65,.11,.055),G.mat("dcac59"))
		var caption:=G.text3d(closure,"施工中",Vector3(0,1.28,.12),37,Color("ffecbc"))
		caption.billboard=BaseMaterial3D.BILLBOARD_ENABLED;caption.outline_size=6
		closure.hide()
		if city.session.is_online():city.session.online_connection_changed.connect(connection_changed)
	for pair in [["entrance",desk_position-dir*1.65],["tip_box",box_position]]:
		var static_obj:=Node3D.new();static_obj.position=pair[1];static_obj.rotation.y=atan2(dir.x,dir.z)
		add_child(static_obj);Models.add_collision(static_obj,pair[0])
	refresh_layout()
	set_process(true)

func connection_changed(_connected:bool,_message:String="") -> void:
	if editor.active and not city.session.is_online():
		editor.close_editor()

func refresh_layout() -> void:
	var site:Dictionary=city.session.spa_site(city.map_id)
	if site.is_empty() or int(site.revision)==revision:return
	revision=int(site.revision)
	var next:Dictionary={}
	pool_cells.clear()
	for row:Dictionary in site.elements:
		next[row.id]=row
		if not host_only and Catalog.ITEMS[row.kind].group=="pool":
			var area:=Paths.footprint(row)
			var first:=Vector2i((area.position/5.).floor())
			var last:=Vector2i((area.end/5.).floor())
			for x in range(first.x,last.x+1):
				for z in range(first.y,last.y+1):
					var key:=Vector2i(x,z)
					if not pool_cells.has(key):pool_cells[key]=[]
					pool_cells[key].append(row.id)
	for id:String in nodes.keys():
		if next.has(id) and next[id].kind==rows[id].kind and next[id].get("water","")==rows[id].get("water",""):continue
		nodes[id].free();nodes.erase(id);models.erase(id);active_models.erase(id);pending_models.erase(id)
	for id:String in next:
		var row:Dictionary=next[id]
		if not nodes.has(id):
			var placed:=Node3D.new();placed.name="Placed_"+id.validate_node_name()
			objects.add_child(placed);Models.add_collision(placed,row.kind);nodes[id]=placed
			if not host_only:pending_models.append(id)
		nodes[id].transform=Sites.from_row(city.map_id,row)
	rows=next

func next_model() -> void:
	if pending_models.is_empty():return
	var id:String=pending_models.pop_front()
	var row:Dictionary=rows[id]
	var model:=Models.make(row.kind,row.get("water","clear"))
	nodes[id].add_child(model);models[id]=model
	if active_models.get(id,false):Models.set_active(model,true)

func sync_closure(new_builder:String) -> void:
	if new_builder==builder:return
	builder=new_builder
	if not host_only:
		closure.visible=builder!=""
		site_name.text=Sites.MAPS[city.map_id].name if builder=="" else "温泉施工中"
		if builder!="":
			for i in city.npcs.size():
				var actor:CharacterBody3D=city.npcs[i]
				if Sites.within(city.map_id,actor.position,.3) and not city.session.is_online():
					actor.position=Sites.outside(city.map_id,i);actor.velocity=Vector3.ZERO;actor.reset_physics_interpolation()
			if not city.session.is_online() and Sites.within(city.map_id,city.bunny.position,.3):
				city.bunny.position=Sites.outside(city.map_id);city.bunny.velocity=Vector3.ZERO;city.bunny.reset_physics_interpolation()

func _process(delta:float) -> void:
	if not is_instance_valid(city):return
	timer+=delta
	if timer>=.10 or revision<0:
		timer=0
		refresh_layout()
		sync_closure(city.session.spa_builder(city.map_id))
	if host_only or not is_instance_valid(city.bunny):return
	var near:bool=city.bunny.position.distance_squared_to(Sites.center(city.map_id))<125.*125.
	if near:next_model()
	if timer==0.:
		var site:Dictionary=city.session.spa_site(city.map_id)
		var tips:=int(site.get("tips",0))
		if tips!=last_tips:
			last_tips=tips;Models.set_tips(box,tips)
		if is_instance_valid(tips_label) and city.hud.mode=="spa" and city.hud.overlay.visible:refresh_menu(site)
		if editor.active and city.session.is_online() and not editor.pending and city.session.spa_lease=="":
			editor.close_editor();city.hud.notify("施工连接已结束，地块已重新开放。")
		if near or not guests.is_empty() or not remote_uses.is_empty():
			var live:Dictionary=city.session.spa_live(city.map_id)
			guest_rows=live.get("guests",[]) if near and builder=="" else []
			sync_guests()
			update_use_effects(live.get("uses",{}))
			if city.session.is_online():
				sync_remote(live.get("uses",{}))
				if not local_use.is_empty() and not pending_action and not live.get("uses",{}).has(city.session.active_character_id):
					# A construction notice may arrive ahead of the next motion sample.
					if builder!="":end_personal_use({"position":position_array(Sites.outside(city.map_id))})
		if near or is_instance_valid(spring_audio):update_spring_sound(near)
	if near and not editor.active and not city.preparing:
		walk_guests(delta)
	var soaked:=pool_at(city.bunny.position,current_wet!="") if near and builder=="" else ""
	if soaked!=current_wet:
		current_wet=soaked
		Bathers.set_wet(city.bunny,soaked!="")
		if soaked!="" and models.has(soaked):
			var p:Vector3=nodes[soaked].to_local(city.bunny.global_position)
			Models.splash(models[soaked],Vector2(p.x,p.z),city.bunny.is_running)
	if not remote_uses.is_empty() or (near and city.session.is_online()):
		update_remote_towels()

static func position_array(p:Vector3) -> Array:return [p.x,p.y,p.z]

func pool_at(global_point:Vector3, already_wet:=false) -> String:
	if not Sites.within(city.map_id,global_point):return ""
	var offset:=global_point-Sites.center(city.map_id)
	var cell:=Vector2i(floori(offset.x/5.),floori(offset.z/5.))
	for id:String in pool_cells.get(cell,[]):
		var row:Dictionary=rows[id]
		var p:Vector3=nodes[id].to_local(global_point)
		if p.y<-.4 or p.y>Catalog.surface_height(row.kind)+(2.5 if already_wet else .12):continue
		if Catalog.pool_contains(row.kind,Vector2(p.x,p.z)):return id
	return ""

## One water voice follows the closest spout, independent of how many pools were built.
func update_spring_sound(near:bool) -> void:
	var closest:=20.*20.
	var source:Vector3
	var heard:=false
	if near and builder=="" and city.session.settings.sound and Sites.within(city.map_id,city.bunny.position,21.):
		for id:String in rows:
			if Catalog.ITEMS[rows[id].kind].group!="pool":continue
			var at:Vector3=nodes[id].position+Vector3.UP*.75
			var distance_:float=city.bunny.position.distance_squared_to(at)
			if distance_<closest:
				source=at;closest=distance_;heard=true
	if not heard:
		if is_instance_valid(spring_audio) and spring_audio.playing:spring_audio.stop()
		return
	if not is_instance_valid(spring_audio):
		spring_audio=AudioStreamPlayer3D.new()
		spring_audio.name="SpringWater";spring_audio.bus="Environment"
		spring_audio.stream=preload("res://assets/audio/ambient/creek.ogg")
		spring_audio.volume_db=-17.;spring_audio.unit_size=3.;spring_audio.max_distance=21.
		spring_audio.panning_strength=.55;add_child(spring_audio)
	spring_audio.position=source
	if not spring_audio.playing:spring_audio.play(fmod(3.7,spring_audio.stream.get_length()))

func can_build_here(point:Vector3) -> bool:
	return Sites.within(city.map_id,point) or point.distance_to(desk_position)<5.1

func target() -> String:
	if not local_use.is_empty():return "leave"
	if city.bunny.position.distance_to(box_position)<2.18:return "tips"
	if city.bunny.position.distance_to(desk_position)<3.6:return "entrance"
	if builder!="" or not Sites.within(city.map_id,city.bunny.position):return ""
	var pool:=pool_at(city.bunny.position)
	if pool!="":return pool
	var closest:=2.45;var chosen:=""
	for id:String in rows:
		var row:Dictionary=rows[id]
		if Catalog.ITEMS[row.kind].group!="facility":continue
		var approach:Vector3=nodes[id].to_global(Catalog.approach(row.kind))
		var dist:=approach.distance_to(city.bunny.position)
		if dist<closest:closest=dist;chosen=id
	return chosen

func show_prompt() -> bool:
	if city.paused or city.sleep_active or city.nap_active or city.talking_npc!="" or not city.session.job().is_empty():return false
	var key:=target()
	if key=="":return false
	var caption:=""
	match key:
		"leave":caption="E   结束使用，起身离开"
		"tips":caption="E   领取公共小费 · %d 贝"%maxi(last_tips,0)
		"entrance":caption="E   "+Sites.MAPS[city.map_id].name+(" · 正在施工" if builder!="" else " · 入园与公共建造")
		_:
			var row:Dictionary=rows[key]
			if Catalog.ITEMS[row.kind].group=="pool":
				caption="E   坐下泡汤 · "+str(Catalog.WATERS[row.get("water","clear")].name)
			else:caption="E   使用"+str(Catalog.ITEMS[row.kind].name)+(" · 3 贝 / 瓶" if row.kind=="vending" else "")
	city.current_target="";city.quick_action.clear();city.hud.set_prompt(caption)
	return true

func interact() -> bool:
	if city.paused or city.sleep_active or city.nap_active or city.talking_npc!="" or not city.session.job().is_empty():return false
	var key:=target()
	if key=="":return false
	match key:
		"entrance":city.hud.open_panel("spa")
		"tips":collect()
		"leave":leave()
		_:use(key)
	return true

func collect() -> void:
	if pending_action:return
	pending_action=true;city.session.set_player_position(city.bunny.global_position)
	var result:Dictionary=await city.session.spa_request("spa_collect")
	pending_action=false
	if not is_inside_tree():return
	city.hud.notify(result.get("message","已领取公共小费。"))
	if result.get("ok",false):city.play_tone(697.,.13,.1)
	if city.hud.mode=="spa":refresh_menu(city.session.spa_site(city.map_id))

func use(id:String) -> void:
	if pending_action or not rows.has(id):return
	pending_action=true;city.session.set_player_position(city.bunny.global_position)
	var result:Dictionary=await city.session.spa_request("spa_use",{"id":id})
	pending_action=false
	if not is_inside_tree():return
	if not result.get("ok",false):
		city.hud.notify(result.get("message","暂时无法使用。"));return
	start_personal_use(result)
	if result.get("message","")!="":city.hud.notify(result.message)
	city.update_target()

func start_personal_use(use_:Dictionary) -> void:
	if not local_use.is_empty() or not rows.has(use_.id):return
	local_use=use_.duplicate()
	if not local_use.has("exit"):local_use.exit=position_array(nodes[use_.id].to_global(Catalog.approach(rows[use_.id].kind))+Vector3.UP*.05)
	Bathers.start(city.bunny,rows[use_.id],int(use_.slot),nodes[use_.id].global_transform)

func leave() -> void:
	if pending_action or local_use.is_empty():return
	pending_action=true
	var result:Dictionary=await city.session.spa_request("spa_leave")
	pending_action=false
	if not is_inside_tree():return
	if not result.get("ok",false):
		if builder=="":city.hud.notify(result.get("message","请稍后再试。"));return
	end_personal_use(result)
	if result.get("message","")!="":city.hud.notify(result.message)
	city.update_target()

func end_personal_use(result:Dictionary={}) -> void:
	if local_use.is_empty():return
	var pos:Array=result.get("position",local_use.get("exit",position_array(Sites.outside(city.map_id))))
	Bathers.finish(city.bunny,Vector3(pos[0],pos[1],pos[2]))
	local_use.clear()
	city.session.set_player_position(city.bunny.position)

func sync_remote(uses:Dictionary) -> void:
	if not is_instance_valid(city.online_view):return
	for id:String in city.online_view.replicas:
		var actor:CharacterBody3D=city.online_view.replicas[id].actor
		var use_:Dictionary=uses.get(id,{})
		if use_.is_empty():
			if remote_uses.erase(id):
				Bathers.finish(actor,actor.position)
		elif rows.has(use_.id) and remote_uses.get(id,"")!=use_.id:
			if remote_uses.has(id):Bathers.finish(actor,actor.position)
			Bathers.start(actor,rows[use_.id],int(use_.slot),nodes[use_.id].global_transform)
			remote_uses[id]=use_.id
	for id:String in remote_uses.keys():
		if not city.online_view.replicas.has(id):remote_uses.erase(id)

func update_remote_towels() -> void:
	if not is_instance_valid(city.online_view):return
	for replica:Dictionary in city.online_view.replicas.values():
		var actor:CharacterBody3D=replica.actor
		Bathers.set_wet(actor,builder=="" and pool_at(actor.position,actor.head.has_node("SpaTowel"))!="")

func update_use_effects(uses:Dictionary) -> void:
	var active:Dictionary={}
	for use_:Dictionary in uses.values():active[use_.id]=true
	for guest:Dictionary in guest_rows:
		if guest.phase=="use":active[guest.id]=true
	for id:String in active.keys()+active_models.keys():
		if active.has(id)!=active_models.has(id) and models.has(id):
			Models.set_active(models[id],active.has(id))
	active_models=active

func sync_guests() -> void:
	var alive:Dictionary={}
	for guest:Dictionary in guest_rows:
		var key:String=guest.key
		alive[key]=true
		if not guests.has(key):
			var actor:=Animals.create(guest.species)
			actor.name="SpaGuest_"+key.validate_node_name();actor.network_replica=true;actor.network_grounded=true
			actor.collision_layer=0;actor.collision_mask=0
			add_child(actor)
			actor.position=Sites.center(city.map_id)+Vector3(guest.x,.035,guest.z)
			actor.sleep_collision_layer=0;actor.reset_physics_interpolation()
			var clothes:Dictionary=[{"body":"overalls_sage","head":"beret_honey"},{"body":"oxford_shirt_tide","neck":"kerchief_pine"},{"body":"duffle_berry","head":"pompom_cap_frost"}][absi(key.hash())%3]
			Outfit.apply(actor,clothes)
			var tag:=G.text3d(actor,guest.name,Vector3.UP*(actor.rig_profile.mood_height+.36),20,Color("ffffe4"))
			tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED;tag.outline_size=4;tag.visibility_range_end=10.
			guests[key]={"actor":actor,"use":"","row":guest}
		var state:Dictionary=guests[key];state.row=guest
		var desired:String=guest.id if guest.phase=="use" and rows.has(guest.id) else ""
		if state.use!=desired:
			if state.use!="":Bathers.finish(state.actor,state.actor.position)
			state.use=desired
			if desired!="":Bathers.start(state.actor,rows[desired],guest.slot,nodes[desired].global_transform)
	for key:String in guests.keys():
		if not alive.has(key):guests[key].actor.queue_free();guests.erase(key)

func walk_guests(delta:float) -> void:
	var c:=Sites.center(city.map_id)
	for state:Dictionary in guests.values():
		var g:Dictionary=state.row
		var actor:CharacterBody3D=state.actor
		if state.use=="":
			var destination:=c+Vector3(g.x,.035,g.z)
			var separation:=actor.position.distance_to(destination)
			actor.walking=separation>.025
			actor.animation_speed=2.55
			if actor.walking:
				actor.step_phase+=delta*6.2
				actor.position=actor.position.move_toward(destination,delta*3.2)
			actor.set_visual_heading(lerp_angle(actor.visual_heading(),float(g.yaw),1.-exp(-delta*14.)))
		Bathers.set_wet(actor,pool_at(actor.position)!="")

func menu(hud:CanvasLayer) -> void:
	var site:Dictionary=city.session.spa_site(city.map_id)
	var card:=UI.panel(Color("e1ebe2"),16,19);hud.content.add_child(card)
	card.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var frame:=UI.column(12);card.add_child(frame)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	frame.add_child(scroll)
	var list:=UI.column(10)
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	menu_revision=-1
	bath_list=UI.label("",20)
	bath_list.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;list.add_child(bath_list)
	var note:=UI.label("沿池边台阶入水，按 E 坐下。SPA 设施在正面使用，头巾和原穿搭随出入水自动切换。",17,UI.INK)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;list.add_child(note)
	tips_label=UI.label("",18,UI.GREEN);list.add_child(tips_label)
	guest_book=UI.label("",16,UI.MUTED)
	guest_book.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;list.add_child(guest_book)
	var buttons:=UI.row(8);frame.add_child(buttons)
	begin_button=UI.button("公共建造",editor.begin,true);begin_button.name="SpaBegin";buttons.add_child(begin_button)
	collect_button=UI.button("收取小费",collect);collect_button.name="SpaCollect";buttons.add_child(collect_button)
	refresh_menu(site)

func refresh_menu(site:Dictionary) -> void:
	if not is_instance_valid(tips_label):return
	if menu_revision!=int(site.get("revision",-1)):
		menu_revision=int(site.revision)
		var titles:=PackedStringArray()
		for row:Dictionary in site.get("elements",[]):
			if Catalog.ITEMS[row.kind].group=="pool":
				titles.append("%s · %s"%[Catalog.ITEMS[row.kind].name,Catalog.WATERS[row.get("water","clear")].name])
		bath_list.text="　/　".join(titles) if not titles.is_empty() else "等待布置第一座汤池"
	tips_label.text="%s   ·   到访 %d 人次   ·   入口小费 %d 贝"%["施工中" if builder!="" else "营业中",int(site.get("visits",0)),int(site.get("tips",0))]
	begin_button.disabled=builder!=""
	collect_button.disabled=builder!="" or int(site.get("tips",0))==0
	var notes:=PackedStringArray()
	for visitor:Dictionary in guest_rows:
		for profile:Array in Visitors.VISITORS:
			if profile[0]==visitor.name:
				notes.append("%s喜欢%s和%s"%[profile[0],Catalog.WATERS[profile[2]].name,Catalog.ITEMS[profile[3]].name])
				break
	guest_book.visible=not notes.is_empty()
	guest_book.text="今日汤客　"+"　/　".join(notes)

func _exit_tree() -> void:
	if is_instance_valid(spring_audio):spring_audio.stop();spring_audio.stream=null
