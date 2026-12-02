extends SceneTree
## Inspect the top faces actually drawn by the renderer. Coplanar positive-area
## intersections between differently colored triangles can alternate with camera depth.
const Sites=preload("res://scripts/spa/sites.gd")
const Grounds=preload("res://scripts/spa/grounds.gd")
const Models=preload("res://scripts/spa/models.gd")
const Catalog=preload("res://scripts/spa/catalog.gd")
const AREA_LIMIT:=.0004 # square metres; a 2 cm square of competing finishes
var conflicts:Array[String]=[]
var faces:=0
var examined:=0
var competing:=0
var joins:=0
var beds:=0
var bins:Dictionary={}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for map_id:String in Sites.MAPS:
		var plot:=Node3D.new();root.add_child(plot);Grounds.build(plot,map_id,true)
		var promenade:Node3D=plot.get_node("Promenade")
		var floor_:Array[MeshInstance3D]=[promenade.get_node("TerracePaving"),promenade.get_node("WelcomeLanding"),promenade.get_node("Walkway")]
		for index in 2:check_join(map_id,floor_[index],floor_[index+1])
		plot.free()
	for kind:String in Catalog.ITEMS:
		if Catalog.ITEMS[kind].group!="pool":continue
		bins.clear()
		var model:=Models.make(kind,"clear");root.add_child(model)
		for sub:String in ["Craftwork","Water"]:compare_pool_faces(kind,model.get_node(sub),sub=="Water")
		model.free()
		beds+=1
	var known_conflict:=detect_control()
	print("SPA_MATERIAL_SEAMS controls=",known_conflict," decks=",joins," pools=",beds," top_faces=",faces," overlapping_bounds=",examined," different_finishes=",competing," conflicts=",conflicts.size())
	for i in mini(conflicts.size(),16):print("CONFLICT ",conflicts[i])
	var ok:=joins==10 and beds==8 and faces>2600 and examined>100 and known_conflict and conflicts.is_empty()
	print("SPA_MATERIAL_RESULT ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func detect_control() -> bool:
	# Two colored, overlapping caps must fail, then a raised one must pass.
	const Art=preload("res://scripts/spa/art_mesh.gd")
	var initial:=conflicts.size()
	var mesh:=Art.new();mesh.box(Vector3.ZERO,Vector3.ONE,"e43b3b");mesh.box(Vector3(.43,0,0),Vector3.ONE,"3b75e4")
	var node:=MeshInstance3D.new();node.mesh=mesh.mesh_resource();bins.clear()
	compare_pool_faces("positive_control",node,false)
	var detected:=conflicts.size()>initial
	conflicts.resize(initial)
	mesh=Art.new();mesh.box(Vector3.ZERO,Vector3.ONE,"e43b3b");mesh.box(Vector3(.43,.02,0),Vector3.ONE,"3b75e4")
	node.mesh=mesh.mesh_resource();bins.clear();compare_pool_faces("separated_control",node,false)
	node.free()
	return detected and conflicts.size()==initial

func check_join(map_id:String,first:MeshInstance3D,second:MeshInstance3D) -> void:
	# In this shared local coordinate system +Z points to the original shore.
	# Read the actual mesh dimensions and transforms, including the bridge rise.
	var rear_box:=first.mesh.get_aabb();var front_box:=second.mesh.get_aabb()
	var rear_end:=first.transform*Vector3(0,rear_box.end.y,rear_box.end.z)
	var front_begin:=second.transform*Vector3(0,front_box.end.y,front_box.position.z)
	var overlap:=rear_end.z-front_begin.z
	if absf(overlap)>.001 or absf(rear_end.y-front_begin.y)>.002:
		conflicts.append("%s %s/%s overlap %.5f m, height discontinuity %.5f m"%[map_id,first.name,second.name,overlap,rear_end.y-front_begin.y])
	joins+=1

func compare_pool_faces(kind:String,part:MeshInstance3D,water:bool) -> void:
	var arrays:=part.mesh.surface_get_arrays(0)
	var points:PackedVector3Array=part.transform*arrays[Mesh.ARRAY_VERTEX]
	var ids:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var colors:PackedColorArray=PackedColorArray() if water else arrays[Mesh.ARRAY_COLOR]
	var finishes:PackedVector2Array=PackedVector2Array() if water else arrays[Mesh.ARRAY_TEX_UV2]
	for i in range(0,ids.size(),3):
		var a:=points[ids[i]];var b:=points[ids[i+1]];var c:=points[ids[i+2]]
		if normals[ids[i]].y<.97 or maxf(absf(a.y-b.y),absf(a.y-c.y))>.0002:continue
		var p:=Vector2(a.x,a.z);var q:=Vector2(b.x,b.z);var r:=Vector2(c.x,c.z)
		if absf((q-p).cross(r-p))<=AREA_LIMIT*2:continue
		var poly:=PackedVector2Array([p,q,r]);var bounds:=Rect2(p,Vector2.ZERO).expand(q).expand(r)
		var appearance:="water" if water else "%s/%d"%[colors[ids[i]].to_html(false),int(finishes[ids[i]].x)]
		var row:={"poly":poly,"bounds":bounds,"finish":appearance,"id":faces};faces+=1
		var low:=Vector2i((bounds.position*1.5).floor());var high:=Vector2i((bounds.end*1.5).floor())
		var tested:Dictionary={}
		for z in range(low.y,high.y+1):
			for x in range(low.x,high.x+1):
				var key:=Vector3i(x,roundi(a.y*2000.),z)
				if not bins.has(key):bins[key]=[]
				for other:Dictionary in bins[key]:
					if tested.has(other.id) or not bounds.intersects(other.bounds):continue
					tested[other.id]=true;examined+=1
					if other.finish==appearance:continue
					competing+=1
					for clip:PackedVector2Array in Geometry2D.intersect_polygons(poly,other.poly):
						var area:=0.
						for j in range(1,clip.size()-1):area+=(clip[j]-clip[0]).cross(clip[j+1]-clip[0])*.5
						if absf(area)>AREA_LIMIT:conflicts.append("%s at y=%.4f x/z=%s: %s / %s, %.5f m²"%[kind,a.y,clip[0],appearance,other.finish,absf(area)])
				bins[key].append(row)
