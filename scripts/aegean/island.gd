extends RefCounted
const L=preload("res://scripts/aegean/layout.gd")
const M=preload("res://scripts/aegean/masonry.gd")
const G=preload("res://scripts/geometry.gd")
static func coast_point(z: float,i: int) -> Vector3:
	var west:=L.west(z);var east:=maxf(west+.1,L.east(z))
	var width:=east-west;var x:float
	if i<0:
		var edge:=L.base(west,z);var dx:=float(-i)
		return Vector3(west-dx*(1.9+sin(z*.11)*.38),lerpf(edge,-2.5,pow(dx/5.,.8)),z)
	if i>197:return Vector3(east+(i-197)*2.4,lerpf(L.foot(east,z),-2.5,(i-197.)/5.),z)
	var dense:=minf(width*.79,167.)
	x=west+dense*i/167. if i<=167 else lerpf(west+dense,east,(i-167.)/30.)
	return Vector3(x,L.foot(x,z),z)
static func terrain(root: Node3D,banks: RefCounted) -> void:
	var rng:=RandomNumberGenerator.new();rng.seed=42181
	for strip in range(10):
		var m:=M.new();var from:float=L.CENTER.y-L.RADII.y+strip*40
		var rows:Array=[]
		for j in range(41):
			var row:=PackedVector3Array()
			for i in range(-5,203):row.append(banks.grade(coast_point(from+j,i)))
			rows.append(row)
		for j in 40:
			for i in range(rows[j].size()-1):
				var a:Vector3=rows[j][i];var b:Vector3=rows[j][i+1];var c:Vector3=rows[j+1][i+1];var d:Vector3=rows[j+1][i]
				var coast:=i<5 or i>=202
				var col:String
				if coast:
					col=["755d61","8b6962","a27b68","c2977b","a28a77"][clampi(i if i<5 else 206-i,0,4)]
					if absf(a.z-L.QUAY_Z)<32. and a.y<2.:col="d0b78d"
				else:
					var shrubs:=sin(a.x*.041+a.z*.019)+cos(a.z*.057-a.x*.025)
					col="b5a77a" if shrubs>.65 else "c8b98d" if shrubs>-.6 else "d3bfa0"
					if a.x-L.west(a.z)<90. and a.z> -127. and a.z<101.:col="b3aa97"
				var pigment:=M.ink(col)*rng.randf_range(.992,1.008);pigment.a=1.
				banks.emit_triangle(m,a,b,c,pigment);banks.emit_triangle(m,a,c,d,pigment)
		var tile:=m.build(root,"CalderaBank%d"%strip)
		var surf:=ShaderMaterial.new();surf.shader=preload("res://assets/shaders/aegean/ground.gdshader");surf.set_shader_parameter("tuff",load("res://assets/terrain/aegean/caldera_tuff.jpg"));surf.set_shader_parameter("flagstones",preload("res://assets/terrain/village_stone_paving_v1.png"));tile.material_override=surf
		var body:=StaticBody3D.new();body.name="Ground";body.collision_layer=8;tile.add_child(body)
		var collision:=CollisionShape3D.new();collision.shape=tile.mesh.create_trimesh_shape();body.add_child(collision)
static func distant_shores(root: Node3D) -> void:
	preload("res://scripts/aegean/caldera_shores.gd").build(root)
static func countryside(root: Node3D) -> void:
	var rng:=RandomNumberGenerator.new();rng.seed=8384
	var m:=M.new()
	for i in 540:
		var z:=rng.randf_range(-222,151);var x:=rng.randf_range(L.west(z)+2.,L.east(z)-3.)
		if Rect2(38,-52,71,66).has_point(Vector2(x,z)) or (z> -145 and z<111 and x<L.west(z)+91.):continue
		var p:=L.point(Vector2(x,z))
		var garden:=z< -118. and x<55. and L.SpaSites.landscape_distance("aegean",Vector2(x,z))<3.8
		if i%7==0:
			if garden:continue
			m.turned(p,Vector2(.26,.25),[Vector2(1,0),Vector2(.65,2.45)],"766e53",8)
			for side in 3:
				var a:=side*2.1;m.ellipsoid(p+Vector3(cos(a)*.9,2.55+side*.11,sin(a)*.9),Vector3(1.6,1.05,1.45),["798661","8a9268","9ca176"][side])
		else:
			var size_:=Vector3(rng.randf_range(.6,1.7),rng.randf_range(.2,.7),rng.randf_range(.5,1.35))
			if not garden:m.ellipsoid(p,size_,"aa9a86" if i%3 else "98966d")
	m.build(root,"OliveAndThyme")
