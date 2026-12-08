extends Node3D
const Sites=preload("res://scripts/spa/sites.gd")
const Catalog=preload("res://scripts/spa/catalog.gd")
const Models=preload("res://scripts/spa/models.gd")
const Rules=preload("res://scripts/spa/rules.gd")
const Paths=preload("res://scripts/spa/paths.gd")
const View=preload("res://scripts/building/editor_view.gd")
const Grid=preload("res://scripts/building/grid_layout.gd")
const G=preload("res://scripts/geometry.gd")
var spa:Node3D
var city:Node3D
var active:=false
var pending:=false
var lease:=""
var base_site:Dictionary={}
var draft:Array=[]
var access_issue:=""
var history:Array=[]
var future:Array=[]
var brush:=""
var selected:=""
var moving:=""
var water:="clear"
var temperature:=""
var rotation_step:=0
var heading:=.3
var pitch:=.82
var distance_:=61.
var focus:=Vector3.ZERO
var top_down:=false
var ui:CanvasLayer
var display:Node3D
var placed:Dictionary={}
var grid:MeshInstance3D
var preview:Node3D
var outline:MeshInstance3D
var tint:StandardMaterial3D
var stamp:=""
var orbit_drag:=false
var press_at:=Vector2.ZERO
var last_point:=Vector2.INF
var serial:=0

func begin() -> void:
	if active or pending:return
	if not city.session.job().is_empty() or city.sleep_active or city.nap_active:
		city.hud.notify("请先结束手里的事情，再开始施工。");return
	pending=true
	city.session.set_player_position(city.bunny.global_position)
	var result:Dictionary=await city.session.spa_request("spa_begin")
	pending=false
	if not is_inside_tree():return
	if not result.get("ok",false):
		city.hud.notify(str(result.get("message","暂时无法开工。")));return
	lease=result.lease
	active=true
	city.hud.close_panel()
	spa.end_personal_use(result)
	if result.has("position"):
		city.bunny.global_position=Vector3(result.position[0],result.position[1],result.position[2])
		city.bunny.reset_physics_interpolation()
	city.bunny.velocity=Vector3.ZERO
	city.bunny.can_move=false
	city.paused=true
	city.hud.hide()
	city.marker.hide()
	base_site=city.session.spa_site(city.map_id).duplicate(true)
	base_site.revision=int(result.revision)
	draft=base_site.elements.duplicate(true);history.clear();future.clear()
	access_issue=Rules.access_issue(city.map_id,draft)
	brush="";selected="";moving="";rotation_step=0;water="clear";temperature=""
	focus=Sites.center(city.map_id);heading=.36;pitch=.85;distance_=61.;top_down=false
	display=Node3D.new();display.name="SpaDraft";add_child(display)
	spa.objects.hide()
	grid=MeshInstance3D.new()
	var plane:=PlaneMesh.new();plane.size=Vector2.ONE*Sites.SIZE
	grid.mesh=plane;grid.position=focus+Vector3.UP*.025
	var material:=ShaderMaterial.new();material.shader=preload("res://assets/shaders/build_grid.gdshader")
	grid.material_override=material
	grid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	display.add_child(grid)
	tint=StandardMaterial3D.new();tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	outline=G.box(display,Vector3.ZERO,Vector3.ONE,tint,"Footprint")
	outline.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;outline.hide()
	redraw()
	ui=preload("res://scripts/spa/editor_panel.gd").new();ui.editor=self;add_child(ui)
	update_camera()
	set_process(true)

func selected_row() -> Dictionary:
	for row:Dictionary in draft:
		if row.id==selected:return row
	return {}

func help_text() -> String:
	if moving!="":return "点击空地移动「%s」 · R 旋转 · Esc 取消"%Catalog.ITEMS[brush].name
	if brush!="":return "%s · 点击空地摆放 · R 旋转 · Esc 取消"%Catalog.ITEMS[brush].description
	if selected!="":return "已选「%s」 · 可移动、旋转、收回，选中汤池可换泉质、调水温。"%Catalog.ITEMS[selected_row().kind].name
	return "点击物件选取，或从下方目录选购。右键环顾 · 中键 / WASD 平移 · 滚轮缩放"

func redraw() -> void:
	var alive:Dictionary={}
	for row:Dictionary in draft:
		alive[row.id]=true
		var key:="%s/%s/%s"%[row.kind,row.get("water",""),row.get("temperature","")]
		var obj:Node3D=placed.get(row.id)
		if not is_instance_valid(obj) or obj.get_meta("appearance_key")!=key:
			if is_instance_valid(obj):obj.free()
			obj=Models.make(row.kind,row.get("water","clear"),row.get("temperature",""))
			obj.set_meta("appearance_key",key);display.add_child(obj);placed[row.id]=obj
		obj.transform=Sites.from_row(city.map_id,row)
		obj.visible=row.id!=moving
	for id:String in placed.keys():
		if not alive.has(id):
			placed[id].free();placed.erase(id)
	stamp="";last_point=Vector2.INF
	if is_instance_valid(ui):ui.refresh()

func clear_preview() -> void:
	if is_instance_valid(preview):preview.free()
	preview=null;stamp="";last_point=Vector2.INF
	if is_instance_valid(outline):outline.hide()

func select_tool() -> void:
	brush="";moving="";selected="";clear_preview();redraw()

func choose_kind(kind:String) -> void:
	if pending or not Catalog.ITEMS.has(kind):return
	select_tool();brush=kind;rotation_step=0
	ui.refresh()

func choose_water(id:String) -> void:
	if pending or not Catalog.WATERS.has(id):return
	water=id;clear_preview()
	var row:=selected_row()
	if not row.is_empty() and Catalog.ITEMS[row.kind].group=="pool" and moving=="":
		var changed:=row.duplicate();changed.water=water
		changed.temperature=Catalog.temperature_for(row)
		change(with_row(changed))
	else:ui.refresh()

func chosen_temperature() -> String:
	return Catalog.default_temperature(water) if temperature=="" else temperature

func choose_temperature(value:String) -> void:
	if pending or value not in ["hot","cold"]:return
	temperature=value
	clear_preview()
	var row:=selected_row()
	if moving=="" and not row.is_empty() and Catalog.ITEMS[row.kind].group=="pool" and Catalog.temperature_for(row)!=value:
		var changed:=row.duplicate()
		changed.temperature=value
		change(with_row(changed))
	else:ui.refresh()

func begin_move() -> void:
	var row:=selected_row()
	if pending or row.is_empty():return
	moving=selected;brush=row.kind;rotation_step=int(row.rot);water=row.get("water",water)
	if row.has("water"):temperature=Catalog.temperature_for(row)
	clear_preview();redraw()

func turn() -> void:
	if pending:return
	if brush!="":
		rotation_step=(rotation_step+1)%4;last_point=Vector2.INF
		return
	var row:=selected_row()
	if not row.is_empty():
		var changed:=row.duplicate();changed.rot=(int(row.rot)+1)%4
		change(with_row(changed))

func remove_selected() -> void:
	if pending or selected=="":return
	var next:=draft.filter(func(row):return row.id!=selected)
	brush="";moving="";selected="";clear_preview()
	change(next)

func with_row(row:Dictionary) -> Array:
	var rows:Array=draft.duplicate()
	for i in rows.size():
		if rows[i].id==row.id:
			rows[i]=row;return rows
	rows.append(row)
	return rows

func change(next:Array) -> bool:
	var checked:=Rules.validate(city.map_id,next,false)
	if not checked.ok:
		ui.message(checked.message,true);return false
	history.append(draft);future.clear()
	if history.size()>50:history.pop_front()
	draft=checked.elements;access_issue=Rules.access_issue(city.map_id,draft);redraw();return true

func undo() -> void:
	if pending or history.is_empty():return
	future.append(draft);draft=history.pop_back();access_issue=Rules.access_issue(city.map_id,draft);select_tool()

func redo() -> void:
	if pending or future.is_empty():return
	history.append(draft);draft=future.pop_back();access_issue=Rules.access_issue(city.map_id,draft);select_tool()

func point_at(mouse:Vector2) -> Vector2:
	var c:=Sites.center(city.map_id)
	var hit:Variant=Plane(Vector3.UP,c.y).intersects_ray(city.camera.project_ray_origin(mouse),city.camera.project_ray_normal(mouse))
	if hit==null:return Vector2.INF
	return Vector2(hit.x-c.x,hit.z-c.z).snapped(Vector2.ONE*Grid.STEP)

func row_at(point:Vector2) -> Dictionary:
	for row:Dictionary in draft:
		if Paths.footprint(row).has_point(point):return row
	return {}

func candidate(point:Vector2,id:String) -> Dictionary:
	var row:={"id":id,"kind":brush,"x":point.x,"z":point.y,"rot":rotation_step}
	if Catalog.ITEMS[brush].group=="pool":
		row.water=water
		row.temperature=chosen_temperature()
	return row

func paint_footprint(row:Dictionary,color:Color) -> void:
	var bounds_:=Paths.footprint(row)
	var c:=Sites.center(city.map_id)
	outline.position=Vector3(c.x+row.x,c.y+.048,c.z+row.z)
	outline.scale=Vector3(bounds_.size.x,.035,bounds_.size.y)
	tint.albedo_color=color;outline.show()

func hover(point:Vector2) -> void:
	if point==last_point:return
	last_point=point
	if point==Vector2.INF or absf(point.x)>22. or absf(point.y)>22.:
		outline.hide()
		if is_instance_valid(preview):preview.hide()
		return
	if brush=="":
		var row:=row_at(point)
		if row.is_empty():row=selected_row()
		if row.is_empty():outline.hide()
		else:paint_footprint(row,Color(.21,.80,.67,.42))
		return
	var obj:=candidate(point,moving if moving!="" else "__preview")
	var checked:=Rules.validate(city.map_id,with_row(obj),false)
	var next_stamp:=brush+"/"+water+"/"+chosen_temperature()
	if not is_instance_valid(preview) or stamp!=next_stamp:
		if is_instance_valid(preview):preview.free()
		preview=Models.make(brush,water,chosen_temperature());display.add_child(preview);stamp=next_stamp
	preview.transform=Sites.from_row(city.map_id,obj);preview.show()
	var issue:String=Rules.access_issue(city.map_id,checked.elements) if checked.ok else checked.message
	var highlight:=Color(.18,.82,.57,.42)
	if not checked.ok:highlight=Color(.94,.23,.14,.66)
	elif not issue.is_empty():highlight=Color(.94,.62,.14,.66)
	paint_footprint(obj,highlight)
	ui.message(help_text() if issue.is_empty() else issue,not issue.is_empty())

func click_at(point:Vector2) -> void:
	if pending or point==Vector2.INF:return
	if brush=="":
		var row:=row_at(point);selected=row.get("id","");water=row.get("water",water)
		if row.has("water"):temperature=Catalog.temperature_for(row)
		last_point=Vector2.INF;ui.refresh();hover(point);return
	serial+=1
	var id:=moving if moving!="" else "spa_%x_%x"%[Time.get_ticks_usec(),serial]
	var row:=candidate(point,id)
	if change(with_row(row)) and moving!="":
		moving="";brush="";selected=id;clear_preview();redraw()

func update_camera() -> void:
	View.frame(city.camera,focus,heading,pitch,distance_,top_down,get_viewport().get_visible_rect().size.y,223.)
	last_point=Vector2.INF

func toggle_view() -> void:
	top_down=not top_down;update_camera()

func pan(v:Vector2) -> void:
	focus+=Vector3(v.x,0,v.y).rotated(Vector3.UP,0. if top_down else heading)
	var c:=Sites.center(city.map_id)
	focus.x=clampf(focus.x,c.x-20,c.x+20);focus.z=clampf(focus.z,c.z-20,c.z+20)
	update_camera()

func _process(delta:float) -> void:
	if not active or pending or ui.notice.visible:return
	var direction:=Input.get_vector("move_left","move_right","move_up","move_down")
	if not direction.is_zero_approx():pan(direction*delta*distance_*.38)
	var mouse:=get_viewport().get_mouse_position()
	if get_viewport().gui_get_hovered_control()==null:hover(point_at(mouse))
	else:hover(Vector2.INF)

func _unhandled_input(event:InputEvent) -> void:
	if not active or pending or ui.notice.visible:return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("pause"):
			if brush!="" or selected!="":select_tool()
			else:ui.confirm_close()
		elif event.keycode==KEY_R:turn()
		elif event.keycode in [KEY_BACKSPACE,KEY_DELETE]:remove_selected()
		elif (event.ctrl_pressed or event.meta_pressed) and event.keycode==KEY_Z:
			if event.shift_pressed:redo()
			else:undo()
		elif (event.ctrl_pressed or event.meta_pressed) and event.keycode==KEY_Y:redo()
		elif event.is_action_pressed("build_mode",false,true):ui.confirm_close()
		else:return
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:click_at(point_at(event.position))
			MOUSE_BUTTON_RIGHT:
				if event.pressed:orbit_drag=false;press_at=event.position
				elif not orbit_drag:select_tool()
			MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					distance_=clampf(distance_*(.91 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.1),12.,83.)
					update_camera()
			_:return
	elif event is InputEventMouseMotion:
		if event.button_mask&MOUSE_BUTTON_MASK_RIGHT:
			orbit_drag=orbit_drag or event.position.distance_to(press_at)>4.
			heading-=event.relative.x*.006;pitch=clampf(pitch+event.relative.y*.005,.3,1.38)
			if orbit_drag:top_down=false;update_camera()
		elif event.button_mask&MOUSE_BUTTON_MASK_MIDDLE:
			pan(-event.relative*distance_*.0014)
		else:return
	else:return
	get_viewport().set_input_as_handled()

func publish() -> void:
	if not active or pending:return
	var checked:=Rules.validate(city.map_id,draft,true)
	if not checked.ok:
		ui.message(checked.message,true);return
	pending=true;ui.refresh();ui.message("正在结算并开放温泉…")
	var result:Dictionary=await city.session.spa_request("spa_finish",{"lease":lease,"revision":base_site.revision,"elements":draft})
	pending=false
	if not is_inside_tree():return
	if not result.get("ok",false):
		ui.refresh();ui.message(result.get("message","无法开放温泉。"),true);return
	close_editor()
	city.hud.notify("温泉重新开放，客人可以入场了。")

func discard() -> void:
	if not active or pending:return
	pending=true
	var result:Dictionary=await city.session.spa_request("spa_cancel",{"lease":lease})
	pending=false
	if not is_inside_tree():return
	if not result.get("ok",false):
		ui.message(result.get("message","未能结束施工。"),true);return
	close_editor()

func close_editor() -> void:
	if not active:return
	active=false;set_process(false);lease=""
	placed.clear();clear_preview()
	remove_child(display);display.queue_free()
	remove_child(ui);ui.queue_free()
	spa.objects.show()
	city.camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	city.camera_focus=city.bunny.position+Vector3.UP*1.35
	city.bunny.can_move=true;city.paused=false
	city.hud.show();city.update_camera(1.);city.update_target()
