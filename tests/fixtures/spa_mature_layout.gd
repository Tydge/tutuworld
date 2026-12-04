extends RefCounted
## A long-running caldera resort with accessible cross aisles, eight waters and service points.
const Catalog=preload("res://scripts/spa/catalog.gd")
const Paths=preload("res://scripts/spa/paths.gd")
const Rules=preload("res://scripts/spa/rules.gd")
var scene:Node3D
var event:Dictionary={}
var last_tick:=0
var previous:Array[float]=[]

static func layout(at_capacity:=false) -> Array:
	var rows:=[]
	var waters:=Catalog.WATERS.keys()
	for line in 5:
		for column in 6:
			var x:float=-16.+6.5*column
			var z:float=[-16.,-8.,0.,8.,15.][line]
			rows.append({"id":"spring_%d_%d"%[line,column],"kind":"pool_cedar","water":waters[(line*6+column)%waters.size()],"x":x,"z":z,"rot":0})
			if line==4:continue
			var decor:String=["lanterns","noren","stone_steps"][(line+column)%3]
			if column in [2,3] or line==3:decor="noren"
			rows.append({"id":"walk_%d_%d"%[line,column],"kind":decor,"x":x,"z":z+4.,"rot":0})
		if line<4:
			var facility:String=["vending","steam","shower","vending"][line]
			rows.append({"id":"service_%d"%line,"kind":facility,"x":0.,"z":11.5 if line==3 else -12.+8.*line,"rot":1})
	if at_capacity:
		fill_garden(rows)
	return rows

## Keep the thirty pools and their guest routes. Use walk-through furnishings
## in the remaining gaps to exercise the maximum legal purchase and model count.
static func fill_garden(rows:Array) -> void:
	var occupied:Array[Rect2]=[]
	for row:Dictionary in rows:occupied.append(Paths.footprint(row))
	for item in [["stone_steps",12],["lanterns",22],["noren",Rules.MAX_ITEMS]]:
		var placed:=0
		for half_x in range(-39,40):
			for half_z in range(-39,40):
				if placed>=item[1] or rows.size()>=Rules.MAX_ITEMS:break
				var row:={"id":"fill_%d"%rows.size(),"kind":item[0],"x":half_x*.5,"z":half_z*.5,"rot":0}
				for turns in 2:
					row.rot=turns
					var area:=Paths.footprint(row)
					if not Rules.SQUARE.encloses(area):continue
					if occupied.any(func(other:Rect2):return area.intersects(other)):continue
					occupied.append(area)
					rows.append(row)
					placed+=1
					break
			if placed>=item[1] or rows.size()>=Rules.MAX_ITEMS:break

func watch_arrival(world:Node3D) -> void:
	scene=world
	RenderingServer.frame_post_draw.connect(frame)

func frame() -> void:
	if not is_instance_valid(scene):
		stop()
		return
	var now:=Time.get_ticks_usec()
	if last_tick:
		var elapsed:float=(now-last_tick)/1000.
		if event.is_empty() and preload("res://tests/fixtures/spa_bathing_evidence.gd").garden_visitors(scene)>0:
			event={"trigger":"visible_resident_enters_40m_garden","previous_ms":previous.duplicate(),"current_and_next_ms":[]}
		if not event.is_empty():
			event.current_and_next_ms.append(elapsed)
			if event.current_and_next_ms.size()==3:stop()
		previous.append(elapsed)
		if previous.size()>2:previous.pop_front()
	last_tick=now

func stop() -> void:
	if RenderingServer.frame_post_draw.is_connected(frame):RenderingServer.frame_post_draw.disconnect(frame)

static func describe(world:Node3D,rows:Array) -> Dictionary:
	var paths:=Paths.new(rows)
	var entry:=Rules.gate(world.map_id)
	var pools:=0
	var facilities:=0
	var decor:=0
	for row:Dictionary in rows:
		match Catalog.ITEMS[row.kind].group:
			"pool":
				if not paths.path(entry,paths.doors[row.id]).is_empty():pools+=1
			"facility":facilities+=1
			"decor":decor+=1
	var shaders:Dictionary={}
	var meshes:=0
	var active:=0
	var by_material:Dictionary={}
	for node:Node in world.find_children("*","GeometryInstance3D",true,false):
		var mesh:Mesh
		if node is MeshInstance3D:mesh=node.mesh
		elif node is MultiMeshInstance3D and node.multimesh:mesh=node.multimesh.mesh
		else:continue
		if not mesh:continue
		meshes+=1
		var on_instance:Dictionary={}
		for index in mesh.get_surface_count():
			var material:Material=node.material_override
			if not material:
				material=node.get_active_material(index) if node is MeshInstance3D else mesh.surface_get_material(index)
			if material is ShaderMaterial and material.shader:
				if not by_material.has(material):
					by_material[material]=material.shader.resource_path.get_file() if "instance uniform" in material.shader.code else ""
				var name_:String=by_material[material]
				if not name_.is_empty():on_instance[name_]=true
		if on_instance.is_empty():continue
		active+=1
		for name_:String in on_instance:shaders[name_]=int(shaders.get(name_,0))+1
	return {"map":world.map_id,"rendering_method":RenderingServer.get_current_rendering_method(),"reachable_pools":pools,"facilities":facilities,"decorations":decor,"scene_mesh_instances":meshes,"instances_using_shader_parameters":active,"pool_water_instances":int(shaders.get("spring_water.gdshader",0)),"instance_shaders":shaders}
