extends Node3D
## Lightweight stage pieces attached to the solved paw tips. Cloth and prop
## articulation run from the same emote age as the feet on spectator clients.
const G := preload("res://scripts/geometry.gd")
const L := preload("res://scripts/jade/dance_lessons.gd")
const Music := preload("res://scripts/characters/yujing_score.gd")
var dance: String
var hands: Array[Node3D] = []
var drum: Node3D
var parasol: Node3D
var lion: Node3D
var sleeves: Node3D
var drum_length := .38
var head_center: Vector3
var body_depth: float
var hip_y: float
static var fabric: StandardMaterial3D
static var kerchief_mesh: ArrayMesh

func joint(parent: Node3D, at: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = at
	return n

static func textile() -> StandardMaterial3D:
	if fabric == null:
		fabric = StandardMaterial3D.new()
		fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
		fabric.vertex_color_use_as_albedo = true
		fabric.vertex_color_is_srgb = true
		fabric.roughness = .79
	return fabric

func setup(id: String, profile) -> void:
	dance = id
	head_center = profile.head_center
	body_depth = profile.body_radii.z
	hip_y = profile.body_center.y-.13
	for i in 2:
		hands.append(joint(self))
	match dance:
		L.SLEEVE:
			sleeves = preload("res://scripts/characters/water_silk.gd").new()
			add_child(sleeves)
			sleeves.setup(profile.species_id)
		L.DRUM:
			make_drum()
			for baton in hands:
				G.capsule(baton, Vector3.DOWN*.06, Vector3.UP*.30, .018, G.mat("95502e"))
				G.ball(baton,Vector3.UP*.31,Vector3.ONE*.039,G.mat("f3ca77"))
				G.capsule(baton,Vector3.DOWN*.05,Vector3(.035,-.20,-.025),.019,G.mat("ce393a"))
		L.PIPA: make_pipa(hands[0])
		L.YANGGE:
			for hand in hands:
				G.mesh(hand,kerchief(),Vector3.ZERO,textile(),"SilkFlower")
		L.PARASOL:
			parasol = preload("res://scripts/characters/paper_parasol.gd").new()
			hands[1].add_child(parasol)
			parasol.setup()
		L.LION:
			lion = preload("res://scripts/characters/lion_costume.gd").new()
			add_child(lion)
			lion.setup(profile)

func make_drum() -> void:
	drum = joint(self,Vector3(0,hip_y,body_depth+.19))
	drum.rotation_degrees = Vector3(5,10,80)
	var red := G.mat("ab302b")
	var gold := G.mat("e6b34e")
	var skin := G.mat("ebc293")
	G.ball(drum,Vector3.ZERO,Vector3(.21,drum_length+.012,.21),red)
	for sign_ in [-1.,1.]:
		var y: float = sign_*drum_length*.83
		G.cylinder(drum,Vector3.UP*y,.165,.045,gold)
		G.cylinder(drum,Vector3.UP*(y+sign_*.027),.15,.012,skin)
	for i in 12:
		var a := TAU*i/12.
		var b := TAU*(i+.5)/12.
		var middle := Vector3(.213*cos(a),0,.213*sin(a))
		for sign_ in [-1.,1.]:
			G.capsule(drum,middle,Vector3(.167*cos(b),sign_*drum_length*.80,.167*sin(b)),.009,gold)
	G.capsule(self,Vector3(-.28,hip_y+.39,body_depth*.76),Vector3(.16,hip_y+.10,body_depth+.19),.035,G.mat("ad3936"))

func make_pipa(grip: Node3D) -> void:
	var wood := G.mat("865029")
	var spruce := G.mat("edbc75")
	var ivory := G.mat("fff0bd")
	G.ball(grip,Vector3(0,-.53,0),Vector3(.21,.29,.085),wood)
	G.ball(grip,Vector3(0,-.52,.055),Vector3(.192,.267,.04),spruce)
	G.ball(grip,Vector3(0,-.31,0),Vector3(.126,.22,.065),wood)
	G.box(grip,Vector3(0,-.08,.014),Vector3(.085,.49,.077),wood)
	G.capsule(grip,Vector3(0,.14,.01),Vector3(0,.23,-.062),.04,wood)
	for i in 4:
		var side := -1. if i%2==0 else 1.
		G.capsule(grip,Vector3(0,.05+i*.032,0),Vector3(side*.098,.05+i*.032,-.019),.021,wood)
	for i in 8:
		G.box(grip,Vector3(0,-.40+i*.055,.067),Vector3(.103,.012,.018),ivory)
	G.box(grip,Vector3(0,-.60,.10),Vector3(.14,.027,.022),wood)
	for i in 4:
		var x := (i-1.5)*.019
		G.capsule(grip,Vector3(x,-.60,.117),Vector3(x,.15,.06),.0035,ivory)
	for sign_ in [-1.,1.]:
		G.ball(grip,Vector3(sign_*.119,-.50,.09),Vector3(.018,.041,.008),G.mat("995436"))

static func kerchief() -> ArrayMesh:
	if kerchief_mesh != null: return kerchief_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radii := [0.,.22,.68,.76,.93,1.]
	var colors := ["f8c05e","fff0ac","cc354d","f7b74d","dc4760","f9da8a"]
	for band in range(radii.size()-1):
		for i in 48:
			for corner in [[i,band],[i+1,band+1],[i,band+1],[i,band],[i+1,band],[i+1,band+1]]:
				var a := TAU*float(corner[0])/48.
				var u: float = radii[corner[1]]
				var r := u*(.29+.049*cos(4.*a)+.016*cos(8.*a))
				st.set_color(Color(colors[corner[1]]))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(r*cos(a),.095*u*u*sin(4.*a+.4)+.1*u,r*sin(a)))
	kerchief_mesh = st.commit()
	return kerchief_mesh

func pose(beat: float, left: Vector3, right: Vector3) -> void:
	hands[0].position=left
	hands[1].position=right
	match dance:
		L.SLEEVE:
			sleeves.pose(beat,left,right)
		L.DRUM:
			for i in 2:
				var side := -1. if i==0 else 1.
				# Drum local +Y points toward stage left. Aim the beater at
				# its own head on contact; open out and up in the rebound.
				var target := drum.transform * Vector3(0,-side*(drum_length*.83+.032),0)
				var stroke := Music.strike(beat,Music.DRUM_LEFT if i==0 else Music.DRUM_RIGHT)
				var down: Vector3 = (target-hands[i].position).normalized()
				var up := Vector3(side*.48,.83,.24).normalized()
				hands[i].quaternion = Quaternion(Vector3.UP,up.slerp(down,stroke).normalized())
				hands[i].scale = Vector3(1.,lerpf(1.,clampf(target.distance_to(hands[i].position)/.31,.62,1.65),stroke),1.)
		L.PIPA:
			var back := smoothstep(5.,8.,beat)*(1.-smoothstep(16.,18.,beat))
			# The instrument rests across the back during both mural poses.
			hands[0].position.z = lerpf(maxf(left.z,body_depth+.05),minf(left.z,-body_depth-.05),back)
			hands[0].basis = Basis(Vector3.UP, PI*back)*Basis(Vector3.BACK,deg_to_rad(lerpf(37.,-75.,back)))
		L.YANGGE:
			for i in 2:
				var side := -1. if i==0 else 1.
				hands[i].rotation = Vector3(.74+.40*sin(beat*PI+i*1.6),side*beat*PI*2.,side*(.24+.36*cos(beat*PI*.5)))
		L.PARASOL: parasol.pose(beat,to_global(head_center))
		L.LION: lion.pose(beat)
