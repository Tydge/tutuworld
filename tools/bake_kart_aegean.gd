extends "res://tools/bake_kart_scenery.gd"
## Rebuild the four courses after the source island's roofs, shoreline or flower frames change.
const Offshore=preload("res://scripts/aegean/caldera_shores.gd")
const Architecture=preload("res://scripts/aegean/architecture.gd")
const Streets=preload("res://scripts/aegean/streets.gd")
const Masonry=preload("res://scripts/aegean/masonry.gd")
const Town=preload("res://scripts/aegean/layout.gd")

func bake() -> void:
	var outdoor:=Node3D.new()
	root.add_child(outdoor)
	meshes={}
	for profile:Array in [["chapel","chapel",8],["dome","archive",11],["vault","fish",3],["terrace","bread",2],["pergola_house","oil",1],["loft","oil",2],["boathouse","pilot",0]]:
		var native:Array
		for row:Array in Town.CIVIC:
			if row[0]==profile[1]:
				native=row
				break
		Architecture.make(outdoor,native,profile[2])
		var house:Node3D=outdoor.get_child(-1)
		house.get_node("Furnishing").free()
		# A deep limestone plinth follows the race's uphill road outside the original stepped city lots.
		var stone:=Masonry.new()
		var wh:Vector2=Town.SIZES[native[4]]
		stone.box(Vector3(0,-1.8,0),Vector3(wh.x+.85,3.5,wh.y+.85),"d5c7b4")
		stone.build(house,"RetainingWall")
		collect(profile[0],[house])
		house.free()
	Streets.pergola(outdoor,Vector2.ZERO,0.,7)
	collect("flower_arch",[outdoor.get_child(-1)])
	Streets.harbour(outdoor)
	collect("lateen",[outdoor.get_node("LateenBoat1")])
	var offshore:=Node3D.new()
	outdoor.add_child(offshore)
	Offshore.build(offshore)
	collect("shores",[offshore])
	var vegetation:=Masonry.new()
	var canopy_rng:=RandomNumberGenerator.new()
	canopy_rng.seed=72980
	vegetation.turned(Vector3.ZERO,Vector2(.33,.32),[Vector2(1,-.32),Vector2(.84,1.08),Vector2(.61,1.84)],"776955",10)
	var leaves:=preload("res://scripts/aegean/flowers.gd")
	for branch in 7:
		var a:=branch*TAU/7.+.25
		var elbow:=Vector3(cos(a)*.68,1.7+branch*.065,sin(a)*.68)
		leaves.twig(vegetation,Vector3(0,1.,0),elbow,.15,"776955")
		for twig in 4:
			var angle:=a+canopy_rng.randf_range(-.64,.64)
			var cluster:=elbow+Vector3(cos(angle)*canopy_rng.randf_range(.74,1.6),canopy_rng.randf_range(.51,1.37),sin(angle)*1.12)
			leaves.twig(vegetation,elbow,cluster,.071,"85785e")
			var tint:String=["718266","839475","939f7b","7d8d69"][twig]
			vegetation.ellipsoid(cluster,Vector3(.72,.34,.64),tint,9,4)
			for leaf in 7:
				var tip:=cluster+Vector3(canopy_rng.randf_range(-.65,.65),canopy_rng.randf_range(-.29,.31),canopy_rng.randf_range(-.55,.55))
				leaves.leaf(vegetation,tip,Vector3(cos(angle),.34,sin(angle))*.43,.095,"96a482")
	collect("olive",[vegetation.build(outdoor,"Olive")])
	var tree:=Masonry.new()
	tree.turned(Vector3.ZERO,Vector2(.2,.20),[Vector2(1,-.20),Vector2(.8,2.)],"6c6452",9)
	tree.turned(Vector3.ZERO,Vector2(1.,.88),[Vector2(.09,1.),Vector2(.84,1.7),Vector2(1.04,3.1),Vector2(.82,4.7),Vector2(.31,6.4),Vector2(.02,7.)],"586f5c",12)
	collect("cypress",[tree.build(outdoor,"Cypress")])
	var jar:=Masonry.new()
	Architecture.amphora(jar,Vector3.ZERO,1.04,"bd7c57")
	var rng:=RandomNumberGenerator.new();rng.seed=718
	for i in 4:preload("res://scripts/aegean/flowers.gd").spray(jar,rng,Vector3((i%2-.5)*.39,1.36+i*.07,(i/2-.5)*.34),.33)
	var urn:=Node3D.new()
	outdoor.add_child(urn)
	jar.build(urn,"FlowerUrn")
	collect("amphora",[urn])
	var pier:=Masonry.new()
	pier.box(Vector3(0,-.62,0),Vector3(7.,1.4,5.5),"caba9e")
	for i in 3:
		Architecture.amphora(pier,Vector3(1.85-i*1.5,.1,-.86),.80+i*.18,["a87555","b38a64","8d9d96"][i])
		pier.box(Vector3(-1.85+i*.85,.46,1.1),Vector3(.78,.88,.78),"ac8c64")
	collect("quayside",[pier.build(outdoor,"Pier")])
	var lamp:=Node3D.new()
	outdoor.add_child(lamp)
	var post:=Masonry.new()
	post.turned(Vector3.ZERO,Vector2(.22,.22),[Vector2(1.4,0),Vector2(1.4,.3),Vector2(.64,.44),Vector2(.53,3.1)],"546d71",10)
	post.box(Vector3(0,3.64,0),Vector3(.68,.13,.66),"476877")
	post.box(Vector3(0,3.11,0),Vector3(.58,.09,.56),"6b8589")
	post.build(lamp,"Ironwork")
	G.box(lamp,Vector3(0,3.37,0),Vector3(.43,.47,.43),G.mat("fff0b7",.42,.54))
	collect("lamp",[lamp])
	build_flower_arcade(outdoor)
	build_beacon(outdoor)
	build_courtyard(outdoor)
	var target_dir:="res://assets/kart"
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):target_dir=arg.trim_prefix("--output=")
	var kit:=Resource.new()
	kit.set_meta("models",meshes)
	var status:=ResourceSaver.save(kit,target_dir.path_join("aegean.res"),ResourceSaver.FLAG_COMPRESS)
	if status==OK:
		var art:=preload("res://scripts/kart/circuit_art.gd").new()
		art.add_child(art.lighting)
		art.lighting.add_child(art.lighting.sun)
		status=bake_tour_region(art,"aegean",target_dir)
		art.free()
	outdoor.free()
	print("CALDERA_RACE_BAKE ",meshes.keys()," ",error_string(status))
	quit(status)

func build_flower_arcade(outdoor:Node3D) -> void:
	var arch:=Masonry.new()
	var vine:=preload("res://scripts/aegean/flowers.gd")
	var rng:=RandomNumberGenerator.new()
	rng.seed=92822
	for sign_:float in [-1.,1.]:
		for z:float in [-1.75,1.75]:
			var x:=sign_*10.85
			arch.box(Vector3(x,.85,z),Vector3(.80,6.5,.80),"e7dcc4")
			arch.box(Vector3(x,4.42,z),Vector3(.65,4.45,.65),"f2e5d0")
			for h:float in [2.02,6.48]:
				arch.box(Vector3(x,h,z),Vector3(.94,.22,.94),"d1c2a6")
			var fork:=Vector3(x,4.0,z)
			vine.twig(arch,Vector3(x+.25,.25,z+.29),fork,.13,"84644f")
			for k in 7:
				var leaf_at:=fork.lerp(Vector3(x-sign_*2.1,6.29,z),k/6.)
				vine.spray(arch,rng,leaf_at,.47)
	for z:float in [-1.75,1.75]:
		arch.box(Vector3(0,6.57,z),Vector3(22.6,.25,.24),"967b5a")
	for i in 18:
		var x:float=lerpf(-11.,11.,i/17.)
		arch.box(Vector3(x,6.81,0),Vector3(.15,.17,4.44),"b39b76")
		var full:=absf(x)>3. or i%3==1
		if full:
			for zz:float in [-1.87,-.4,1.27]:
				var upper:=Vector3(x,6.91,zz)
				vine.spray(arch,rng,upper,.71)
				if absf(x)>5.:
					var lower:=upper-Vector3(.21,rng.randf_range(.6,1.34),.20)
					vine.twig(arch,upper,lower,.045,"8b7155")
					vine.spray(arch,rng,lower,.58)
	var arcade:=Node3D.new()
	outdoor.add_child(arcade)
	# The native masonry builder emits the ironwork and textured flower stems as siblings.
	arch.build(arcade,"RacingPergola")
	collect("flower_arcade",[arcade])

func build_beacon(outdoor:Node3D) -> void:
	var work:=Masonry.new()
	work.turned(Vector3.ZERO,Vector2.ONE,[Vector2(3.7,-1.),Vector2(3.7,.62),Vector2(2.65,.85),Vector2(2.12,1.50)],"ddd5bc",28)
	work.turned(Vector3.ZERO,Vector2.ONE,[Vector2(1.6,1.47),Vector2(1.03,8.35)],"eee6cf",28)
	for j in 3:
		var h:=2.45+j*2.
		var rad:=lerpf(1.59,1.035,(h-1.47)/6.88)
		work.turned(Vector3.ZERO,Vector2.ONE,[Vector2(rad+.026,h),Vector2(rad-.028,h+.69)],"356c98",28)
	work.turned(Vector3.ZERO,Vector2.ONE,[Vector2(1.38,8.34),Vector2(1.38,8.61),Vector2(.91,8.65),Vector2(.91,9.78),Vector2(1.19,9.82),Vector2(.04,10.52)],"466d7a",20)
	work.ellipsoid(Vector3(0,9.15,0),Vector3(.96,.48,.96),"efcc84",16,5)
	collect("quay_beacon",[work.build(outdoor,"HarbourLight")])

func build_courtyard(outdoor:Node3D) -> void:
	var yard:=Node3D.new()
	outdoor.add_child(yard)
	var m:=Masonry.new()
	m.box(Vector3(0,-.94,0),Vector3(11.6,2.12,9.2),"b9aa8d")
	m.box(Vector3(0,.15,0),Vector3(11.84,.14,9.44),"ded2b9")
	for side:float in [-1.,1.]:
		m.box(Vector3(side*5.58,.77,-.39),Vector3(.38,1.21,8.26),"dfd5bd")
		m.box(Vector3(side*5.58,1.42,-.39),Vector3(.51,.13,8.34),"eee1c7")
		m.box(Vector3(side*3.64,.53,4.28),Vector3(3.86,.71,.39),"d3c5a9")
		m.box(Vector3(side*1.73,.71,4.28),Vector3(.53,1.05,.53),"e3d7bc")
	m.box(Vector3(0,-.06,4.88),Vector3(3.5,.18,.77),"c8b99e")
	m.box(Vector3(0,-.26,5.49),Vector3(3.72,.23,.79),"bfaf94")
	var flowers:=preload("res://scripts/aegean/flowers.gd")
	var rng:=RandomNumberGenerator.new();rng.seed=1869
	Architecture.amphora(m,Vector3(-3.95,.24,2.81),.78,"ae7557")
	flowers.spray(m,rng,Vector3(-3.95,1.43,2.81),.73)
	m.build(yard,"WhitewashedCourt")
	var room:=MeshInstance3D.new()
	room.mesh=meshes.vault
	room.scale=Vector3.ONE*.52
	room.position=Vector3(.75,.23,-1.5)
	yard.add_child(room)
	collect("terrace_court",[yard])
	var wall:=Masonry.new()
	wall.box(Vector3(0,.24,0),Vector3(7.45,1.83,.63),"c0b59c")
	wall.box(Vector3(0,1.22,0),Vector3(7.58,.16,.75),"dfd2b5")
	for row in 2:
		for col in 8:
			var x:float=(col-3.5+(row-.5)*.32)*.86
			wall.box(Vector3(x,.32+row*.44,.328),Vector3(.78,.36,.045),["c8baa0","cec1a9","b5a88e"][(5*col+row)%3])
	collect("field_wall",[wall.build(outdoor,"OrchardWall")])
