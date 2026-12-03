extends RefCounted
## The same 64-point shoreline defines the pool mesh, bathing footprint and entry.
const C = preload("res://scripts/spa/catalog.gd")
const A = preload("res://scripts/spa/art_mesh.gd")
const SHIFT := Vector2(0,-.29)
const PALETTES := {
	"pool_cedar":["bc915e","dab47c","a18459","866546"],
	"pool_rock":["797d72","a0a291","78816b","677163"],
	"pool_tile":["428e9a","a9d2c3","d6bd84","558d91"],
	"pool_moon":["d1bba0","f0d8b8","b99a69","b29372"],
	"pool_lotus":["b99e99","ead0bc","bd9b74","aa8589"],
	"pool_terrace":["909385","b9b9a2","8d9377","778177"],
	"pool_obsidian":["414e55","748587","b79056","586568"],
	"pool_marble":["d3cbb3","eee4cf","5f92a0","b4ae98"]
}

static func at(point: Vector2,h: float) -> Vector3:
	return Vector3(point.x,h,point.y)

static func outer(point: Vector2, width: float) -> Vector2:
	return point+(point-SHIFT).normalized()*width

static func entrance_gap(point: Vector2) -> bool:
	return point.y > .45 and absf(point.x) < 1.11

static func is_stone(id: String) -> bool:
	return id in ["pool_rock","pool_terrace"]

static func tile_panel(m, a: Vector2, b: Vector2, from: float, to: float, hex: String) -> void:
	var n := Vector3(b.y-a.y,0,a.x-b.x).normalized()
	m.face(at(a,from),at(b,from),at(b,to),at(a,to),n,hex)

static func coping(m, a: Vector2, b: Vector2, inner_width: float, outer_width: float, h: float, hex: String) -> void:
	m.face(at(outer(a,inner_width),h),at(outer(b,inner_width),h),at(outer(b,outer_width),h),at(outer(a,outer_width),h),Vector3.UP,hex)

static func steam_mesh(id: String) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var sizes := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var shore := C.pool_polygon(id)
	var bounds := AABB()
	var anchors := [40, 52, 22, 5]
	for i in anchors.size():
		var p := SHIFT.lerp(shore[anchors[i]], .80)
		var anchor := at(p, C.surface_height(id) + .018)
		var width := minf(2.46, C.ITEMS[id]["size"].x * .347)
		var scale_: float = [1.0, .88, .62, .73][i]
		var size := Vector2(width, 1.94) * scale_
		var phase := Color(float(i) * .238, 0, 0)
		for uv: Vector2 in [Vector2(0,1), Vector2(1,1), Vector2(1,0), Vector2(0,0)]:
			vertices.append(anchor)
			uvs.append(uv)
			sizes.append(size)
			colors.append(phase)
		for index: int in [0,1,2,0,2,3]: indices.append(i * 4 + index)
		var half_width := Vector3(size.x * .5, 0, size.x * .5)
		var plume_bounds := AABB(anchor - half_width, half_width * 2.0 + Vector3.UP * size.y)
		bounds = plume_bounds if i == 0 else bounds.merge(plume_bounds)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = sizes
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = bounds
	return mesh

static func shell(id: String) -> ArrayMesh:
	var m := A.new()
	var points := C.pool_polygon(id)
	var palette: Array = PALETTES[id]
	var h := C.surface_height(id)
	var rim := h+.13
	for i in points.size():
		var a := points[i]
		var b := points[(i+1)%points.size()]
		var mid := (a+b)*.5
		m.use(A.Finish.STONE)
		m.polygon([at(SHIFT,.025),at(a,.025),at(b,.025)],Vector3.UP,A.ink("b5b7a1"))
		if entrance_gap(mid):
			continue
		var oa := outer(a,.35)
		var ob := outer(b,.35)
		m.use(A.Finish.WOOD if id=="pool_cedar" else A.Finish.STONE)
		var body_color: String = palette[0] if i%5 != 0 else palette[3]
		tile_panel(m,oa,ob,.015,rim-.08,body_color)
		tile_panel(m,b,a,.02,rim,body_color)
		tile_panel(m,outer(a,.38),outer(b,.38),rim-.10,rim,palette[1])
		coping(m,a,b,0.,.38,rim,palette[1])
		if id=="pool_cedar":
			m.use(A.Finish.METAL)
			for band in [.22,.58]:
				tile_panel(m,outer(a,.363),outer(b,.363),band,band+.06,"625c4e")
			if i%2==0:
				m.rod(at(outer(a,.365),.62),at(outer(a,.365),rim-.11),.012,"746241",.012,5)
		elif id in ["pool_tile","pool_obsidian","pool_marble","pool_moon","pool_lotus"]:
			m.use(A.Finish.GLAZE if id=="pool_tile" else A.Finish.METAL)
			coping(m,a,b,.085,.132,rim+.006,palette[2])
			tile_panel(m,outer(a,.356),outer(b,.356),.43,.51,palette[2])
			if id=="pool_tile" and i%2==0:
				var center := at(outer(mid,.36),.67)
				var tangent := at(b-a,0).normalized()
				var normal := Vector3((b-a).y,0,-(b-a).x).normalized()
				m.polygon([center+Vector3.UP*.068,center+tangent*.08,center-Vector3.UP*.068,center-tangent*.08],normal,A.ink("e7d1a0"))
		if is_stone(id) and i%2==0:
			m.use(A.Finish.STONE)
			var p := at(outer(a,.18),rim-.14)
			var width := .34+.08*sin(i+.5)
			m.ellipsoid(p,Vector3(width,.21+.042*cos(i),.29),["a3a593","92988a","b2b19a","868f82"][(i>>1)%4],9,4)
			if i%4==0:
				m.ellipsoid(p+Vector3(.045,.18,0),Vector3(.17,.043,.14),"7c8c65",8,3)
		if is_stone(id) and i%3==0:
			# Layer lower bank stones below the coping. The dry faces and moss
			# change height independently around the shoreline.
			var p:=at(outer(a,.18),.25+.04*sin(i))
			m.ellipsoid(p,Vector3(.35,.23+.025*cos(i),.31),["828b7e","8c9384","9c9d8c","899381"][i%4],9,4)
			if i%6==0:
				m.use(A.Finish.LEAF)
				var green:=at(outer(a,.25),rim+.015)
				for j in 4:
					var t:=float(j)*1.83+i
					m.leaf(green,green+Vector3(cos(t)*.16,.17+j*.018,sin(t)*.16),.034,.067,"819668")
		if id=="pool_lotus" and i%8==0:
			m.use(A.Finish.GLAZE)
			m.ellipsoid(at(outer(a,.21),rim+.015),Vector3(.12,.075,.12),"edcbb8",10,4)
		if id=="pool_obsidian" and i%8==0:
			m.use(A.Finish.STONE)
			m.turned(at(outer(a,.12),0),Vector2.ONE*.23,[Vector2(1,0),Vector2(1,rim+.025),Vector2(.85,rim+.071),Vector2(.01,rim+.071)],"52636c",6)
	var front := -INF
	for p: Vector2 in points:
		if absf(p.x)<1.13:
			front=maxf(front,p.y)
	entry_steps(m,front,h,id,palette)
	pool_detail(m,id,points,palette,h)
	return m.mesh_resource()

static func entry_steps(m, front: float, water_h: float, id: String, palette: Array) -> void:
	m.use(A.Finish.WOOD if id=="pool_cedar" else A.Finish.STONE)
	for i in 5:
		var step := (water_h+.045)*(i+1)/5.
		var z := front+.98-i*.235
		m.bevel(Vector3(0,step*.5,z),Vector3(2.22-i*.04,step,.30),.045,palette[1] if i%2==0 else palette[0])
		m.use(A.Finish.GLAZE)
		m.box(Vector3(0,step+.005,z+.105),Vector3(1.86,.012,.028),palette[2])
		m.use(A.Finish.WOOD if id=="pool_cedar" else A.Finish.STONE)
	for i in 4:
		var step := (water_h+.035)*(.82-i*.225)
		m.bevel(Vector3(0,step*.5,front-.34-i*.31),Vector3(1.94,step,.37),.035,palette[0])
	for side in [-1.,1.]:
		var x: float = side*1.05
		m.use(A.Finish.METAL)
		var low := Vector3(x,water_h+.33,front+.55)
		var high := Vector3(x,water_h+.78,front-.26)
		m.rod(Vector3(x,.24,front+.78),low,.038,"967648")
		m.rod(low,high,.043,"bea779")
		m.rod(high,Vector3(x,water_h*.63,front-.62),.038,"967648")

static func pool_detail(m, id: String, polygon: PackedVector2Array, palette: Array, water_h: float) -> void:
	var back := polygon[48]
	var l := at(outer(back,.08),water_h+.09)
	if id in ["pool_rock","pool_cedar","pool_lotus","pool_moon"]:
		m.use(A.Finish.WOOD)
		m.rod(l,l+Vector3(0,.57,0),.083,"789270",.080)
		m.rod(l+Vector3(0,.50,-.1),l+Vector3(0,.44,.57),.084,"c4b878")
		for k in 3:
			m.rod(l+Vector3(0,.485-k*.014,k*.16),l+Vector3(0,.484-k*.014,k*.16+.022),.088,"8a8955")
	elif id=="pool_terrace":
		terraced_spring(m,l)
	elif id=="pool_marble":
		colonnade(m,polygon,water_h)
	else:
		m.use(A.Finish.METAL)
		m.rod(l,l+Vector3(0,.41,0),.09,palette[2])
		m.rod(l+Vector3(0,.41,0),l+Vector3(0,.41,.49),.083,palette[2])
	# A few visible inlaid cobbles at the bottom of the transparent varieties.
	m.use(A.Finish.STONE)
	for i in 19:
		var a := 2.399963*i
		var p := SHIFT+Vector2(cos(a),sin(a))*(.43+fmod(i*.314,1.2))
		if C.pool_contains(id,p):
			m.ellipsoid(at(p,.037),Vector3(.12+i%3*.027,.028,.078),["a4a699","c5c1a6","99a698"][i%3],7,3)

static func terraced_spring(m,l:Vector3) -> void:
	m.use(A.Finish.STONE)
	for side in [-1.,1.]:
		for i in 3:
			var p:=l+Vector3(side*(1.24-i*.25),i*.31+.19,.17-i*.11)
			m.bevel(p,Vector3(1.00-i*.13,.59,.75-i*.12),.21,["949c8f","87998a","a2ab97"][i])
		m.ellipsoid(l+Vector3(side*1.12,.51,.14),Vector3(.49,.105,.27),"899b75",12,5)
		m.ellipsoid(l+Vector3(side*.72,.95,-.01),Vector3(.29,.13,.25),"819477",10,4)
	m.bevel(l+Vector3(0,.20,.21),Vector3(2.53,.49,.91),.17,"859387")
	m.bevel(l+Vector3(0,.47,.30),Vector3(2.71,.16,.96),.13,"afbaa2")
	m.bevel(l+Vector3(0,.80,-.01),Vector3(1.66,.62,.63),.16,"85978a")
	m.bevel(l+Vector3(0,1.13,.07),Vector3(1.80,.18,.67),.12,"b1bca5")
	m.use(A.Finish.GLAZE)
	m.bevel(l+Vector3(.03,.556,.44),Vector3(1.95,.016,.55),.065,"8dbbb0")
	m.bevel(l+Vector3(-.08,1.23,.13),Vector3(1.24,.016,.46),.052,"85ac9d")
	m.use(A.Finish.LEAF)
	for side in [-1.,1.]:
		var base:=l+Vector3(side*.75,1.10,.03)
		for j in 7:
			var a:=j*1.9
			m.leaf(base,base+Vector3(cos(a)*.26,.23+.10*sin(j),sin(a)*.25),.055,.10,"829866")

static func colonnade(m,points:PackedVector2Array,h:float) -> void:
	var tops:Array[Vector3]=[]
	for i in [41,45,49,53,55]:
		var p:=at(outer(points[i],.12),h+.13)
		m.use(A.Finish.STONE)
		m.turned(p,Vector2.ONE*.225,[Vector2(1,0),Vector2(1,.11),Vector2(.68,.16),Vector2(.56,.91),Vector2(.68,.97),Vector2(.90,1.04),Vector2(.94,1.10),Vector2(.01,1.10)],"e4dcbd",16)
		m.bevel(p+Vector3.UP*1.11,Vector3(.41,.105,.41),.046,"d9cfb6")
		m.use(A.Finish.GLAZE)
		m.turned(p+Vector3.UP*.18,Vector2.ONE*.158,[Vector2(1,0),Vector2(.99,.045)],"5d8a9c",16)
		tops.append(p+Vector3.UP*1.20)
	for i in range(tops.size()-1):
		var a:=tops[i]
		var b:=tops[i+1]
		var along:=(b-a).normalized()
		var face:=Vector3(-along.z,0,along.x)
		if face.z<0:face=-face
		var yaw:=-atan2(along.z,along.x)
		var run:=a.distance_to(b)+.14
		var start:int=m.positions.size()
		m.use(A.Finish.STONE)
		m.bevel(Vector3.ZERO,Vector3(run,.18,.38),.033,"d7d1b8")
		m.bevel(Vector3(0,.111,0),Vector3(run+.06,.068,.44),.028,"eee3c7")
		m.transform_since(start,Basis(Vector3.UP,yaw),(a+b)*.5)
		m.use(A.Finish.GLAZE)
		m.beam(a+face*.199,b+face*.199,.050,.027,"4c8398")
		for j in 4:
			var middle:=a.lerp(b,(j+.5)/4.)+face*.206
			m.beam(middle-along*.048+Vector3.UP*.04,middle+along*.048+Vector3.UP*.04,.025,.018,"578c9c")

static func source_stream(id:String) -> ArrayMesh:
	var m:=A.new()
	var pts:=C.pool_polygon(id)
	var l:=at(outer(pts[48],.08),C.surface_height(id)+.09)
	m.use(A.Finish.GLAZE)
	if id=="pool_terrace":
		for tier in [[-.08,1.21,.415,.55,.56,.66],[.07,.55,.78,-.048,.93,1.18]]:
			for i in 11:
				var x:float=tier[0]+(i-5)*tier[5]/11.
				var half:float=tier[5]/21.
				var top:=l+Vector3(x,tier[1],tier[2])
				var toe:=l+Vector3(x,tier[3],tier[4])
				m.face(top-Vector3.RIGHT*half,top+Vector3.RIGHT*half,toe+Vector3.RIGHT*half,toe-Vector3.RIGHT*half,Vector3.BACK,"a4d2c4")
	elif id in ["pool_rock","pool_cedar","pool_lotus","pool_moon"]:
		m.rod(l+Vector3(0,-.091,.72),l+Vector3(0,.412,.56),.049,"c4ded3",.041,8)
	elif id in ["pool_tile","pool_obsidian"]:
		m.rod(l+Vector3(0,-.091,.54),l+Vector3(0,.40,.47),.043,"c4ded3",.031,8)
	return m.mesh_resource()

static func water_mesh(id: String) -> ArrayMesh:
	var points := C.pool_polygon(id)
	var vertices := PackedVector3Array([at(SHIFT,C.surface_height(id))])
	var normals := PackedVector3Array([Vector3.UP])
	var uv := PackedVector2Array([Vector2(.5,0)])
	var indices := PackedInt32Array()
	var h := C.surface_height(id)
	# Radial rings carry distance-to-shore for foam and edge light without a screen read.
	for ring in [.57,.91,1.0]:
		for i in points.size():
			var q := SHIFT.lerp(points[i],ring)
			vertices.append(at(q,h)); normals.append(Vector3.UP); uv.append(Vector2(ring,float(i)/points.size()))
	for i in points.size():
		var j := (i+1)%points.size()
		indices.append_array(PackedInt32Array([0,i+1,j+1]))
		for k in 2:
			var a := 1+points.size()*k+i
			var b := 1+points.size()*k+j
			indices.append_array(PackedInt32Array([a,a+points.size(),b+points.size(),a,b+points.size(),b]))
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=vertices; data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_TEX_UV]=uv; data[Mesh.ARRAY_INDEX]=indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return result
