extends Node3D
const G := preload("res://scripts/geometry.gd")
const RIBS := 20
var canopy := Node3D.new()
static var paper: ArrayMesh
static var surface: StandardMaterial3D

static func point(angle: float, u: float) -> Vector3:
	return Vector3(.88*u*cos(angle),-.36*pow(u,1.56),.88*u*sin(angle))

static func make_paper() -> ArrayMesh:
	if paper != null: return paper
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in RIBS:
		for j in 4:
			for corner:Vector2i in [Vector2i(0,0),Vector2i(1,1),Vector2i(1,0),Vector2i(0,0),Vector2i(0,1),Vector2i(1,1)]:
				var a := TAU*(i+corner.x)/RIBS
				var p := point(a,(j+corner.y)/4.)
				st.set_uv(Vector2(.5+p.x*.556,.5+p.z*.556))
				st.set_normal(Vector3(.39*p.x,1.,.39*p.z).normalized())
				st.add_vertex(p)
	paper=st.commit()
	return paper

func setup() -> void:
	var bamboo := G.mat("9e6740")
	G.capsule(self,Vector3(0,-.14,0),Vector3(0,1.73,0),.022,bamboo)
	G.capsule(self,Vector3(0,-.18,0),Vector3(0,.055,0),.034,G.mat("724438"))
	add_child(canopy)
	canopy.position.y=1.71
	if surface==null:
		surface=StandardMaterial3D.new()
		surface.albedo_texture=preload("res://assets/dance/plum_parasol.svg")
		surface.cull_mode=BaseMaterial3D.CULL_DISABLED
		surface.roughness=.83
		surface.backlight_enabled=true
		surface.backlight=Color(.27,.19,.14)
	G.mesh(canopy,make_paper(),Vector3.ZERO,surface,"PlumBlossomPaper")
	for i in RIBS:
		var a := TAU*i/RIBS
		var inner := point(a,.55)-Vector3.UP*.013
		var tip := point(a,1.018)-Vector3.UP*.016
		G.capsule(canopy,Vector3.DOWN*.03,inner,.009,bamboo)
		G.capsule(canopy,inner,tip,.010,bamboo)
		if i%2==0: G.capsule(canopy,Vector3.DOWN*.36,inner,.013,bamboo)
	G.ball(canopy,Vector3.UP*.016,Vector3(.066,.045,.066),G.mat("a65344"))

func pose(beat: float, head: Vector3) -> void:
	var gather := 1.-smoothstep(.2,2.2,beat)+smoothstep(20.6,23.6,beat)
	var aperture := 1.-.66*gather
	canopy.scale=Vector3(aperture,sqrt(1.-.883*aperture*aperture)/.342,aperture)
	var dip := smoothstep(3.9,5.5,beat)-smoothstep(6.3,8.1,beat)+smoothstep(11.4,13.9,beat)-smoothstep(14.1,15.7,beat)
	# The paper crown tips outward around the actual wrist. Keep its slope
	# relative to the floor while the dancer bows and pivots underneath.
	var outward:Vector3=global_position-head
	outward.y=0.
	outward=outward.normalized().rotated(Vector3.UP,deg_to_rad(11.*sin(beat*PI/6.)))
	# A raised parasol crosses overhead on the two single-foot turns.
	# Open into the low diagonal on the approach, then lift only as the
	# palm rises. A low wrist keeps the rim on the outside of the face.
	var turn:=smoothstep(8.,9.15,beat)-smoothstep(10.7,11.75,beat)+smoothstep(15.5,16.8,beat)-smoothstep(18.55,19.55,beat)
	var high:=smoothstep(-.80,-.39,global_position.y-head.y)
	var sweep:=turn*high
	outward=outward.rotated(Vector3.UP,-.38*sweep)
	var lean:=deg_to_rad(51.+7.*dip+3.*cos(beat*PI/6.)-42.*sweep)
	var axis:=Vector3.UP*cos(lean)+outward*sin(lean)
	var front:=Vector3.UP.cross(outward).normalized()
	var desired:=Basis(front,axis,front.cross(axis)).orthonormalized()
	basis=get_parent_node_3d().global_basis.orthonormalized().inverse()*desired
	canopy.rotation.y = TAU*(smoothstep(1.2,4.,beat)+smoothstep(6.,11.,beat)+smoothstep(15.,19.5,beat))
