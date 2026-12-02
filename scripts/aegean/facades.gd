extends RefCounted
## A facade is a run of wall and typed openings. Used by both editable plans and the street bake.
const M=preload("res://scripts/aegean/masonry.gd")
const P=preload("res://scripts/city/prop_collisions.gd")
static func strip(panel: Node3D,m: RefCounted,x1: float,x2: float,y1: float,y2: float,paint: String,cap_height: float=0.) -> void:
	if x2-x1<.001 or y2-y1<.001:return
	var p:=Vector3((x1+x2)*.5,(y1+y2)*.5,0);var size_:=Vector3(x2-x1,y2-y1,.32)
	m.box(p,size_,paint)
	P.box(panel,"WallCollision",p+Vector3.UP*cap_height*.5,size_+Vector3.UP*cap_height)
	panel.get_child(-1).collision_layer=1
static func masonry(panel: Node3D,width: float,holes: Array,top: float,floor_y: float,paint: String,joins: Vector2i=Vector2i.ZERO) -> void:
	# At a joined corner one wall carries the cap, the other ends against its side.
	var start_x:=-width*.5-joins.x*.16
	var end_x:=width*.5+joins.y*.16
	var m:=M.new();var cursor:=start_x
	var wall_top:=floor_y+top-.15
	var sorted:=holes.duplicate();sorted.sort_custom(func(a,b):return a.offset<b.offset)
	for h:Dictionary in sorted:
		var x:float=h.offset-width*.5;var lo:float=x-h.width*.5;var hi:float=x+h.width*.5
		strip(panel,m,cursor,lo,floor_y,wall_top,paint,.15)
		strip(panel,m,lo,hi,floor_y,floor_y+h.bottom,paint)
		strip(panel,m,lo,hi,floor_y+h.bottom+h.height,wall_top,paint,.15)
		cursor=hi
	strip(panel,m,cursor,end_x,floor_y,wall_top,paint,.15)
	var cap_start:=-width*.5-joins.x*.185
	var cap_end:=width*.5+joins.y*.185
	m.box(Vector3((cap_start+cap_end)*.5,floor_y+top-.075,0),Vector3(cap_end-cap_start,.15,.37),"f6ecdc")
	m.build(panel,"Limewash")
static func opening(parent:Node3D,x:float,bottom:float,w:float,h:float,form:String) -> void:
	var m:=M.new()
	for side:float in [-1.,1.]:
		if form=="aegean_shutters":
			var center:=Vector3(x,bottom+h*.5,.12*side)
			m.box(center,Vector3(w*.83,h*.87,.12),"527c92")
			m.box(center+Vector3(0,0,.11*side),Vector3(.07,h*.94,.045),"e1decc")
			m.box(center+Vector3(0,h*.08,.118*side),Vector3(w*.88,.06,.045),"e1decc")
			for hand in [-1,1]:
				var offset:=center+Vector3(hand*(w*.59),0,.1*side)
				m.box(offset,Vector3(w*.23,h*.98,.10),"285c91")
				for i in 9:m.box(offset+Vector3(0,(i-4)*h*.10,.061*side),Vector3(w*.20,.062,.048),"5184a4")
		else:
			var radius:=w*.50;var spring:=bottom+h-radius;var z:=side*.193
			for hand in [-1,1]:m.box(Vector3(x+hand*(radius+.044),(bottom+spring+.035)*.5,z),Vector3(.16,spring-bottom-.035,.15),"e0d1ba")
			for i in 24:
				var a:=PI*i/24.;var b:=PI*(i+1)/24.;var p:=Vector3(cos(a),sin(a),0);var q:=Vector3(cos(b),sin(b),0)
				var o:=Vector3(x,spring,z)
				m.face(o+p*radius,o+q*radius,o+q*(radius+.18),o+p*(radius+.18),Vector3.BACK*side,"e2d4bf")
				# Plaster closes the shoulders above a true arched portal.
				m.polygon([o+p*(radius+.18),o+q*(radius+.18),Vector3(x+q.x*(radius+.18),bottom+h+.18,z),Vector3(x+p.x*(radius+.18),bottom+h+.18,z)],Vector3.BACK*side,M.ink("f2e7d1"))
	if form=="aegean_shutters":
		m.box(Vector3(x,bottom-.02*h,0),Vector3(w*1.09,.12,.91),"ede2cf")
	m.build(parent,"Shutters" if form=="aegean_shutters" else "CarvedPortal")
static func leaf(parent: Node3D,w: float,h: float) -> void:
	var m:=M.new()
	for i in 10:
		var x:float=(i+.5)*w/10.;var s:=x-w*.5
		var tall:=h-w*.5+sqrt(maxf(0.,w*w*.25-s*s))
		m.box(Vector3(x,tall*.5,0),Vector3(w/10.-.018,tall,.11),"275891" if i%3 else "336a9d")
	for y:float in [.28,h*.63]:m.box(Vector3(w*.5,y,0),Vector3(w*.94,.11,.16),"285788")
	m.ellipsoid(Vector3(w*.84,h*.41,.115),Vector3(.06,.07,.035),"b8a270")
	m.build(parent,"BluePlankLeaf")
