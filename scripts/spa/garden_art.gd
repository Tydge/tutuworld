extends RefCounted
const A = preload("res://scripts/spa/art_mesh.gd")
const F = preload("res://scripts/spa/facilities.gd")

static func fixed(id: String,m) -> void:
	match id:
		"stone_lantern": stone_lantern(m)
		"bamboo": bamboo(m)
		"maple": maple(m)
		"pine": pine(m)
		"screen": screen(m)
		"wind_chime": chimes(m)
		"raked_gravel": sand_garden(m)
		"stone_steps": stepping_stones(m)
		"hydrangea": hydrangea(m)
		"spring_deer": shishi_odoshi(m)
		"noren": gate(m,false)
		"lanterns": lights(m)
		"entrance": gate(m,true)
		"tip_box": tips(m)

static func stone_lantern(m) -> void:
	m.use(A.Finish.STONE)
	for x in [-.37,.37]:
		for z in [-.29,.29]:
			m.rod(Vector3(x,.01,z),Vector3(x*.71,.37,z*.71),.134,"7a8377",.115,9)
	m.turned(Vector3.ZERO,Vector2.ONE*.67,[Vector2(.76,.27),Vector2(1,.34),Vector2(.95,.43),Vector2(.71,.49),Vector2(.74,.55)],"8d9585",8)
	m.use(A.Finish.LIGHT)
	m.bevel(Vector3(0,.73,0),Vector3(.65,.45,.58),.06,"f7ce8a")
	m.use(A.Finish.STONE)
	for x in [-.38,.38]:
		for z in [-.33,.33]:
			m.box(Vector3(x,.75,z),Vector3(.11,.45,.13),"899181")
	for z in [-.34,.34]:
		m.box(Vector3(0,.73,z),Vector3(.74,.051,.033),"939a89")
	m.turned(Vector3.ZERO,Vector2.ONE*.79,[Vector2(.62,.95),Vector2(1,1.02),Vector2(.97,1.10),Vector2(.61,1.17),Vector2(.28,1.34),Vector2(.14,1.37)],"919989",10)
	m.turned(Vector3(0,1.35,0),Vector2.ONE*.16,[Vector2(.85,0),Vector2(1,.055),Vector2(.59,.11),Vector2(.92,.17),Vector2(.7,.24),Vector2(.02,.32)],"91998b",12)

static func bamboo(m) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed=4872
	m.use(A.Finish.STONE)
	m.bevel(Vector3(0,.17,0),Vector3(2.13,.33,1.43),.17,"a1a391")
	m.bevel(Vector3(0,.33,0),Vector3(1.93,.07,1.26),.15,"798265")
	for i in 9:
		var a := i*2.40
		var p := Vector3(cos(a)*(.28+.40*i/9.),.34,sin(a)*.43)
		var height := rng.randf_range(1.65,3.12)
		var tip := p+Vector3(rng.randf_range(-.28,.28),height,rng.randf_range(-.16,.16))
		m.use(A.Finish.WOOD)
		m.rod(p,tip,.063,["72815a","8b9c66","a4a771"][i%3],.039,8)
		for j in 5:
			var base := p.lerp(tip,(j+1)/6.)
			m.rod(base,base+Vector3.UP*.031,.062-j*.004,"a3a57b",.061-j*.004,8)
			if j<2: continue
			var branch := base+Vector3(cos(a+j)*.42,.23,sin(a+j)*.34)
			m.rod(base,branch,.018,"8a9664",.008,6)
			m.use(A.Finish.LEAF)
			for k in 6:
				var theta := k*1.31+a
				var end := branch+Vector3(.25*cos(theta),rng.randf_range(-.30,.03),.24*sin(theta))
				m.leaf(branch,end,.043,.032,["668857","829558","8eaa6a"][k%3])
			m.use(A.Finish.WOOD)

static func maple_leaf(m,p: Vector3,angle: float,s: float,hex: String) -> void:
	for j in range(-2,3):
		var theta := angle+j*.46
		var length_ := s*(1.0-absf(j)*.14)
		m.leaf(p,p+Vector3(cos(theta)*length_,.16*length_-absf(j)*.013,sin(theta)*length_),s*.16,.028,hex)

static func maple(m) -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=24866
	m.use(A.Finish.BARK)
	var base:=Vector3(-.17,.02,.11)
	var fork:=Vector3(.12,1.12,-.06)
	m.rod(base,fork,.18,"685949",.11,11)
	for i in 11:
		var a:=i*2.40
		var reach:=.65+.52*rng.randf()
		var elbow:=fork+Vector3(cos(a)*reach*.54,.40+.38*rng.randf(),sin(a)*reach*.53)
		var end:=elbow+Vector3(cos(a)*reach*.44,.28+.45*rng.randf(),sin(a)*reach*.42)
		if i>7:
			end.y+=.46
		m.use(A.Finish.BARK)
		m.rod(fork,elbow,.074,"715f4d",.042,8);m.rod(elbow,end,.043,"806951",.017,7)
		for j in 5:
			var twig_angle:=a+j*1.40
			var twig:=end+Vector3(cos(twig_angle)*.44,rng.randf_range(-.105,.22),sin(twig_angle)*.40)
			m.use(A.Finish.BARK);m.rod(end,twig,.021,"846f53",.008,6)
			m.use(A.Finish.LEAF)
			for k in 9:
				var t:=rng.randf()*TAU
				var rr:=rng.randf_range(.07,.34)
				var p:=twig+Vector3(cos(t)*rr,rng.randf_range(-.16,.16),sin(t)*rr)
				maple_leaf(m,p,t+.75,rng.randf_range(.15,.255),["a7493c","c45c42","d47944","d68b51","b5533f","db734a"][rng.randi_range(0,5)])
	m.use(A.Finish.STONE)
	m.ellipsoid(Vector3(-.07,.03,.13),Vector3(.68,.13,.45),"899175",12,4)

static func pine(m) -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=2471
	m.use(A.Finish.GLAZE)
	m.turned(Vector3.ZERO,Vector2(1.20,.78),[Vector2(.61,.01),Vector2(.74,.10),Vector2(.93,.25),Vector2(1,.39),Vector2(.85,.42)],"688b85",14)
	m.use(A.Finish.STONE);m.ellipsoid(Vector3(0,.39,0),Vector3(1.0,.085,.60),"7b856a",14,4)
	var trunk:=[Vector3(.01,.41,0),Vector3(-.25,.97,.12),Vector3(.14,1.50,-.02),Vector3(.08,2.06,.05)]
	m.use(A.Finish.BARK)
	for j in 3:
		m.rod(trunk[j],trunk[j+1],.13-j*.027,"75604d",.11-j*.029,9)
	for i in 9:
		var a:=i*2.40
		var start:Vector3=trunk[1+i%3]
		var extent:=.56 if i%3==2 else .9
		var end:=start+Vector3(cos(a)*extent,.22,sin(a)*extent*.77)
		m.use(A.Finish.BARK);m.rod(start,end,.066,"806848",.023,7)
		m.use(A.Finish.LEAF)
		for j in 13:
			var t:=rng.randf()*TAU
			var off:=Vector3(cos(t)*rng.randf_range(.02,.34),rng.randf_range(-.055,.15),sin(t)*rng.randf_range(.03,.26))
			m.ellipsoid(end+off,Vector3(.28,.11+rng.randf()*.04,.22),["567f68","749574","628570","76946c"][j%4],9,4)
			for k in 3:
				var h:=t+k*1.75
				m.leaf(end+off,end+off+Vector3(cos(h)*.28,.14,sin(h)*.28),.025,.023,"839d70")

static func screen(m) -> void:
	m.use(A.Finish.WOOD)
	for j in 26:
		var x:=(j-12.5)*.126
		m.rod(Vector3(x,.15,0),Vector3(x,1.97+.025*sin(j),0),.068,["b8ac7e","a6a178","c1b487"][j%3],.058,7)
	for side in [-1.,1.]:
		m.rod(Vector3(side*1.72,.02,0),Vector3(side*1.72,2.17,0),.10,"8d805b",.09)
	for h in [.38,1.14,1.83]:
		m.beam(Vector3(-1.73,h,.08),Vector3(1.73,h,.08),.076,.075,"8d815c")
		m.use(A.Finish.CLOTH)
		for j in 6:
			var x:=(j-2.5)*.60
			m.rod(Vector3(x-.044,h-.041,.13),Vector3(x+.044,h+.042,.13),.013,"625c4c",.013,5)
		m.use(A.Finish.WOOD)

static func chimes(m) -> void:
	m.use(A.Finish.WOOD)
	for s in [-1.,1.]:
		m.rod(Vector3(s*.95,.02,-.06),Vector3(s*.95,2.39,-.06),.075,"ad9770",.057)
	m.beam(Vector3(-1.15,2.38,-.06),Vector3(1.15,2.38,-.06),.077,.10,"937e5e")
	for j in 4:
		var x:=(j-1.5)*.48
		var h:=1.75+(j%2)*.16
		m.use(A.Finish.CLOTH);m.rod(Vector3(x,2.36,-.06),Vector3(x,h,-.06),.009,"bdab86",-1,5)
		m.use(A.Finish.GLAZE)
		m.turned(Vector3(x,h-.18,-.06),Vector2.ONE*.14,[Vector2(.84,0),Vector2(1,.063),Vector2(.91,.15),Vector2(.45,.23),Vector2(.11,.24)],["96bdc5","e4b08e","b0b6ca","a1b385"][j],13)
		m.use(A.Finish.CLOTH)
		m.rod(Vector3(x,h-.10,-.06),Vector3(x,h-.36,-.06),.008,"c8bda1",-1,5)
		m.beam(Vector3(x,h-.33,-.06),Vector3(x+.06,h-.64,-.03),.073,.016,["b48076","b5aa81","88a0af","bb927f"][j])

static func sand_garden(m) -> void:
	m.use(A.Finish.STONE)
	m.bevel(Vector3(0,.042,0),Vector3(3.42,.08,2.33),.17,"e2d4b1")
	for z in [-1.09,1.09]:
		m.bevel(Vector3(0,.10,z),Vector3(3.39,.15,.10),.029,"a59980")
	for x in [-1.65,1.65]:
		m.bevel(Vector3(x,.10,0),Vector3(.10,.15,2.19),.025,"a59980")
	for i in 6:
		var rx:=.39+i*.21
		var rz:=.20+i*.16
		var previous:=Vector3(rx,.101,0)
		for j in range(1,35):
			var t:=TAU*j/34.
			var current:=Vector3(cos(t)*rx-.15*pow(sin(t),2),.101,sin(t)*rz)
			m.rod(previous,current,.012,"b8a887",.012,5)
			previous=current
	for i in 3:
		m.ellipsoid(Vector3((i-1)*.36,.15,.12*sin(i)),Vector3(.32,.22+i%2*.12,.25),["818574","747c71","929685"][i],10,5)

static func stepping_stones(m) -> void:
	m.use(A.Finish.STONE)
	for j in 4:
		var x:=-.29 if j%2==0 else .26
		var z:=(j-1.5)*.62
		m.turned(Vector3(x,.01,z),Vector2(.61,.42),[Vector2(.83,0),Vector2(1,.059),Vector2(.93,.12),Vector2(.76,.14),Vector2(.002,.14)],["abb0a0","939c90","b9b6a0","a7ad9c"][j],9)

static func hydrangea(m) -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=5191
	m.use(A.Finish.STONE)
	m.ellipsoid(Vector3(.12,.08,-.03),Vector3(.92,.20,.69),"979c88",12,5)
	for i in 10:
		var a:=TAU*i/10.
		var origin:=Vector3(cos(a)*.47,.11,sin(a)*.41)
		var crown:=origin+Vector3(cos(a)*.18,.48+rng.randf()*.28,sin(a)*.16)
		m.use(A.Finish.LEAF)
		m.rod(origin,crown,.022,"789260",.015,5)
		for j in 4:
			var t:=a+j*1.57
			m.leaf(origin.lerp(crown,.54),origin.lerp(crown,.54)+Vector3(cos(t)*.39,.10,sin(t)*.34),.096,.065,["638867","73996a","809c68"][j%3])
		for j in 23:
			var t:=j*2.4
			var yy:=(j+.5)/23.
			var rr:=sqrt(1.-yy*yy)
			var floret:=crown+Vector3(cos(t)*rr*.23,yy*.20,sin(t)*rr*.23)
			for k in 4:
				var alpha:=k*PI*.5+t
				var pigment:String=["96aaca","899cc0","b5a6c6","a0b4d0","b2bdd4"][(i+j)%5]
				m.leaf(floret,floret+Vector3(cos(alpha)*.074,.033,sin(alpha)*.074),.032,.013,pigment)

static func shishi_odoshi(m) -> void:
	m.use(A.Finish.STONE)
	m.ellipsoid(Vector3(.0,.13,.24),Vector3(.68,.25,.47),"8b9381",10,5)
	m.turned(Vector3(-.02,.28,.32),Vector2(.53,.39),[Vector2(.87,0),Vector2(1,.09),Vector2(.84,.13),Vector2(.60,.04)],"a3ab97",14)
	m.use(A.Finish.GLAZE)
	m.ellipsoid(Vector3(0,.32,.32),Vector3(.39,.025,.25),"96bcb4",12,3)
	m.use(A.Finish.WOOD)
	for x in [-.26,.26]:
		m.rod(Vector3(x,.01,-.17),Vector3(x,.75,-.17),.068,"91a16d",.062)
	m.rod(Vector3(.0,.32,-.69),Vector3(.0,.88,.42),.114,"adad7d",.099)
	m.rod(Vector3(.0,.015,-.62),Vector3(.0,1.30,-.62),.072,"7f9468",.067)
	m.rod(Vector3(.0,1.27,-.66),Vector3(.0,1.24,-.21),.077,"b4b182",.07)

static func curtain_panel(m,x: float,width: float,top: float,bottom: float,color: String) -> void:
	m.use(A.Finish.CLOTH)
	var pieces:=8
	for i in pieces:
		var u:=float(i)/pieces
		var v:=(i+1.)/pieces
		var a:=Vector3(x+(u-.5)*width,top,.036*sin(u*TAU))
		var b:=Vector3(x+(v-.5)*width,top,.036*sin(v*TAU))
		var c:=Vector3(b.x,bottom+.033*cos(v*PI),b.z+.051*sin(v*PI))
		var d:=Vector3(a.x,bottom+.033*cos(u*PI),a.z+.051*sin(u*PI))
		m.face(a,b,c,d,(b-a).cross(d-a).normalized(),color)

static func gate(m,large:bool) -> void:
	var width:=4.60 if large else 2.65
	var top:=4.30 if large else 3.86
	for s in [-1.,1.]:
		var x:float=s*width*.46
		m.use(A.Finish.STONE)
		m.bevel(Vector3(x,.14,0),Vector3(.55,.27,.57),.088,"989282")
		m.use(A.Finish.WOOD)
		m.rod(Vector3(x,.23,0),Vector3(x,top,0),.14 if large else .091,"97744e",.126 if large else .084,12)
		m.beam(Vector3(x,top-.70,0),Vector3(x-s*.52,top-.16,0),.10,.13,"a88657")
		m.use(A.Finish.METAL)
		m.rod(Vector3(x,.28,0),Vector3(x,.49,0),.146 if large else .10,"706e5c",-1,12)
	m.use(A.Finish.WOOD)
	m.bevel(Vector3(0,top-.17,0),Vector3(width+.15,.15,.21),.038,"92754e")
	if large:
		for z in [-.24,.24]:
			var start:int=m.positions.size()
			m.bevel(Vector3.ZERO,Vector3(width+.54,.11,.61),.063,"53645f")
			m.transform_since(start,Basis(Vector3.RIGHT,.29 if z>0 else -.29),Vector3(0,top+.18,z))
		m.rod(Vector3(-width*.56,top+.29,0),Vector3(width*.56,top+.29,0),.075,"697670",.075,10)
	for i in 5:
		var w:=width*.84/5.
		var x:=(i-2)*w
		curtain_panel(m,x,w*.96,top-.20,top-(.93 if large else .67)+.037*sin(i),"527d7c" if large else "456f81")
	if large:
		# Hang the nameboard ahead of the eave so it reads from a raised camera.
		m.use(A.Finish.METAL)
		for x:float in [-.67,.67]:
			m.rod(Vector3(x,top+.025,.42),Vector3(x,top-.18,.57),.022,"8c8067",-1.,7)
		m.use(A.Finish.WOOD)
		m.bevel(Vector3(0,top-.24,.57),Vector3(1.87,.42,.085),.046,"bd9d6d")
		m.bevel(Vector3(0,top-.24,.625),Vector3(1.78,.35,.04),.039,"425853")
		F.steam_mark(m,Vector3(0,top-.72,.105),.91,"f1d8aa")
		for s in [-1.,1.]:
			paper_lantern(m,Vector3(s*(width*.5-.20),top-.91,.34),.29)
	else:
		F.steam_mark(m,Vector3(0,top-.56,.099),.51,"dcceb0")

static func paper_lantern(m,p: Vector3,r: float) -> void:
	m.use(A.Finish.LIGHT)
	m.turned(p,Vector2.ONE*r,[Vector2(.45,-1.0*r),Vector2(.80,-.79*r),Vector2(1,-.36*r),Vector2(1,.33*r),Vector2(.8,.79*r),Vector2(.43,r)],"f4d496",16)
	m.use(A.Finish.WOOD)
	for s in [-1.,1.]:
		m.turned(p+Vector3.UP*r*s*.88,Vector2.ONE*r,[Vector2(.58,0),Vector2(.58,.12*r),Vector2(.01,.12*r)],"856f50",16)
	for i in 5:
		var yy:=(i-2)*.27
		var radius:=sqrt(1.-pow(absf(yy)*.77,2))*1.007*r
		m.turned(p+Vector3.UP*yy*r,Vector2.ONE*radius,[Vector2(1,0),Vector2(1,.018*r)],"bd9d6f",16)

static func lights(m) -> void:
	m.use(A.Finish.WOOD)
	for s in [-1.,1.]:
		m.rod(Vector3(s*1.91,.04,0),Vector3(s*1.91,2.91,0),.07,"907d60",.06)
	for i in 12:
		var x:=-1.91+3.82*i/12.
		var next:=-1.91+3.82*(i+1)/12.
		m.rod(Vector3(x,2.59+.24*pow(x/1.91,2),0),Vector3(next,2.59+.24*pow(next/1.91,2),0),.017,"736c59",-1,5)
	for i in 5:
		var x:=(i-2)*.74
		var h:=2.54+.20*pow(x/1.91,2)
		m.use(A.Finish.CLOTH);m.rod(Vector3(x,h+.10,0),Vector3(x,h-.19,0),.009,"8f8369",-1,5)
		paper_lantern(m,Vector3(x,h-.31,0),.19 if i%2==1 else .22)

static func tips(m) -> void:
	m.use(A.Finish.WOOD)
	m.bevel(Vector3(0,.14,0),Vector3(1.41,.25,1.13),.09,"806f51")
	m.bevel(Vector3(0,.58,-.03),Vector3(1.33,.83,.97),.07,"aa8759")
	m.bevel(Vector3(0,1.01,-.03),Vector3(1.42,.13,1.02),.06,"cfaa72")
	for j in 6:
		m.box(Vector3((j-2.5)*.21,.59,.463),Vector3(.011,.69,.013),"866b4b")
	m.use(A.Finish.METAL)
	for x in [-.57,.57]:
		m.bevel(Vector3(x,.58,.48),Vector3(.067,.84,.044),.022,"a88f64")
	m.bevel(Vector3(.0,1.079,-.18),Vector3(.57,.018,.081),.024,"4c5349")
	m.bevel(Vector3(0,.73,.495),Vector3(.65,.30,.035),.049,"727d68")
	F.steam_mark(m,Vector3(0,.69,.52),.41,"eacd9d")
