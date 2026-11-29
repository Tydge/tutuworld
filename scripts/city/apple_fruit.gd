extends RefCounted

const RINGS := [Vector2(.002,-.143),Vector2(.070,-.162),Vector2(.136,-.124),Vector2(.178,-.039),Vector2(.189,.049),Vector2(.169,.119),Vector2(.115,.151),Vector2(.062,.144),Vector2(.024,.107),Vector2(.002,.103)]
const SIDES := 24
static var cached: ArrayMesh

static func skin_point(ring: Vector2,i: int) -> Vector3:
	var angle:=TAU*i/SIDES
	var ridge:=cos(5.*angle)
	var radius:=ring.x*(1.+.035*ridge)
	return Vector3(radius*cos(angle),ring.y+.009*ridge*minf(1.,ring.x/.08),radius*sin(angle))

static func face(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,color: Color) -> void:
	for p: Vector3 in [a,b,c]:
		st.set_color(color)
		st.add_vertex(p)

static func mesh() -> ArrayMesh:
	if cached!=null:return cached
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(RINGS.size()-1):
		for i in range(SIDES):
			var blush: float=.5+.5*cos(TAU*i/SIDES-.7)
			var color:=Color("b9333a").lerp(Color("ef7050"),blush*.75+sin(j*.35)*.18).srgb_to_linear()
			color.a=.35
			var a:=skin_point(RINGS[j],i)
			var b:=skin_point(RINGS[j],i+1)
			var c:=skin_point(RINGS[j+1],i)
			var d:=skin_point(RINGS[j+1],i+1)
			face(st,a,b,c,color)
			face(st,b,d,c,color)
	var stem:=preload("res://scripts/city/coastal/fruit_spurs.gd").STEM_END
	var wood:=Color("795332").srgb_to_linear()
	wood.a=.2
	for i in range(8):
		var a:=Vector3(cos(TAU*i/8.),0,sin(TAU*i/8.))*.012
		var b:=a.rotated(Vector3.UP,-TAU/8.)
		face(st,Vector3.UP*.10+a,Vector3.UP*.10+b,stem+a*.75,wood)
		face(st,Vector3.UP*.10+b,stem+b*.75,stem+a*.75,wood)
		face(st,stem,stem+a*.75,stem+b*.75,wood)
	var green:=Color("60944e").srgb_to_linear()
	green.a=.8
	var base:=stem*.84
	var tip:=base+Vector3(.137,.047,-.035)
	var mid:=(base+tip)*.5
	for edge in [Vector3(-.003,-.003,.034),Vector3(.002,-.005,-.033)]:
		face(st,base,mid+edge,mid+Vector3.UP*.017,green)
		face(st,mid+edge,tip,mid+Vector3.UP*.017,green)
	st.index()
	st.generate_normals()
	cached=st.commit()
	return cached
