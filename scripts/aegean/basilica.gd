extends RefCounted
## A scalable cross-vaulted church roof and open bell tower from the public construction catalogue.
const M=preload("res://scripts/aegean/masonry.gd")
const G=preload("res://scripts/geometry.gd")
const IVORY:="eee6d8"
const SUNLIT:="f4ebd8"
const SAND:="ddc7a6"
const BLUE:="1b5da8"
static func arch(m:RefCounted,center:Vector3,radius:float,stone:float,depth:float,along_x:bool,col:String) -> void:
	var out:=Vector3.BACK if along_x else Vector3.RIGHT
	var right:=Vector3.RIGHT if along_x else Vector3.BACK
	for j in 26:
		var a:=PI*j/26.;var b:=PI*(j+1)/26.;var u:=right*cos(a)+Vector3.UP*sin(a);var v:=right*cos(b)+Vector3.UP*sin(b)
		for side:float in [-1.,1.]:
			var p:=center+out*side*depth*.5
			m.face(p+u*radius,p+v*radius,p+v*(radius+stone),p+u*(radius+stone),out*side,col)
		m.face(center+u*(radius+stone)-out*depth*.5,center+v*(radius+stone)-out*depth*.5,center+v*(radius+stone)+out*depth*.5,center+u*(radius+stone)+out*depth*.5,(u+v).normalized(),col)
		m.face(center+u*radius-out*depth*.5,center+v*radius-out*depth*.5,center+v*radius+out*depth*.5,center+u*radius+out*depth*.5,-(u+v).normalized(),"d0bda4")
static func dome(m:RefCounted,p:Vector3,r:float,height_:float,blue:String) -> void:
	var rings:Array=[]
	for k in 23:
		var a:=PI*.5*k/22.;rings.append(Vector2(maxf(.001,cos(a)),sin(a)*height_))
	m.turned(p,Vector2.ONE*r,rings,blue,64)
	# Thin raised seams catch the sun at the haunch, not at the silhouette.
	for j in 16:
		var az:=TAU*j/16.;var last:=p+Vector3(cos(az)*r,.02,sin(az)*r)
		for k in range(1,15):
			var angle:=PI*.5*k/15.;var q:=p+Vector3(cos(az)*r*cos(angle),sin(angle)*height_,sin(az)*r*cos(angle))
			preload("res://scripts/aegean/flowers.gd").twig(m,last,q,.018,"446fa5");last=q
static func cross(m:RefCounted,p:Vector3,s:float) -> void:
	m.box(p+Vector3.UP*(s*.40),Vector3(.075,.81,.095)*s,"d0b584");m.box(p+Vector3.UP*(s*.53),Vector3(.41,.075,.10)*s,"dfc7a2")
static func barrel(m:RefCounted,p:Vector3,span:float,length_:float,rise:float,turn:bool) -> void:
	var right:=Vector3.BACK if turn else Vector3.RIGHT;var axis:=Vector3.RIGHT if turn else Vector3.BACK
	for j in 26:
		var a:=PI*j/26.;var b:=PI*(j+1)/26.;var u:=right*cos(a)*span*.5+Vector3.UP*sin(a)*rise;var v:=right*cos(b)*span*.5+Vector3.UP*sin(b)*rise
		m.face(p+u-axis*length_*.5,p+v-axis*length_*.5,p+v+axis*length_*.5,p+u+axis*length_*.5,(right*cos((a+b)*.5)*rise+Vector3.UP*sin((a+b)*.5)*span*.5).normalized(),IVORY)
		for side:float in [-1.,1.]:m.polygon([p+axis*side*length_*.5,p+u+axis*side*length_*.5,p+v+axis*side*length_*.5],axis*side,M.ink(SUNLIT))
static func build(parent:Node3D,w:float,d:float,y:float) -> void:
	var n:=Node3D.new();n.name="CampanileAndNave";n.position.y=y;n.scale=Vector3(w/17.,minf(w/17.,d/12.),d/12.);parent.add_child(n)
	var m:=M.new();m.box(Vector3.UP*.12,Vector3(17.25,.32,12.25),IVORY)
	barrel(m,Vector3(.9,.16,0),8.25,11.83,2.60,false);barrel(m,Vector3(0,.16,-.14),6.2,16.63,2.42,true)
	var c:=Vector3(1.25,1.8,-.62);var radius:=4.05;var drum:=3.15
	m.turned(c,Vector2.ONE*radius,[Vector2(.98,0),Vector2(1.025,.15),Vector2(1.025,.34),Vector2(1.,.46),Vector2(1.,drum-.25),Vector2(1.038,drum-.16),Vector2(1.045,drum+.1)],IVORY,56)
	for j in 14:
		var az:=TAU*j/14.;var normal:=Vector3(sin(az),0,cos(az));var tangent:=Vector3(cos(az),0,-sin(az));var p:=c+normal*(radius+.012)+Vector3.UP*1.42
		for side:float in [-1,1]:
			var off:=tangent*side*.278
			m.face(p+off-Vector3.UP*.65,p+off+Vector3.UP*.62,p+off+tangent*side*.075+Vector3.UP*.62,p+off+tangent*side*.075-Vector3.UP*.65,normal,"ddceb9")
		m.polygon([p-tangent*.264-Vector3.UP*.65,p+tangent*.264-Vector3.UP*.65,p+tangent*.264+Vector3.UP*.45,p+tangent*.17+Vector3.UP*.67,p+Vector3.UP*.76,p-tangent*.17+Vector3.UP*.67,p-tangent*.264+Vector3.UP*.45],normal,M.ink("294e74"))
		m.face(p-tangent*.035-Vector3.UP*.59+normal*.006,p+tangent*.035-Vector3.UP*.59+normal*.006,p+tangent*.035+Vector3.UP*.70+normal*.006,p-tangent*.035+Vector3.UP*.70+normal*.006,normal,"688391")
	dome(m,c+Vector3.UP*(drum+.10),radius*1.04,4.12,BLUE)
	var summit:=c+Vector3.UP*(drum+4.19);m.ellipsoid(summit,Vector3(.23,.20,.23),"d5c5a5",18,7);cross(m,summit+Vector3.UP*.14,1.17)
	# The lower rectangular pavilion, open belfry and smaller lantern have distinct silhouettes.
	var t:=Vector3(-6.35,0,3.67);m.box(t+Vector3.UP*1.07,Vector3(3.28,2.15,3.22),"ebdcc7")
	for pair in [[2.17,3.56,.20],[2.34,3.38,.13],[5.96,3.48,.22],[6.18,3.72,.15],[6.32,3.38,.12]]:
		m.box(t+Vector3.UP*pair[0],Vector3(pair[1],pair[2],pair[1]),SUNLIT)
	for side:float in [-1,1]:
		for end:float in [-1,1]:
			var post:=t+Vector3(side*1.30,2.38,end*1.30)
			m.box(post+Vector3.UP*1.52,Vector3(.53,2.60,.53),"e6d7c1");m.box(post+Vector3.UP*.11,Vector3(.67,.22,.67),SUNLIT);m.box(post+Vector3.UP*2.22,Vector3(.66,.19,.66),SUNLIT)
		arch(m,t+Vector3(0,4.72,side*1.30),1.04,.31,.51,true,SUNLIT)
		arch(m,t+Vector3(side*1.30,4.72,0),1.04,.31,.51,false,SUNLIT)
	m.box(t+Vector3.UP*5.56,Vector3(2.73,.16,.19),"7a6b57")
	m.turned(t+Vector3.UP*3.53,Vector2.ONE*.69,[Vector2(1.0,0),Vector2(1.01,.07),Vector2(.86,.17),Vector2(.58,.62),Vector2(.48,.94),Vector2(.33,1.10),Vector2(.11,1.16)],"967343",36)
	m.ellipsoid(t+Vector3.UP*3.46,Vector3.ONE*.15,"776247",18,7)
	m.box(t+Vector3.UP*5.13,Vector3(.10,.89,.12),"776247")
	for side:float in [-1,1]:
		for end:float in [-1,1]:
			m.turned(t+Vector3(side*.87,6.34,end*.87),Vector2.ONE*.18,[Vector2(1.22,0),Vector2(1,.13),Vector2(.86,1.64),Vector2(1.28,1.72)],SUNLIT,16)
		arch(m,t+Vector3(0,7.83,side*.87),.68,.25,.34,true,SUNLIT);arch(m,t+Vector3(side*.87,7.83,0),.68,.25,.34,false,SUNLIT)
	m.turned(t+Vector3.UP*8.53,Vector2.ONE*1.38,[Vector2(1,0),Vector2(1,.16),Vector2(.92,.24)],SAND,32)
	dome(m,t+Vector3.UP*8.76,1.29,1.28,"306eab");cross(m,t+Vector3.UP*10.02,.85)
	m.build(n,"CrossVaultAndBells")
