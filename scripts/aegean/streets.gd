extends RefCounted
const L=preload("res://scripts/aegean/layout.gd")
const M=preload("res://scripts/aegean/masonry.gd")
const Art=preload("res://scripts/aegean/architecture.gd")
const G=preload("res://scripts/geometry.gd")
const P=preload("res://scripts/city/prop_collisions.gd")
static func rail(parent:Node3D,m:RefCounted,a:Vector3,b:Vector3,height:float,paint:String,width:float=.42) -> void:
	var dir:=Vector2(b.x-a.x,b.z-a.z).normalized();var off:=Vector3(-dir.y,0,dir.x)*width*.5
	var up:=Vector3.UP*height
	m.face(a-off+up,b-off+up,b+off+up,a+off+up,Vector3.UP,"e8dfcd")
	m.face(a-off,b-off,b-off+up,a-off+up,-off.normalized(),paint)
	m.face(a+off,b+off,b+off+up,a+off+up,off.normalized(),paint)
	m.face(a-off,a+off,a+off+up,a-off+up,Vector3(-dir.x,0,-dir.y),paint)
	m.face(b-off,b+off,b+off+up,b-off+up,Vector3(dir.x,0,dir.y),paint)
	var fixture:=Node3D.new();fixture.position=(a+b)*.5;fixture.rotation.y=-atan2(dir.y,dir.x);parent.add_child(fixture)
	P.box(fixture,"Parapet",Vector3(0,height*.5,0),Vector3(a.distance_to(b),height,width))
static func foliage(m:RefCounted,p:Vector3,rng:RandomNumberGenerator) -> void:
	for i in 9:
		var a:=TAU*i/9.;var q:=p+Vector3(cos(a)*.43,rng.randf_range(.07,.69),sin(a)*.32)
		preload("res://scripts/aegean/flowers.gd").twig(m,p,q,.032,"767952")
		preload("res://scripts/aegean/flowers.gd").spray(m,rng,q,.35)
static func rim(root: Node3D) -> void:
	var rng:=RandomNumberGenerator.new();rng.seed=6028
	for cluster in range(10):
		var m:=M.new();var unit:=Art.group(root,"RimTerrace%d"%cluster)
		for k in range(9):
			var z:float=-128.+cluster*23.4+k*2.6
			if absf(z-L.QUAY_Z)<8.:continue
			var a:=L.point(Vector2(L.west(z)+1.35,z))
			var b:=L.point(Vector2(L.west(z+2.6)+1.35,z+2.6))
			rail(unit,m,a,b,.88,"e4dbc9",.49)
			if k in [1,6]:
				m.box(a+Vector3.UP*.49,Vector3(.68,1.01,.66),"e5d9c4")
				if (k+cluster)%3==0:
					Art.amphora(m,a+Vector3(.50,.02,0),.72,"ac7a5d")
					foliage(m,a+Vector3(.5,.72,0),rng)
			if k==4 and cluster%2==0:
				var p:=a+Vector3(.04,.87,0)
				m.box(p+Vector3.UP*.27,Vector3(.09,.54,.10),"315976");m.box(p+Vector3.UP*.62,Vector3(.21,.24,.24),"e9cc8e");m.box(p+Vector3.UP*.77,Vector3(.31,.07,.32),"48657b")
		m.build(unit,"WhitewashedParapet")
static func harbour(root:Node3D) -> void:
	var z:=L.QUAY_Z;var west:=L.west(z);var q:=Vector3(west,.72,z)
	var m:=M.new()
	for k in range(-6,7):
		var a:=q+Vector3(-6.67,-.69,k*.43);m.box(a,Vector3(.27,1.46,.405),["b9a88e","a89881","c7b294"][posmod(k,3)])
	for i in range(4):
		var p:=q+Vector3(-5.5+i*.04,.44,(-1. if i<2 else 1.)*(1.30+(i%2)*1.08))
		m.turned(p,Vector2(.12,.12),[Vector2(1,0),Vector2(1,.36),Vector2(1.45,.39),Vector2(.05,.42)],"5e6262",12)
	for side in [-1,1]:
		for k in 8:
			var p:=Vector2(L.west(z+side*(k+3.5))+.12,z+side*(k+3.5))
			var ground:=L.point(p);m.ellipsoid(Vector3(p.x-1.3,.02+ground.y*.18,p.y),Vector3(.94,.48,.72),"8d8077",9,4)
	var c:=L.center(L.HOUSES[0])
	for i in range(3):
		Art.amphora(m,q+Vector3(2.2+i*.7,.44,-2),.46+i*.07,["b67c5b","c19169","86a0a0"][i])
	m.build(root,"MooringStones")
	# Small stepped boats cut a dark, clear waterline against the volcanic shore.
	for i in range(3):
		var zz:float=[31.,76.,106.][i];var p:=Vector3(L.west(zz)-[21.,31.,57.][i],-.73,zz)
		var skiff:=Art.group(root,"LateenBoat%d"%i,p);skiff.rotation.y=.45+i*.98
		var hull:=M.new()
		hull.ellipsoid(Vector3(0,.01,0),Vector3(.69,.39,2.33),"254e6e",16,6);hull.ellipsoid(Vector3(0,.22,0),Vector3(.62,.15,2.05),"e7dbba",14,4)
		hull.box(Vector3(0,1.98,.13),Vector3(.10,3.69,.10),"ac835b")
		hull.polygon([Vector3(.058,3.7,.2),Vector3(.058,.75,-1.50),Vector3(.058,.89,1.21)],Vector3.RIGHT,M.ink("e8d9b2"))
		hull.polygon([Vector3(-.058,3.7,.2),Vector3(-.058,.75,-1.50),Vector3(-.058,.89,1.21)],Vector3.LEFT,M.ink("eee0c6"));hull.build(skiff,"CanvasAndHull")
static func street_clear(p:Vector2,gap:float) -> bool:
	if Rect2(41,-49,62,58).grow(gap).has_point(p) or L.avenue(p).x<6.+gap or L.along(p,L.harbour_walk()).x<3.+gap or L.along(p,L.RIDGE_WALK).x<2.7+gap:return false
	for h:Array in L.HOUSES:
		var c:=L.center(h);var size_:Vector2=L.SIZES[h[4]]
		if Rect2(c-size_*.5,size_+Vector2(0,4.8)).grow(gap).has_point(p):return false
	return true
static func steps(root:Node3D) -> void:
	var rng:=RandomNumberGenerator.new();rng.seed=18304
	var unit:=Art.group(root,"LimestoneFlights");var m:=M.new()
	var ground:=StaticBody3D.new();ground.name="StairRamps";ground.collision_layer=8;unit.add_child(ground)
	var triangles:=PackedVector3Array()
	var count:=0
	for z:float in [-121.,-105.,-88.,-72.,-54.,-40.,-25.,-9.,8.,22.,38.,52.,66.,79.,92.]:
		var x:=L.west(z)+3.
		while x<L.west(z)+112.:
			var p:=Vector2(x,z);var length_:=0.
			# Keep the entire public flight outside doors, gardens and private parcels.
			while length_<11.3 and street_clear(p+Vector2(length_,0),2.0):length_+=.72
			if length_>5.6:
				var a:=L.point(p);var b:=L.point(p+Vector2(length_,0))
				if (b.y-a.y)/length_>.10 and (b.y-a.y)/length_<.51:
					count+=1
					var width_:=2.50 if count%3==0 else 3.1
					var steps_:=roundi(length_/.72);var rise:float=(b.y-a.y)/steps_
					var tops:=PackedFloat32Array()
					for j in steps_:
						var xx:=x+j*.72
						tops.append(maxf(a.y+rise*(j+1),L.foot(xx+.65,z))+.12)
					for j in steps_:
						var xx:=x+j*.72
						var alt:=tops[j]
						var before:=tops[j-1] if j>0 else a.y
						var after:=tops[j+1] if j+1<steps_ else b.y
						# A solid stone rests below both neighbours, including where the
						# hill rises or dips more quickly than the walking ramp.
						var bed:=minf(alt-.26,minf(before,after))
						for side:float in [-1.,1.]:
							var side_z:=z+side*width_*.5
							bed=minf(bed,minf(L.foot(xx,side_z),L.foot(xx+.72,side_z))-.20)
						var middle:=(alt+bed)*.5
						m.box(Vector3(xx+.055,middle,z),Vector3(.11,alt-bed,width_),"ded5c6")
						m.box(Vector3(xx+.415,middle,z),Vector3(.61,alt-bed,width_),["b9afa0","beb5a7","c7bcae"][j%3])
					for side:float in [-1.,1.]:
						var off:=Vector3(0,0,side*(width_*.5+.195));rail(unit,m,a+off,b+off,.58,"e7dfce",.39)
					var p1:=a+Vector3(0,.18,-width_*.52);var p2:=a+Vector3(0,.18,width_*.52)
					var p3:=b+Vector3(0,.18,-width_*.52);var p4:=b+Vector3(0,.18,width_*.52)
					triangles.append_array(PackedVector3Array([p1,p3,p4,p1,p4,p2]))
					if count%3==0:
						Art.amphora(m,b+Vector3(.04,.03,width_*.5+.61),.84,"b38360");foliage(m,b+Vector3(.04,.76,width_*.5+.61),rng)
			x+=maxf(length_,.75)+2.
	if not triangles.is_empty():
		var c:=CollisionShape3D.new();var shape:=ConcavePolygonShape3D.new();shape.backface_collision=true;shape.set_faces(triangles);c.shape=shape;ground.add_child(c)
	m.build(unit,"StoneTreads");unit.set_meta("flights",count)
static func pergola(root:Node3D,p:Vector2,turn:float,index:int) -> void:
	var rng:=RandomNumberGenerator.new();rng.seed=51193+index
	var n:=Art.group(root,"FlowerWalk%d"%index,L.point(p));n.rotation.y=turn
	var m:=M.new();var blossoms=preload("res://scripts/aegean/flowers.gd")
	for side in [-1,1]:
		for z:float in [-1.85,1.85]:
			var foot:=n.global_transform*Vector3(side*2.03,0,z)
			var start:=L.foot(foot.x,foot.z)-n.position.y
			m.box(Vector3(side*2.03,(3.72+start+.79)*.5,z),Vector3(.18,3.72-start-.79,.16),"86694f")
			m.box(Vector3(side*2.03,start+.40,z),Vector3(.33,.8,.31),"d7c7b1")
			P.box(n,"PergolaPost",Vector3(side*2.03,(3.72+start)*.5,z),Vector3(.23,3.72-start,.23))
			var trunk:=Vector3(side*2.04,start+.13,z)
			for k in 9:
				var next:=Vector3(side*1.97+sin(k*.75)*.13,lerpf(start+.14,3.63,(k+1.)/9.),z+sin(k*.65)*.13)
				blossoms.twig(m,trunk,next,.042,"87715a");trunk=next
				if k>3:blossoms.spray(m,rng,next,.32)
		m.box(Vector3(side*2.04,3.70,0),Vector3(.17,.18,4.34),"937653")
	for i in range(8):
		var z:=lerpf(-1.96,1.96,i/7.)
		m.box(Vector3(0,3.82,z),Vector3(4.47,.12,.10),"af9876")
		for j in 5:
			var x:float=-2.02+(j+.24*rng.randf())*.94
			var q:=Vector3(x,3.75+rng.randf_range(-.18,.12),z)
			blossoms.spray(m,rng,q,.39)
			if j==0 or (i+j)%4==0:blossoms.spray(m,rng,q-Vector3.UP*.29,.36)
	m.build(n,"ClimbingBougainvillea")
static func overlook(root:Node3D) -> void:
	var unit:=Art.group(root,"Lookout");var m:=M.new();var rng:=RandomNumberGenerator.new();rng.seed=9824
	var a:=L.point(Vector2(40.,-53.));var b:=L.point(Vector2(40.,-47.))
	rail(unit,m,a,b,.70,"e4d9c5")
	m.box(a+Vector3.UP*.52,Vector3(.66,1.07,.65),"e9decb")
	Art.amphora(m,b+Vector3(.35,.06,.2),.82,"bd8a62");foliage(m,b+Vector3(.35,.82,.2),rng)
	m.build(unit,"PanoramaBalcony")
	var panel:=G.text3d(unit,"临海眺台",a+Vector3(.0,1.38,.06),21,Color("305c7a"));panel.billboard=BaseMaterial3D.BILLBOARD_ENABLED;panel.visibility_range_end=20.
static func terrace_lanes(root:Node3D) -> void:
	var stone:=M.new();var unit:=Art.group(root,"TerracedAlleys")
	var rng:=RandomNumberGenerator.new();rng.seed=88145
	for depth:float in [17.,39.,65.]:
		for row in range(-36,24):
			var z:=row*3.75;var p:=Vector2(L.west(z)+depth,z)
			var q:=Vector2(L.west(z+3.75)+depth,z+3.75)
			if absf(z-L.QUAY_Z)<10. or not street_clear(p,.55) or not street_clear(q,.55):continue
			if posmod(row,7) in [0,1]:continue
			var a:=L.point(p);var b:=L.point(q)
			rail(unit,stone,a-Vector3.UP*.46,b-Vector3.UP*.46,.98,"e4daca",.46)
			if posmod(row,5)==0:
				stone.box(a+Vector3.UP*.30,Vector3(.67,.72,.68),"ddd0ba")
				if posmod(row,2)==0:foliage(stone,a+Vector3(.18,.62,0),rng)
	stone.build(unit,"LimeParapets")
