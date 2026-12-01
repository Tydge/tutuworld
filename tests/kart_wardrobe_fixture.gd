extends RefCounted
## Disposable appearance used to check the actual garment materials on both rigs.
const EQUIPMENT := {"head":"beret_honey","body":"overalls_honey","neck":"scarf_red"}
const DESIGN := {"color":"315d89","accent":"f1cd70","pattern":"sprig"}

static func wear(state:Dictionary) -> void:
	for item in EQUIPMENT.values():state.inventory[item]=1
	state.equipment=EQUIPMENT.duplicate()
	state.clothing_designs[EQUIPMENT.body]=DESIGN.duplicate()

static func dressed(actor:CharacterBody3D) -> bool:
	for slot in EQUIPMENT:
		var root:Node3D=actor.head if slot=="head" else actor.visual
		var clothing:=root.get_node_or_null("Wardrobe_"+slot)
		if clothing==null or not clothing.is_visible_in_tree():return false
	var expected:=preload("res://scripts/appearance/fabric_material.gd").texture(DESIGN.pattern)
	for mesh in actor.visual.get_node("Wardrobe_body").find_children("*","MeshInstance3D",true,false):
		var mat:Material=mesh.get_active_material(0)
		if not mat is ShaderMaterial or mat.shader!=preload("res://assets/shaders/fabric.gdshader"):continue
		var dye:Color=mat.get_shader_parameter("dye")
		var accent:Color=mat.get_shader_parameter("accent")
		if dye.is_equal_approx(Color(DESIGN.color)) and accent.is_equal_approx(Color(DESIGN.accent)) and mat.get_shader_parameter("fabric_mask")==expected and mat.get_shader_parameter("patterned"):return true
	return false

