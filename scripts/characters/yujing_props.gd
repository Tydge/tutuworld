extends Node3D
## Lightweight stage pieces attached to the solved paw tips. Cloth and fish
## articulation run from the same emote age as the feet on spectator clients.
const G := preload("res://scripts/geometry.gd")
const L := preload("res://scripts/jade/dance_lessons.gd")
const Music := preload("res://scripts/characters/yujing_score.gd")
var dance: String
var hands: Array[Node3D] = []
var drum: Node3D
var tail: Node3D
var silk: Array[MeshInstance3D] = []
var drum_length := .38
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
	body_depth = profile.body_radii.z
	hip_y = profile.body_center.y-.13
	for i in 2:
		hands.append(joint(self))
	match dance:
		L.SLEEVE:
			for i in 2:
				var strip := G.mesh(hands[i],ImmediateMesh.new(),Vector3.ZERO,textile(),"WaterSleeve")
				strip.custom_aabb = AABB(Vector3(-2,-2,-2),Vector3(4,4,4))
				silk.append(strip)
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
		L.PEACOCK:
			for i in 2: make_plumes(hands[i],-1. if i==0 else 1.)
		L.FISH: make_fish(hands[1])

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

func make_plumes(hand: Node3D, side: float) -> void:
	for i in 3:
		var plume := joint(hand)
		plume.rotation.z = -side*deg_to_rad(27.+i*22.)
		var len_ := .16+i*.025
		G.capsule(plume,Vector3.ZERO,Vector3.UP*len_,.008,G.mat("b69948"))
		var at := Vector3.UP*len_
		G.ball(plume,at,Vector3(.043,.093,.014),G.mat("287c70"))
		G.ball(plume,at+Vector3(0,.015,.012),Vector3(.030,.045,.009),G.mat("cfab50"))
		G.ball(plume,at+Vector3(0,.018,.020),Vector3(.021,.030,.007),G.mat("204d70"))

func make_fish(grip: Node3D) -> void:
	var red := G.mat("e75a38",.75,.23)
	var gold := G.mat("ffbf65",.8,.3)
	G.capsule(grip,Vector3(0,-.10,0),Vector3(0,.39,0),.018,G.mat("977046"))
	var fish := joint(grip,Vector3(.03,.51,0))
	G.ball(fish,Vector3.ZERO,Vector3(.36,.19,.15),gold)
	for i in [-1,0,1]:
		var rib := TorusMesh.new()
		rib.inner_radius=.167;rib.outer_radius=.18;rib.rings=28;rib.ring_segments=5
		var m := G.mesh(fish,rib,Vector3(i*.13,0,0),red)
		m.rotation.z=PI*.5
		m.scale=Vector3(1.09 if i==0 else 1.,1,.88 if i==0 else .82)
	for side in [-1.,1.]:
		G.ball(fish,Vector3(.23,.05,side*.108),Vector3(.065,.065,.035),G.mat("fff2b9"))
		G.ball(fish,Vector3(.242,.052,side*.136),Vector3(.036,.04,.017),G.mat("382d31"))
		var fin := G.ball(fish,Vector3(-.02,-.04,side*.164),Vector3(.11,.037,.07),red)
		fin.rotation.z=.37
	tail = joint(fish,Vector3(-.27,0,0))
	for side in [-1.,1.]:
		var lobe := G.ball(tail,Vector3(-.12,side*.066,0),Vector3(.16,.07,.04),red)
		lobe.rotation.z=-side*.46
	G.ball(fish,Vector3(-.025,.163,0),Vector3(.16,.064,.032),red)
	G.capsule(fish,Vector3(.19,-.14,0),Vector3(.19,-.31,0),.012,red)
	G.ball(fish,Vector3(.19,-.32,0),Vector3(.022,.052,.022),red)

# In a cast the fabric billows out of the lead wrist; on a low wrist it
# pools into a narrower arc. A travelling fold delays the tip on reversals.
func sleeve(index: int, beat: float, paw: Vector3) -> void:
	var mesh := silk[index].mesh as ImmediateMesh
	mesh.clear_surfaces()
	var side := -1. if index==0 else 1.
	var phase := beat*PI/3.+index*2.3
	var lift := smoothstep(.40,1.08,paw.y)
	# Two panels meet along a soft longitudinal fold: rose selvedge, ivory
	# silk crest and pale jade lining. Both long edges follow the same cast.
	for band in 2:
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for k in 25:
			var t := k/24.
			var wave := phase-4.6*t
			var billow := sin(PI*t)
			var x := side*(.94*t+(.22+.16*lift)*sin(wave)*billow+.32*t*lift)
			var y := -.47*t+(.38+.35*lift)*sin(wave+.85)*billow+.44*lift*t*cos(phase-3.8*t)
			y = maxf(y,.16-paw.y)
			var z := .14*t+.36*billow*cos(wave)+.14*t*sin(phase*.75-t*4.)
			var width := lerpf(.075,.145,t)+.032*billow
			var twist := .72*sin(wave)+.48*sin(phase+t*5.)
			for lane in [band,band+1]:
				var edge: float = lane-1.
				var fold := (1.-absf(edge))*.055*sin(wave+.4)
				var color: Color = [Color("e2a7a9"),Color("fffaee"),Color("a4d3cb")][lane]
				mesh.surface_set_color(color.lerp(Color("ffeddb"),(1.-t)*.58))
				mesh.surface_set_normal(Vector3(0,.45+.2*edge,.88).normalized())
				mesh.surface_add_vertex(Vector3(x,y+edge*width*cos(twist),z+edge*width*sin(twist)+fold))
		mesh.surface_end()

func pose(beat: float, left: Vector3, right: Vector3) -> void:
	hands[0].position=left
	hands[1].position=right
	match dance:
		L.SLEEVE:
			sleeve(0,beat,left)
			sleeve(1,beat,right)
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
		L.PEACOCK:
			hands[0].rotation.z=.42*sin(beat*PI/2.)
			hands[1].rotation.z=-.52*cos(beat*PI/2.)
		L.FISH:
			hands[1].rotation = Vector3(.22*sin(beat*PI*.5),.39*sin(beat*PI*.5),.35*sin(beat*PI/2.+.4))
			tail.rotation.y=.72*sin(beat*PI*1.6)

