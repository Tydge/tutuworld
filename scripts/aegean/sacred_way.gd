extends Node3D
const L=preload("res://scripts/aegean/layout.gd")
const M=preload("res://scripts/aegean/masonry.gd")
const Art=preload("res://scripts/aegean/architecture.gd")
const Greens=preload("res://scripts/aegean/flowers.gd")
const P=preload("res://scripts/city/prop_collisions.gd")
const G=preload("res://scripts/geometry.gd")
const CREAM:="e7dcc7"
const CAP:="f2e8d4"
var oil_lamps:Array[Node]=[]
var stair_finish:ShaderMaterial
func warmth(value:float) -> void:
	if stair_finish==null:
		stair_finish=M.landmark_material(get_node("CalderaStairs"),1)
	stair_finish.set_shader_parameter("evening_accents",value)
	if oil_lamps.is_empty():oil_lamps=find_children("OilLamp*","OmniLight3D",true,false)
	for light:OmniLight3D in oil_lamps:
		light.visible=value>.02;light.light_energy=value*2.7
static func edge(i:int) -> Vector3:
	var dir:Vector3=L.SACRED_WAY[mini(i+1,L.SACRED_WAY.size()-1)]-L.SACRED_WAY[maxi(0,i-1)]
	dir.y=0.;return dir.normalized().cross(Vector3.UP)
static func marker(parent:Node3D,point:Vector3,small:bool) -> void:
	var lamp:=OmniLight3D.new();lamp.name="OilLamp";lamp.position=point;lamp.omni_range=4.9 if small else 8.0;lamp.omni_attenuation=1.25;lamp.light_color=Color("ffaa60");lamp.shadow_enabled=false;lamp.distance_fade_enabled=true;lamp.distance_fade_begin=38.;lamp.distance_fade_length=12.;parent.add_child(lamp)
static func coping(m:RefCounted,a:Vector3,b:Vector3,side:Vector3,thick:float,low:float,high:float,tint:String) -> void:
	var off:=side.normalized()*thick*.5
	m.face(a-off+Vector3.UP*high,b-off+Vector3.UP*high,b+off+Vector3.UP*high,a+off+Vector3.UP*high,Vector3.UP,CAP)
	for n in [-1,1]:
		m.face(a+off*n+Vector3.UP*low,b+off*n+Vector3.UP*low,b+off*n+Vector3.UP*high,a+off*n+Vector3.UP*high,side.normalized()*n,tint)
static func arch_gate(parent:Node3D,p:Vector3,heading:float) -> void:
	var n:=Art.group(parent,"GardenGate",p);n.rotation.y=heading
	var m:=M.new()
	# An arcade carries the gate over the steep seaward edge of the upper terrace.
	# The piers descend past the local bank, including at the outer corners.
	for side:float in [-1.,1.]:
		var z:=side*1.72
		for hand:float in [-1.,1.]:
			m.box(Vector3(hand*1.80,-4.63,z),Vector3(.72,8.32,.55),"d4c6ad")
			m.box(Vector3(hand*1.80,-1.69,z),Vector3(.85,.20,.67),"e5d8bf")
		preload("res://scripts/aegean/basilica.gd").arch(m,Vector3(0,-2.83,z),1.47,.52,.50,true,"e3d4ba")
	m.box(Vector3(0,-.57,.04),Vector3(4.30,1.14,3.82),"e3d5be")
	m.box(Vector3(0,-.02,.04),Vector3(4.40,.15,3.91),"eae0ce")
	var foundation:=StaticBody3D.new();foundation.collision_layer=8;n.add_child(foundation)
	var slab:=CollisionShape3D.new();var bounds:=BoxShape3D.new();bounds.size=Vector3(4.36,.37,3.85);slab.shape=bounds;slab.position=Vector3(0,-.14,.04);foundation.add_child(slab)
	# A garden portal opens onto the actual side landing. The cobalt leaves are folded against the walls.
	for side in [-1,1]:
		m.box(Vector3(side*1.17,1.52,0),Vector3(.52,2.24,.62),"e2d5bd");m.box(Vector3(side*1.17,.20,0),Vector3(.67,.4,.78),CAP)
		m.box(Vector3(side*1.17,2.66,0),Vector3(.64,.18,.71),CAP)
		for board in 8:
			m.box(Vector3(side*.94,.90,(board+.5)*.16),Vector3(.10,1.87+sin(board*.36)*.12,.15),["265b92","326a9a","2b608e"][board%3])
		for y:float in [.32,1.28]:m.box(Vector3(side*.94,y,.63),Vector3(.16,.10,1.28),"376f9a")
		P.box(n,"GardenJamb",Vector3(side*1.17,1.2,0),Vector3(.52,2.4,.62))
	preload("res://scripts/aegean/basilica.gd").arch(m,Vector3(0,2.72,0),.91,.60,.58,true,"e7d9c1")
	var rng:=RandomNumberGenerator.new();rng.seed=9492
	Greens.espalier(m,rng,Vector3(-1.47,.03,.37),1.)
	m.build(n,"GateAndBlueBoards")
static func stall(parent:Node3D,p:Vector3,turn:float,use:int) -> void:
	var n:=Art.group(parent,"EveningMarket",p);n.rotation.y=turn
	var m:=M.new();var rng:=RandomNumberGenerator.new();rng.seed=621+use
	# The street is level at the counter. The seaward end sits on a masonry plinth.
	var bottom:=p.y
	for x:float in [-1.91,1.91]:
		for z:float in [-1.22,1.22]:
			var corner:=n.global_transform*Vector3(x,0,z)
			bottom=minf(bottom,L.foot(corner.x,corner.z)-.32)
	var depth:=maxf(.18,p.y-bottom)
	m.box(Vector3(0,-depth*.5,0),Vector3(4.16,depth,2.83),"d3c5ae")
	m.box(Vector3(0,-.01,0),Vector3(4.25,.14,2.93),"e8dcc5")
	var body:=StaticBody3D.new();body.collision_layer=8;n.add_child(body)
	var collision:=CollisionShape3D.new();var slab:=BoxShape3D.new()
	slab.size=Vector3(4.16,depth,2.83);collision.shape=slab;collision.position.y=-depth*.5;body.add_child(collision)
	for side in [-1,1]:
		for end in [-1,1]:m.box(Vector3(side*1.44,1.54,end*.69),Vector3(.10,3.08,.10),"90795a")
	m.box(Vector3(0,.82,0),Vector3(3.2,.18,1.52),"a78761")
	for y:float in [.18,.62]:m.box(Vector3(0,y,.1),Vector3(2.83,.08,1.23),"ad8b63")
	for i in 10:
		var lo:float=-1.71+i*.342;var hi:float=-1.71+(i+1)*.342
		var dye:String=["ece0c8","42788d"][i%2] if use==0 else ["ead9b9","b67059"][i%2]
		m.face(Vector3(lo,3.31,-.91),Vector3(hi,3.31,-.91),Vector3(hi,2.92,.91),Vector3(lo,2.92,.91),Vector3(0,.99,.21),dye)
		m.face(Vector3(lo,3.30,-.91),Vector3(hi,3.30,-.91),Vector3(hi,2.91,.91),Vector3(lo,2.91,.91),Vector3(0,-.99,-.21),dye)
		m.face(Vector3(lo,2.70,.91),Vector3(hi,2.70,.91),Vector3(hi,2.93,.91),Vector3(lo,2.93,.91),Vector3.BACK,dye)
	for i in 10:
		var q:=Vector3(-1.31+(i%5)*.60,.92,-.33+(i/5)*.61)
		if use==0:Art.amphora(m,q,rng.randf_range(.30,.56),["b38160","d2baa0","5f9298","d0a074"][i%4])
		else:
			for j in 4:m.ellipsoid(q+Vector3(rng.randf_range(-.13,.13),.10+j*.016,rng.randf_range(-.10,.10)),Vector3(.11,.10,.15),["b8a449","c9b555","849051"][j%3],9,4)
	P.box(n,"Counter",Vector3(0,.48,0),Vector3(3.1,.92,1.49));m.build(n,"CanvasAndGoods")
static func build(root:Node3D) -> void:
	var n:=Node3D.new();n.name="SacredWay";n.set_script(load("res://scripts/aegean/sacred_way.gd"));root.add_child(n)
	var m:=M.new();var rng:=RandomNumberGenerator.new();rng.seed=1996
	var faces:=PackedVector3Array()
	for i in range(1,L.SACRED_WAY.size()):
		var a:Vector3=L.SACRED_WAY[i-1];var b:Vector3=L.SACRED_WAY[i]
		var e0:=edge(i-1);var e1:=edge(i);var breadth:=2.35
		var flat:=absf(a.y-b.y)<.1
		var steps_:int=1 if flat else ceili(absf(a.y-b.y)/.195)
		for j in steps_:
			var f0:=float(j)/steps_;var f1:=float(j+1)/steps_;var start:=a.lerp(b,f0);var end:=a.lerp(b,f1)
			var x0:=e0.lerp(e1,f0).normalized()*breadth;var x1:=e0.lerp(e1,f1).normalized()*breadth
			var rise:=start.y+.22;var p:=start-x0;var q:=start+x0;var r:=end+x1;var s:=end-x1
			for k in 6:
				var u:=k/6.;var v:=(k+1)/6.;var lo:=p.lerp(q,u);var hi:=p.lerp(q,v);var front:=s.lerp(r,u);var right:=s.lerp(r,v)
				lo.y=rise;hi.y=rise;front.y=rise;right.y=rise
				m.face(lo,hi,right,front,Vector3.UP,["ccc3b2","d6cbbc","c5beaf","d4cbbc","c9bcaa"][rng.randi_range(0,4)])
				if not flat:m.face(front,right,right-Vector3.UP*.21,front-Vector3.UP*.21,(end-start).normalized(),CAP)
			var a1:=p+Vector3.UP*.22;var b1:=q+Vector3.UP*.22;var a2:=s+Vector3.UP*.22;var b2:=r+Vector3.UP*.22
			faces.append_array(PackedVector3Array([a1,b1,b2,a1,b2,a2]))
		for hand:float in [-1.,1.]:
			if hand<0. and i>=6:continue # Open connection to the harbour climb.
			var side:=(e0+e1).normalized()*hand;var wall_a:=a+e0*hand*(breadth+.16);var wall_b:=b+e1*hand*(breadth+.16)
			var breaks:=3 if flat else 4
			for chunk in breaks:
				var v:=wall_a.lerp(wall_b,float(chunk)/breaks);var w:=wall_a.lerp(wall_b,float(chunk+1)/breaks)
				var place:=(v+w)*.5
				# Staggered courses are visible on the downhill side of the terraces.
				coping(m,v,w,side,.48,-1.75,.64,CREAM)
				var bank_a:=L.foot(v.x+side.x*.62,v.z+side.z*.62)
				var bank_b:=L.foot(w.x+side.x*.62,w.z+side.z*.62)
				var bottom:=minf(-1.75,minf(bank_a-v.y,bank_b-w.y)-.38)
				if bottom< -1.76:coping(m,v,w,side,.45,bottom,-1.72,"cdbea7")
				for band in 3:
					var start:=v.lerp(w,(.12 if band%2 else .04));var end:=v.lerp(w,.89 if band%2 else .98)
					coping(m,start+side*.248,end+side*.248,side,.036,-1.45+band*.45,-1.05+band*.45,["c4b9a8","cfc3af","c4b5a0"][(chunk+band)%3])
				if flat and chunk==1:continue
				var solid:=Art.group(n,"TerraceWall",place+Vector3.UP*.41)
				solid.rotation.y=-atan2(w.z-v.z,w.x-v.x);P.box(solid,"LowWall",Vector3.ZERO,Vector3(v.distance_to(w)+.04,.78,.45))
			if hand<0 and i in [1,3,5]:
				var pot:=wall_a.lerp(wall_b,.27)+side*.43+Vector3.UP*.61
				Art.amphora(m,pot,.95,"c18a68")
				for bloom in 8:Greens.spray(m,rng,pot+Vector3(rng.randf_range(-.52,.52),rng.randf_range(.67,1.2),rng.randf_range(-.36,.36)),.43)
			if i%2==0:
				var lamp:=wall_a.lerp(wall_b,.50)-side*.27+Vector3.UP*.44
				m.box(lamp,Vector3(.21,.21,.17),"d7b38a");marker(n,lamp-side*.32,true)
	var surface:=m.build(n,"CalderaStairs")
	var body:=StaticBody3D.new();body.collision_layer=8;surface.add_child(body)
	var shape:=ConcavePolygonShape3D.new();shape.backface_collision=true;shape.set_faces(faces);var collision:=CollisionShape3D.new();collision.shape=shape;body.add_child(collision)
	var axis:Vector3=L.SACRED_WAY[1]-L.SACRED_WAY[0];axis.y=0.;axis=axis.normalized()
	var opening:=L.SACRED_WAY[1]+Vector3.UP*.24
	var side:=edge(1)
	arch_gate(n,opening-side*3.20,atan2(-axis.x,-axis.z)+.30)
	stall(n,L.SACRED_WAY[0]+Vector3.UP*.12+edge(0)*4.80,atan2(axis.x,axis.z),0)
	stall(n,L.SACRED_WAY[3]+Vector3.UP*.15+edge(3)*4.85,atan2(axis.x,axis.z)-.22,1)
	marker(n,L.SACRED_WAY[1]+Vector3.UP*2.10,false);marker(n,L.SACRED_WAY[5]+Vector3.UP*2.0,false)
