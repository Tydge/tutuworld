extends SceneTree
const DB=preload("res://scripts/services/game_data.gd")
const J=preload("res://scripts/jade/layout.gd")
const Paint=preload("res://scripts/jade/court_ground.gd")
var failures:=0
func check(ok: bool,label_: String) -> void:
	print("PASS " if ok else "FAIL ",label_)
	if not ok:failures+=1
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var s:=preload("res://scripts/services/session.gd").new()
	s.name="Session";root.add_child(s)
	s.create_character("青团","bunny","scarf_green")
	s.state().map_id="jade";s.state().player_position=J.arrival()
	var city=load("res://scenes/jade.tscn").instantiate()
	root.add_child(city);current_scene=city
	while city.preparing or city.camera==null or not city.navigation.ready_for_paths:await process_frame
	await physics_frame
	var grass: Image
	for part in city.scenery.get_children():
		if part is MeshInstance3D and str(part.name).begins_with("Terrace") and part.material_override is ShaderMaterial:
			grass=part.material_override.get_shader_parameter("courts").get_image()
			break
	var space: PhysicsDirectSpaceState3D=city.get_world_3d().direct_space_state
	var counts:={"apple":0,"orange":0}
	for source in DB.resources("jade"):
		if not DB.is_tree_fruit(source.item):continue
		var tree: Node3D=city.scenery.get_node("FruitTrees/"+source.id)
		var fruit: Node3D=city.resources[source.id]
		var foot:=tree.global_position
		var side:=J.point(foot.x,foot.z+1.85)
		var ground:=space.intersect_ray(PhysicsRayQueryParameters3D.create(side+Vector3.UP*2,side-Vector3.UP,1|8))
		var marker: Color=grass.get_pixel(Paint.coord(foot.x),Paint.coord(foot.z))
		var approach: PackedVector3Array=city.navigation.path_between(J.point(0,188),side)
		check(not ground.is_empty() and absf(ground.position.y-side.y)<.4 and maxf(marker.a,maxf(marker.r,marker.g))<.12 and J.dry_footing(side) and approach.size()>1 and approach[-1].distance_to(side)<4.,source.id+" has a reachable position on dry grass")
		check(tree.is_ancestor_of(fruit) and fruit.visible and fruit.get_child(0).multimesh.instance_count==5 and tree.find_children("*","StaticBody3D",true,false).size()==1,source.id+" bears five fruit and has a solid trunk")
		if counts[source.item]==0:
			city.bunny.position=side;s.set_player_position(side)
			city.update_target()
			check(city.current_target==source.id,source.id+" is the nearest interaction")
			city.interact()
			check(s.job().get("verb","")=="gather" and s.job().get("target","")==source.id,source.id+" starts picking via the interaction key")
			city.cancel_action()
		counts[source.item]+=1
	check(counts=={"apple":10,"orange":10},"Ten fruit-bearing trees of each variety")
	var equipment: Dictionary=s.state().equipment.duplicate(true)
	var inventory: Dictionary=s.state().inventory.duplicate(true)
	city.hud.open_panel("workshop")
	var hud=city.hud
	hud.filters.workshop="clothing";hud.rebuild();await process_frame
	var trials:=0
	for b in hud.content.find_children("*","Button",true,false):
		if not b.has_meta("try_on_item"):continue
		var id: String=b.get_meta("try_on_item")
		b.pressed.emit()
		check(not b.disabled and b.button_pressed and hud.character_sheet.preview.equipment.get(DB.item(id).slot)==id,"Try on workshop garment "+id)
		trials+=1
	check(trials>=6 and s.state().inventory==inventory and s.state().equipment==equipment,"Trying the full pattern collection preserves inventory and actual equipment")
	hud.shop_preview_reset.pressed.emit()
	check(hud.character_sheet.preview.equipment==equipment,"Restore worn clothes in the workshop")
	hud.close_panel();hud.open_panel("workshop")
	check(hud.shop_preview_overrides.is_empty() and hud.character_sheet.preview.equipment==equipment,"Closing the workshop clears the fitting")
	hud.close_panel()
	city.queue_free();s.queue_free()
	await process_frame
	await process_frame
	print("JADE_ORCHARD_WALK failures=",failures)
	quit(0 if failures==0 else 1)
