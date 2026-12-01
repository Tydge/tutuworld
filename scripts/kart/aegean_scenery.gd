extends "res://scripts/kart/regional_scenery.gd"
## Race-only caldera terrain; the native island roofs, fishing fleet and flower frames are baked once.
const SEA_Y := -.75
const GROUND := preload("res://assets/shaders/kart_caldera_ground.gdshader")
const HOUSES := ["terrace","vault","loft","pergola_house","dome"]
const ROWS := [
	["terrace","vault","olive","cypress","dome"],
	["boathouse","vault","olive","quayside","pergola_house"],
	["dome","terrace","cypress","loft","vault"],
	["pergola_house","flower_arch","olive","vault","terrace"],
]

func build(line:Track, illumination:Node, staged:=false) -> void:
	track=line
	var kit:Resource=load("res://assets/kart/aegean.res")
	models=kit.get_meta("models")
	var route:Resource=load(Track.Courses.road_path(track.id,track.layout))
	G.mesh(self,route.get_meta("terrain_mesh"),Vector3.ZERO,null,"Caldera").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	G.mesh(self,models.shores,Vector3.ZERO,null,"FarCaldera").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sea:=PlaneMesh.new()
	sea.size=Vector2(2600.,2600.)
	G.mesh(self,sea,Vector3.UP*SEA_Y,illumination.ocean,"CalderaSea").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	placements=route.get_meta("placements").duplicate()
	await flush(staged)

func waterway(p:Vector2) -> float:
	# A sheltered inlet cuts deeply into the harbour; the road crosses its mouth on piers.
	var west:float=[-91.,-83.,-93.,-92.][track.layout]+6.*sin(p.y*.053)+3.*sin(p.y*.114)
	if track.layout==1:west+=22.*exp(-pow((p.y+14.)/27.,2.))
	var northeast:=145.+13.*sin(p.y*.044)-p.x
	var headland:=119.+17.*sin(p.x*.042)-absf(p.y+4.)
	return minf(p.x-west,minf(northeast,headland))

func water_level(_p:Vector2) -> float:
	return SEA_Y

func ground_level(p:Vector2) -> float:
	var margin:=waterway(p)
	var inland:=track.elevation(p)-.46
	var ridge:=smoothstep(82.,139.,p.x)*(11.+7.*sin(p.y*.048))+smoothstep(79.,115.,-p.y)*10.
	inland=lerpf(track.elevation(track.podium_center())-.46,inland,smoothstep(9.,18.,p.distance_to(track.podium_center())))
	var shelf:=smoothstep(-2.,3.,margin)
	return lerpf(SEA_Y-3.8,inland+ridge,shelf)

func terrain_mesh() -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEP:=2.5
	const NX:=113
	const NZ:=118
	for iz in NZ:
		for ix in NX:
			var p:=Vector2(-115.+ix*STEP,-155.+iz*STEP)
			var d:=waterway(p)
			var dhx:=ground_level(p+Vector2.RIGHT)-ground_level(p-Vector2.RIGHT)
			var dhz:=ground_level(p+Vector2.DOWN)-ground_level(p-Vector2.DOWN)
			var rock:=1.-smoothstep(-1.,11.,d)
			var turf:=.5+.26*sin(p.x*.058+p.y*.025)+.24*cos(p.y*.079)
			var tint:=Color("ad9e82").lerp(Color("788968"),turf).lerp(Color("ded2c0"),.89*rock)
			st.set_color(tint.srgb_to_linear())
			st.set_normal(Vector3(-dhx,2.,-dhz).normalized())
			st.add_vertex(Vector3(p.x,ground_level(p),p.y))
	for iz in NZ-1:
		for ix in NX-1:
			var i:=iz*NX+ix
			for j in [i,i+1,i+NX+1,i,i+NX+1,i+NX]:st.add_index(j)
	var mat:=ShaderMaterial.new()
	mat.shader=GROUND
	mat.set_shader_parameter("tuff",preload("res://assets/terrain/aegean/caldera_tuff.jpg"))
	st.set_material(mat)
	return st.commit()

func populate() -> void:
	# Give each course recognisable sightlines before placing the smaller street furniture.
	var stops:Array=[
		[["chapel",.73,-1.],["cypress",.48,1.],["dome",.90,-1.]],
		[["quayside",.88,-1.],["boathouse",.14,1.],["boathouse",.51,-1.]],
		[["chapel",.40,1.],["dome",.30,-1.],["loft",.58,-1.]],
		[["flower_arch",.16,-1.],["pergola_house",.61,1.],["flower_arch",.85,1.]],
	][track.layout]
	for stop:Array in stops:
		var key:String=stop[0]
		var k:=1.40 if key=="chapel" else 1.09
		place_landmark(key,float(stop[1])*track.length,float(stop[2]),k)
	if track.layout in [1,2]:plant_courts()
	for i in ceili(track.length/8.):
		var s:=i*8.
		var center:=track.at_distance(s)
		for side:float in [-1.,1.]:
			var dir:=track.tangent_at(s).orthogonal()*side
			var yaw:=atan2(-dir.x,-dir.y)
			if i%3==0:
				var row:Array=ROWS[track.layout]
				var key:String=row[posmod(i/3+int(side),row.size())]
				var radius:=3.0 if key in ["flower_arch","olive","cypress"] else 7.3
				var k:=rng.randf_range(.84,1.12)
				place(key,center+dir*(13.+radius+rng.randf_range(0.,4.)),k,yaw,radius*k)
			if i%2==1:
				var kind:="flower_arch" if track.layout==3 and i%4==1 else ("olive" if i%6!=1 else "cypress")
				place(kind,center+dir*rng.randf_range(13.,17.),rng.randf_range(.73,1.06),yaw,2.7)
			if (track.layout==3 or i%3==1) and i%2==0:
				place("amphora",center+dir*10.75,.84,yaw,.7)
	# Settlements climb the opposite slope in little groups; their centres stay clear of the driving line.
	for i in 230:
		var p:=Vector2(rng.randf_range(-95.,145.),rng.randf_range(-114.,110.))
		if waterway(p)<6.:continue
		var density:=.5+.5*cos(p.x*.063+p.y*.071)
		if density>.58 and i%3!=1:
			var key:String=HOUSES[rng.randi_range(0,HOUSES.size()-1)]
			place(key,p,rng.randf_range(.69,1.),-.85+rng.randf_range(-.43,.43),6.9)
		else:
			place("olive" if i%3 else "cypress",p,rng.randf_range(.7,1.4),rng.randf()*TAU,3.1)
	if track.layout==3:
		for fraction:float in [.19,.51,.545,.915]:
			var s:=fraction*track.length
			var t:=track.tangent_at(s)
			var pose:=Transform3D(Basis(Vector3.UP,atan2(t.x,t.y)),track.xyz(track.at_distance(s),0.))
			store_instance("flower_arcade",pose)
	if track.layout==1:
		var coast:=Vector2(-100.,-21.)
		store_instance("quay_beacon",Transform3D(Basis.IDENTITY,Vector3(coast.x,SEA_Y,coast.y)))
	var boats:int=[6,13,4,5][track.layout]
	for i in boats:
		var p:=Vector2(-105.-rng.randf_range(0.,41.),-94.+i*184./boats)
		if waterway(p)>-6.:continue
		var pose:=Transform3D(Basis(Vector3.UP,rng.randf_range(-.55,.8)).scaled_local(Vector3.ONE*rng.randf_range(.78,1.25)),Vector3(p.x,SEA_Y,p.y))
		store_instance("lateen",pose)

func place_landmark(key:String,station:float,side:float,k:float) -> void:
	var footprint:=11.*k if key=="chapel" else 8.*k
	var old_count:=footprints.size()
	# The opposite arm of a switchback can occupy the first proposed terrace.
	for delta:float in [0.,-14.,14.,-31.,31.,-54.,54.]:
		var s:=station+delta
		var p:=track.at_distance(s)
		for sign_:float in [side,-side]:
			var outward:=track.tangent_at(s).orthogonal()*sign_
			for distance:float in [24.,31.,40.]:
				place(key,p+outward*distance,k,atan2(-outward.x,-outward.y),footprint)
				if footprints.size()>old_count:return

func plant_courts() -> void:
	# A handful of pocket gardens follow the warm inland face; the western quay stays open.
	var hamlets:Array=[Vector2(79.,-4.),Vector2(20.,-83.),Vector2(7.,24.)] if track.layout==1 else [Vector2(90.,-14.),Vector2(23.,-90.),Vector2(-12.,26.)]
	for anchor:Vector2 in hamlets:
		for offset:Vector2 in [Vector2.ZERO,Vector2(18.,-6.),Vector2(-9.,16.)]:
			var p:=anchor+offset
			var slope:=Vector2(ground_level(p+Vector2.RIGHT)-ground_level(p-Vector2.RIGHT),ground_level(p+Vector2.DOWN)-ground_level(p-Vector2.DOWN))
			var yaw:=atan2(-slope.x,-slope.y) if slope.length_squared()>.001 else -.75
			var before:=footprints.size()
			place("terrace_court",p,.91,yaw,6.45)
			if before==footprints.size():continue
			var front:=Vector2(sin(yaw),cos(yaw))
			for side:float in [-1.,1.]:
				var wall:=p-front*10.8+front.orthogonal()*side*4.15
				place("field_wall",wall,1.,yaw,3.85)
