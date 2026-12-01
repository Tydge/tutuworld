extends RefCounted
## Baked, eroded remnants of the caldera rim across open water.
const Mason = preload("res://scripts/aegean/masonry.gd")
const Cliff = preload("res://assets/shaders/aegean/caldera_rock.gdshader")

static func height_at(local: Vector2, dimensions: Vector3, noise: FastNoiseLite, shift: float) -> float:
	var p := local * Vector2(dimensions.x,dimensions.z)
	var erosion := noise.get_noise_2d(p.x*.47+shift,p.y*.47)
	var rill := absf(noise.get_noise_2d(p.x*.56+shift,p.y*.82))
	var rim := 1.0 - local.length() + erosion*.12 + .055*sin(local.angle()*3.0+shift)
	var strand := smoothstep(-.018,.28,rim)
	# Broad, asymmetric shoulders read as distant islands. Keep erosion at
	# the waterline so the crest has only one or two geological high points.
	var shoulder := smoothstep(-.79,.60,local.x) * smoothstep(-.94,.20,local.y)
	var crest := .32 + .47*shoulder + .18*(1.-local.y*local.y) + .075*erosion
	return -3.1 + dimensions.y*strand*(crest + .072*(1.-rill)*(1.-strand))

static func island(parent: Node3D, center: Vector2, size_: Vector3, heading: float, seed_: int, mat: Material) -> void:
	var noise := FastNoiseLite.new()
	noise.seed=seed_
	noise.frequency=.028
	noise.fractal_octaves=3
	var columns := maxi(19,ceili(size_.x*.47))
	var rows := maxi(19,ceili(size_.z*.47))
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tris := PackedInt32Array()
	for j in range(rows+1):
		for i in range(columns+1):
			var local := Vector2(lerpf(-1.19,1.19,float(i)/columns),lerpf(-1.19,1.19,float(j)/rows))
			var world := center+(local*Vector2(size_.x,size_.z)).rotated(heading)
			points.append(Vector3(world.x,height_at(local,size_,noise,float(seed_%101)),world.y))
	for j in range(rows+1):
		for i in range(columns+1):
			var k := j*(columns+1)+i
			var across := points[k+int(i<columns)]-points[k-int(i>0)]
			var along := points[k+(columns+1)*int(j<rows)]-points[k-(columns+1)*int(j>0)]
			normals.append(along.cross(across).normalized())
			if i==columns or j==rows:continue
			var next := k+columns+1
			if maxf(maxf(points[k].y,points[k+1].y),maxf(points[next].y,points[next+1].y))< -1.5:continue
			tris.append_array(PackedInt32Array([k,k+1,next+1,k,next+1,next]))
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_INDEX]=tris
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var coast:=MeshInstance3D.new();coast.mesh=mesh;coast.material_override=mat
	coast.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(coast)

static func build(world: Node3D) -> void:
	var rim:=Node3D.new();rim.name="CalderaHeadlands";world.add_child(rim)
	var rock:=ShaderMaterial.new();rock.shader=Cliff
	rock.set_shader_parameter("face",load("res://assets/terrain/aegean/caldera_tuff.jpg"))
	# The view from the church looks northwest. Let that sightline escape
	# to open sea with a low headland on one side and a tiny islet offshore.
	island(rim,Vector2(-647,-445),Vector3(122,41,147),.69,291,rock)
	island(rim,Vector2(-645,314),Vector3(103,50,154),-.51,516,rock)
	island(rim,Vector2(-467,201),Vector3(57,21,76),-.59,175,rock)
	island(rim,Vector2(-101,-589),Vector3(123,33,66),.38,446,rock)
	island(rim,Vector2(366,-567),Vector3(149,45,68),.12,673,rock)
	island(rim,Vector2(-391,-136),Vector3(26,11,16),.12,181,rock)
	build_anchorage(world)

static func build_anchorage(world: Node3D) -> void:
	var positions := [Vector3(-119,-.72,-36),Vector3(-148,-.72,17),Vector3(-136,-.72,91),Vector3(-206,-.72,-64)]
	for i in positions.size():
		var vessel := Node3D.new()
		vessel.name="AnchoredCutter%d"%i
		vessel.position=positions[i]
		vessel.rotation.y=[.35,1.01,-.7,.63][i]
		vessel.scale=Vector3.ONE*[1.05,.81,.75,1.24][i]
		world.add_child(vessel)
		var m:=Mason.new()
		var length_:=4.45;var beam:=1.1
		var hull: String=["3c565e","544d4d","405469","465a67"][i]
		for side in [-1.,1.]:
			for j in 14:
				var a:=float(j)/14.;var b:=float(j+1)/14.
				var bow:=Vector3(side*beam*pow(maxf(.001,sin(a*PI)),.65),.55+absf(a-.5)*.6,(a-.5)*length_*2.)
				var stern:=Vector3(side*beam*pow(maxf(.001,sin(b*PI)),.65),.55+absf(b-.5)*.6,(b-.5)*length_*2.)
				var keel_a:=Vector3(bow.x*.51,-.34,bow.z*.94);var keel_b:=Vector3(stern.x*.51,-.34,stern.z*.94)
				m.face(bow,stern,keel_b,keel_a,Vector3(side,.08,0).normalized(),hull)
				m.face(bow,stern,Vector3(0,stern.y,stern.z),Vector3(0,bow.y,bow.z),Vector3.UP,"d8c7a3")
		m.box(Vector3(0,.89,.62),Vector3(1.28,.48,2.07),"e2d7c1")
		m.box(Vector3(0,1.14,.62),Vector3(1.38,.09,2.2),"a68e70")
		m.box(Vector3(0,4.4,-.48),Vector3(.1,7.8,.1),"7a684f")
		var head:=Vector3(0,8.0,-.49);var tack:=Vector3(.05,1.56,-.24);var clew:=Vector3(.07,1.45,2.74)
		var belly:=(head+tack+clew)/3.+Vector3(.35,.0,.0)
		for pair in [[head,tack],[tack,clew],[clew,head]]:
			var a:Vector3=pair[0];var b:Vector3=pair[1]
			var n:Vector3=(b-a).cross(belly-a).normalized()
			m.polygon([a,b,belly],n,Mason.ink("fff1cf"));m.polygon([b,a,belly],-n,Mason.ink("eadcc3"))
		var far_sail:=m.build(vessel,"CanvasAndGunwales")
		far_sail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
