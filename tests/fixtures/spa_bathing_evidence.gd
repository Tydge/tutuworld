extends RefCounted
const BATHING_FACILITIES := ["sauna", "shower", "footbath", "waterfall", "steam", "bucket", "scrub"]

## Compare the visible water mesh to the animated character, independently of the seat transform.
static func waterline(actor:CharacterBody3D,model:Node3D) -> Dictionary:
	var water:=model.get_node_or_null("Water") as MeshInstance3D
	if water==null or water.mesh==null or not water.is_visible_in_tree():return {}
	var water_y:=water.to_global(water.mesh.get_aabb().get_center()).y
	# All three species attach their actual neck garment at this point on the moving body.
	var neck:Vector3=actor.visual.to_global(actor.rig_profile.neck_center)
	var chin:Vector3=actor.head.to_global(Vector3.DOWN*actor.rig_profile.head_radii.y)
	return {"water_y":water_y,"neck_above_m":neck.y-water_y,"chin_above_m":chin.y-water_y,"eyes_above_m":actor.eyes.global_position.y-water_y,"body_center_above_m":actor.visual.to_global(actor.rig_profile.body_center).y-water_y}

static func neck_deep(sample:Dictionary) -> bool:
	return not sample.is_empty() and absf(sample.neck_above_m)<=.08 and sample.eyes_above_m>.23 and sample.body_center_above_m<-.07

static func wet(actor:CharacterBody3D) -> bool:
	var towel:Node3D=actor.head.get_node_or_null("SpaTowel")
	if towel==null or not towel.is_visible_in_tree():return false
	for item:Node3D in actor.find_children("Wardrobe_*","Node3D",true,false):
		if item.is_visible_in_tree():return false
	return true

static func horizontal(a:Vector3,b:Vector3) -> float:
	return Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z))

static func steam_meshes(pool:Node3D) -> Array[MeshInstance3D]:
	var steam:Array[MeshInstance3D]=[]
	for drawable:MeshInstance3D in pool.find_children("*","MeshInstance3D",true,false):
		if not drawable.is_visible_in_tree() or drawable.mesh==null or not drawable.mesh.get_surface_count():continue
		var mat:=drawable.get_active_material(0) as ShaderMaterial
		if mat and mat.shader and mat.shader.resource_path.get_file() in ["steam.gdshader","pool_steam.gdshader"]:steam.append(drawable)
	return steam

static func ripple_shader(pool:Node3D) -> bool:
	var surface:=pool.get_node_or_null("Water") as MeshInstance3D
	if surface==null or not surface.is_visible_in_tree():return false
	var mat:=surface.get_active_material(0) as ShaderMaterial
	return mat!=null and mat.shader!=null and mat.shader.resource_path.ends_with("/spring_water.gdshader") and mat.get_shader_parameter("ripple_normals")!=null

static func garden_visitors(world:Node3D,using_only:=false) -> int:
	var count:=0
	for visit:Dictionary in world.spa.guests.values():
		var actor:CharacterBody3D=visit.actor
		if not is_instance_valid(actor) or not actor.is_visible_in_tree():continue
		if not preload("res://scripts/spa/sites.gd").within(world.map_id,actor.global_position):continue
		if using_only and (visit.row.get("phase","")!="use" or not actor.action.begins_with("spa_")):continue
		count+=1
	return count
