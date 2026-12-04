extends SceneTree
## Check the submerged legs and torso against the triangles of each real basin.
const Animals = preload("res://scripts/characters/animal_factory.gd")
const Bathers = preload("res://scripts/spa/bathers.gd")
const Catalog = preload("res://scripts/spa/catalog.gd")
const Models = preload("res://scripts/spa/models.gd")

var problems: Array[String] = []
var cases := 0
var collar_gap := Vector2(INF, -INF)
var lowest_mouth := INF
var least_clearance := INF

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for entry: Array in Catalog.POOLS:
		var id: String = entry[0]
		var pool := Models.make(id)
		root.add_child(pool)
		pool.position = Vector3(25, 7.85, -11)
		pool.rotation.y = PI * .5
		var shell: TriangleMesh = pool.get_node("Craftwork").mesh.generate_triangle_mesh()
		var surface: MeshInstance3D = pool.get_node("Water")
		var water_vertices: PackedVector3Array = surface.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var water_y := surface.to_global(water_vertices[0]).y
		for species: String in ["bunny", "cat_teacher", "panda"]:
			var actor = Animals.create(species)
			root.add_child(actor)
			actor.set_physics_process(false)
			Bathers.set_wet(actor, true)
			for seat in Catalog.slots(id).size():
				Bathers.start(actor, {"kind":id}, seat, pool.global_transform)
				for frame in 80: actor.animate_pose(1.0 / 60.0)
				measure(pool, shell, actor, id, seat, water_y)
			actor.free()
		pool.free()
	print("SPA_BATH_CLEARANCE seats_with_all_bodies=", cases, " neck_minus_water_m=", collar_gap,
			" lowest_mouth_m=", lowest_mouth, " body_above_basin_m=", least_clearance)
	for problem in problems: print("FAIL ", problem)
	quit(0 if problems.is_empty() else 1)

func measure(pool: Node3D, shell: TriangleMesh, actor, id: String, slot: int, water_y: float) -> void:
	cases += 1
	var context := "%s/%d/%s" % [id, slot, actor.rig_profile.species_id]
	var collar: float = actor.visual.to_global(actor.rig_profile.neck_center).y - water_y
	collar_gap.x = minf(collar_gap.x, collar)
	collar_gap.y = maxf(collar_gap.y, collar)
	var clearance := INF
	var mouth := INF
	var towel := INF
	var closest := ""
	for part: MeshInstance3D in actor.visual.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or part.name == "InkOutline": continue
		var path := str(actor.visual.get_path_to(part))
		var face := path.begins_with("Head/Mouth/")
		var cloth := path.begins_with("Head/SpaTowel/")
		if path.begins_with("Head/") and not face and not cloth: continue
		var xform := pool.global_transform.affine_inverse() * part.global_transform
		for s in part.mesh.get_surface_count():
			var points: PackedVector3Array = part.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for vertex in points:
				var p: Vector3 = xform * vertex
				var above_water := p.y + pool.global_position.y - water_y
				if face: mouth = minf(mouth, above_water)
				if cloth: towel = minf(towel, above_water)
				if above_water > .05: continue
				var hit := shell.intersect_segment(Vector3(p.x, 1.38, p.z), Vector3(p.x, -.08, p.z))
				if hit.is_empty(): continue
				var separation: float = p.y - hit.position.y
				if separation < clearance:
					clearance = separation
					closest = "%s at %s" % [path, p]
	lowest_mouth = minf(mouth, lowest_mouth)
	least_clearance = minf(clearance, least_clearance)
	if not is_finite(mouth) or not is_finite(towel) or not is_finite(clearance) or collar < -.015 or collar > .055 or mouth < .13 or towel < .7 or clearance < -.008:
		problems.append("%s collar %.3f, mouth %.3f, towel %.3f, solid %.3f %s" %
				[context, collar, mouth, towel, clearance, closest])
