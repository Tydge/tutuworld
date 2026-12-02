extends RefCounted
## The furniture is built at the same scale and orientation as the pose anchors.
const A = preload("res://scripts/spa/art_mesh.gd")
const OAK := "a6784d"
const HINOKI := "ccab78"
const CREAM := "e3d8b7"
const COPPER := "b59361"
const INK := "455655"
const TILE := "729d99"

static func plank(m, p: Vector3, dims: Vector3, hex: String = HINOKI) -> void:
	m.use(A.Finish.WOOD)
	m.bevel(p,dims,.039,hex)

static func feet(m,width: float,depth: float,height: float,thick: float=.11) -> void:
	m.use(A.Finish.WOOD)
	for x in [-1.,1.]:
		for z in [-1.,1.]:
			m.box(Vector3(x*width*.5,height*.5,z*depth*.5),Vector3(thick,height,thick),OAK)

static func slat_seat(m,center: Vector3,width: float,depth: float,hex: String = HINOKI) -> void:
	for i in 5:
		plank(m,center+Vector3(0,0,(i-2)*depth*.20),Vector3(width,.12,depth*.19),hex)

static func deck(m,width: float,depth: float) -> void:
	var strips := maxi(6,ceili(depth/.21))
	for i in strips:
		plank(m,Vector3(0,.045,-depth*.5+depth*(i+.5)/strips),Vector3(width,.085,depth/strips-.014),["ad9571","b89c72","a28a68"][i%3])

static func milk_bottle(m,p: Vector3,s: float,hue: String="e6d8b7") -> void:
	m.use(A.Finish.GLAZE)
	m.turned(p,Vector2.ONE*s,[Vector2(.27,0),Vector2(.32,.045*s),Vector2(.33,.59*s),Vector2(.20,.75*s),Vector2(.18,.92*s),Vector2(.22,.94*s),Vector2(.22,1.01*s),Vector2(.01,1.01*s)],hue,12)
	m.turned(p+Vector3.UP*.25*s,Vector2.ONE*s,[Vector2(.335,0),Vector2(.335,.21*s)],"deac8c",12)
	m.turned(p+Vector3.UP*.88*s,Vector2.ONE*s,[Vector2(.22,0),Vector2(.23,.075*s),Vector2(.01,.075*s)],"688c94",12)

static func bowl(m,p: Vector3,r: float,deep: float,hex: String) -> void:
	m.use(A.Finish.GLAZE)
	m.turned(p,Vector2.ONE*r,[Vector2(.48,0),Vector2(.72,deep*.24),Vector2(1,deep*.94),Vector2(.96,deep),Vector2(.85,deep*.82),Vector2(.43,deep*.27),Vector2(.02,deep*.23)],hex,24)

static func pail(m,p: Vector3,s: float) -> void:
	m.use(A.Finish.WOOD)
	m.turned(p,Vector2.ONE*s,[Vector2(.70,0),Vector2(.82,.09*s),Vector2(1,.98*s),Vector2(.92,1.02*s),Vector2(.78,.18*s),Vector2(.01,.16*s)],"c6a776",22)
	m.use(A.Finish.METAL)
	for band in [.18,.73]:
		m.turned(p+Vector3.UP*s*band,Vector2.ONE*s,[Vector2(.84+band*.19,0),Vector2(.84+band*.19,.055*s)],"737b70",22)

static func steam_mark(m,p: Vector3,s: float,hex: String) -> void:
	m.use(A.Finish.CLOTH)
	for j in 3:
		var last := p+Vector3((j-1)*.21*s,-.03*s,0)
		for k in 6:
			var t := (k+1)/6.
			var next := p+Vector3(((j-1)*.21+.065*sin(t*TAU))*s,(-.03+t*.44)*s,0)
			m.rod(last,next,.023*s,hex,-1,6)
			last = next
	for j in 8:
		var t := PI+PI*j/8.
		var u := PI+PI*(j+1)/8.
		m.rod(p+Vector3(cos(t)*.43*s,sin(t)*.15*s,0),p+Vector3(cos(u)*.43*s,sin(u)*.15*s,0),.024*s,hex,-1,6)

static func fixed(id: String, m) -> void:
	match id:
		"sauna": sauna(m)
		"vending": vending(m)
		"massage": massage(m)
		"shower": shower(m)
		"footbath": footbath(m)
		"tea": tea(m)
		"lounger": lounger(m)
		"waterfall": cascade(m)
		"steam": steam(m)
		"bucket": bucket_frame(m)
		"scrub": scrub(m)
		"bench": bench(m)

static func sauna(m) -> void:
	deck(m,4.32,3.61)
	for i in 17:
		var x := -2.00+i*.25
		plank(m,Vector3(x,1.38,-1.65),Vector3(.244,2.64,.14),["b59166","c5a175","bc9666"][i%3])
	for side in [-1.,1.]:
		for j in 8:
			var z: float = -1.57+j*.29
			if j in [2,3,4,5]:
				plank(m,Vector3(side*2.08,.64,z),Vector3(.13,1.18,.282))
				plank(m,Vector3(side*2.08,2.40,z),Vector3(.13,.31,.282))
				m.use(A.Finish.LIGHT)
				m.bevel(Vector3(side*2.09,1.72,z),Vector3(.076,.87,.269),.018,"b69668")
			else:
				plank(m,Vector3(side*2.08,1.32,z),Vector3(.13,2.50,.282))
		for h in [1.25,1.75,2.20]:
			plank(m,Vector3(side*2.165,h,-.53),Vector3(.08,.053,1.28),"826951")
		m.beam(Vector3(side*2.07,.1,1.51),Vector3(side*2.07,2.65,1.51),.20,.20,"8d6b4d")
	for j in 13:
		var x:=(j-6)*.345
		plank(m,Vector3(x,2.82-absf(x)*.095,-.18),Vector3(.334,.15,3.48),"92775b")
	# Snow-shedding shingled eaves with individually staggered cedar laps.
	for j in 5:
		for i in 13:
			var x:=(i-6)*.344
			var z:=(j-2)*.68-.13
			plank(m,Vector3(x,2.91-absf(x)*.095,z),Vector3(.35,.050,.70),["6d7c71","758174","69786e","7c8578"][(i+2*j)%4])
	plank(m,Vector3(0,2.984,-.13),Vector3(.16,.073,3.60),"818c7e")
	plank(m,Vector3(0,2.59,1.53),Vector3(4.50,.205,.20),"886747")
	slat_seat(m,Vector3(-.11,.43,-.74),3.3,.79)
	for s in [-1.,1.]:
		plank(m,Vector3(s*1.43,.23,-.77),Vector3(.18,.42,.66),"8a7454")
	for j in 2:
		plank(m,Vector3(-.1,.84+j*.22,-1.20),Vector3(3.33,.15,.10))
	m.use(A.Finish.METAL)
	m.bevel(Vector3(1.55,.37,.46),Vector3(.70,.68,.72),.08,"556061")
	m.use(A.Finish.STONE)
	for n in 14:
		var t := n*2.4
		var rr := .26*sqrt((n+.5)/14.)
		m.ellipsoid(Vector3(1.55+cos(t)*rr,.73+.08*(1.-rr/.26),.46+sin(t)*rr),Vector3(.12,.12,.11),["565b54","76766a","918779"][n%3],8,4)
	m.use(A.Finish.CLOTH)
	for side in [-1.,1.]:
		m.bevel(Vector3(side*1.92,2.45,1.53),Vector3(.27,.33,.05),.025,"426b68")
		steam_mark(m,Vector3(side*1.92,2.41,1.56),.26,"e8d5b0")

	# The rabbit ears clear the roof even on the raised seat. Below shoulder
	# height the same seat, heater and window hardware serve every species.
	lift_overhead(m,1.44,2.61,1.43)

static func lift_overhead(m,from_height:float,to_height:float,lift:float) -> void:
	for i in m.positions.size():
		var p:Vector3=m.positions[i]
		p.y+=lift*smoothstep(from_height,to_height,p.y)
		m.positions[i]=p

static func vending(m) -> void:
	m.use(A.Finish.GLAZE)
	m.bevel(Vector3(0,1.18,-.14),Vector3(1.53,2.29,1.00),.14,"668f90")
	m.bevel(Vector3(0,1.22,.375),Vector3(1.38,2.14,.075),.065,"e7d9b8")
	m.bevel(Vector3(-.13,1.49,.424),Vector3(1.0,1.20,.065),.064,"314e56")
	m.use(A.Finish.LIGHT)
	m.bevel(Vector3(-.13,2.19,.427),Vector3(1.07,.18,.053),.05,"f7dba7")
	for row in 3:
		for col in 4:
			milk_bottle(m,Vector3(-.49+col*.23,1.00+row*.32,.46),.23,["efdec4","d6a071","dbaa88","e1d1a7"][(col+row)%4])
		m.use(A.Finish.METAL)
		m.box(Vector3(-.13,.99+row*.32,.509),Vector3(.94,.024,.14),"9daca5")
	m.use(A.Finish.GLAZE)
	m.bevel(Vector3(0,.45,.43),Vector3(.94,.33,.13),.035,"34464a")
	m.bevel(Vector3(.54,1.43,.43),Vector3(.19,.39,.09),.02,"577376")
	m.use(A.Finish.METAL)
	m.box(Vector3(.54,1.54,.482),Vector3(.106,.028,.012),"e7cc93")
	m.use(A.Finish.LIGHT)
	m.ellipsoid(Vector3(.54,1.35,.48),Vector3(.042,.042,.02),"9edea1")
	for j in 5:
		m.use(A.Finish.METAL);m.box(Vector3(-.38+j*.19,.14,.397),Vector3(.13,.018,.014),"687873")

static func massage(m) -> void:
	m.use(A.Finish.METAL)
	m.bevel(Vector3(0,.17,-.11),Vector3(1.58,.31,1.86),.19,"616c65")
	m.use(A.Finish.WOOD)
	for side in [-1.,1.]:
		m.bevel(Vector3(side*.69,.64,.0),Vector3(.25,.82,1.51),.12,"a78568")
		m.use(A.Finish.CLOTH)
		m.bevel(Vector3(side*.68,.99,.03),Vector3(.32,.15,1.43),.066,"647e77")
		m.use(A.Finish.WOOD)
	m.use(A.Finish.CLOTH)
	m.bevel(Vector3(0,.47,.06),Vector3(1.14,.24,1.1),.10,"8ba19a")
	var start: int = m.positions.size()
	m.bevel(Vector3.ZERO,Vector3(1.31,1.48,.31),.13,"65817b")
	for j in 5:
		m.bevel(Vector3(0,-.49+j*.23,.16),Vector3(1.02,.15,.071),.053,"759188")
	m.bevel(Vector3(0,.54,.22),Vector3(.76,.26,.16),.08,CREAM)
	m.transform_since(start,Basis(Vector3.RIGHT,-.22),Vector3(0,1.11,-.60))
	m.bevel(Vector3(0,.36,.81),Vector3(.87,.24,.49),.10,"91a39a")
	m.use(A.Finish.LIGHT);m.ellipsoid(Vector3(.68,1.085,.32),Vector3(.054,.018,.043),"f0c488")

static func shower(m) -> void:
	deck(m,1.93,1.85)
	m.use(A.Finish.WOOD)
	for j in 7:
		m.rod(Vector3((j-3)*.25,.1,-.73),Vector3((j-3)*.25,1.83+.10*sin(j),-.73),.080,["929a65","a5aa73","b7b47e"][j%3])
	m.use(A.Finish.METAL)
	m.rod(Vector3(0,.12,-.48),Vector3(0,2.55,-.48),.073,COPPER)
	m.rod(Vector3(0,2.55,-.48),Vector3(0,2.55,.25),.064,COPPER)
	m.turned(Vector3(0,2.37,.25),Vector2.ONE*.34,[Vector2(.96,0),Vector2(1,.04),Vector2(.28,.12)],"a68d64",18)
	m.rod(Vector3(-.29,1.03,-.43),Vector3(.29,1.03,-.43),.054,"bca478")
	m.use(A.Finish.GLAZE)
	for side in [-1.,1.]:
		m.ellipsoid(Vector3(side*.29,1.03,-.39),Vector3(.072,.065,.066),"95a6ad" if side<0 else "c48779")

	lift_overhead(m,1.40,2.36,1.27)

static func footbath(m) -> void:
	deck(m,3.45,2.34)
	m.use(A.Finish.STONE)
	m.bevel(Vector3(0,.18,.48),Vector3(3.22,.29,1.13),.13,"83978b")
	m.use(A.Finish.GLAZE);m.bevel(Vector3(0,.314,.48),Vector3(2.90,.047,.85),.17,"86b6ad")
	slat_seat(m,Vector3(0,.44,-.43),3.26,.68)
	for s in [-1.,1.]:
		plank(m,Vector3(s*1.29,.24,-.44),Vector3(.15,.42,.55),OAK)
		plank(m,Vector3(s*1.58,.84,-.71),Vector3(.10,1.23,.10),OAK)
	for i in 2:
		plank(m,Vector3(0,1.04+i*.20,-.73),Vector3(3.26,.12,.08))

static func tea(m) -> void:
	deck(m,2.65,1.93)
	plank(m,Vector3(0,.81,-.28),Vector3(2.44,.15,.91))
	for s in [-1.,1.]:
		plank(m,Vector3(s*.98,.44,-.30),Vector3(.18,.72,.64),OAK)
		plank(m,Vector3(s*1.15,1.39,-.62),Vector3(.12,2.75,.14),OAK)
	plank(m,Vector3(0,2.72,-.22),Vector3(2.69,.17,1.51),"826d54")
	m.use(A.Finish.CLOTH)
	for i in 5:
		m.bevel(Vector3((i-2)*.49,2.38,.48),Vector3(.48,.52,.058),.04,"94a489" if i%2==0 else "a1ab8d")
	steam_mark(m,Vector3(0,2.30,.519),.65,"eee3bf")
	m.use(A.Finish.GLAZE)
	m.turned(Vector3(-.28,.90,-.18),Vector2.ONE*.27,[Vector2(.61,0),Vector2(1,.13),Vector2(.92,.32),Vector2(.47,.39),Vector2(.23,.42)],"6e8983")
	m.rod(Vector3(-.10,1.06,-.14),Vector3(.13,1.21,-.12),.073,"90a39a",.035)
	m.ellipsoid(Vector3(-.28,1.34,-.18),Vector3(.07,.041,.07),"9f906c")
	for i in 3:
		bowl(m,Vector3(.25+i*.22,.90,.03),.095,.125,"e4d8b8")

	lift_overhead(m,1.50,2.55,.94)

static func lounger(m) -> void:
	m.use(A.Finish.WOOD)
	var outline := [Vector3(0,.28,1.20),Vector3(0,.43,.75),Vector3(0,.46,.23),Vector3(0,.43,-.10),Vector3(0,.55,-.46),Vector3(0,1.04,-1.24)]
	for s in [-1.,1.]:
		for j in range(outline.size()-1):
			m.beam(outline[j]+Vector3.RIGHT*.70*s,outline[j+1]+Vector3.RIGHT*.70*s,.13,.11,"99784f")
		for z in [-.73,.78]:
			m.beam(Vector3(s*.62,.03,z+.10),Vector3(s*.62,.43,z),.12,.13,"99784f")
	for j in range(outline.size()-1):
		var a: Vector3=outline[j]
		var b: Vector3=outline[j+1]
		for k in 5:
			var p:=a.lerp(b,k/5.)+Vector3.UP*.041
			plank(m,p,Vector3(1.40,.055,a.distance_to(b)/5.*.94),["bea47c","b59a72"][k%2])
	m.use(A.Finish.CLOTH)
	var start: int = m.positions.size()
	m.bevel(Vector3.ZERO,Vector3(1.13,.16,.37),.075,"d5c9ae")
	m.transform_since(start,Basis(Vector3.RIGHT,.40),Vector3(0,.95,-1.01))

static func cascade(m) -> void:
	m.use(A.Finish.STONE)
	m.bevel(Vector3(0,.08,.05),Vector3(2.98,.14,2.83),.29,"919d90")
	for j in 4:
		for i in 4:
			var x := (i-1.5)*.72+.08*sin(float(j+i)*2.0)
			var z := -1.12+.039*sin(i+float(j)*1.3)
			m.bevel(Vector3(x,.32+j*.56,z),Vector3(.725,.55,.47+.06*sin(j+i)),.14,["9b9f95","93998d","a7aa99","818e82"][(j*3+i)%4])
	m.use(A.Finish.METAL)
	m.bevel(Vector3(0,2.36,-.51),Vector3(1.45,.15,1.03),.055,"909f91")
	m.bevel(Vector3(0,2.36,-.028),Vector3(1.25,.083,.14),.036,"aab6a7")
	m.use(A.Finish.STONE)
	for side in [-1.,1.]:
		m.ellipsoid(Vector3(side*1.03,.26,-.68),Vector3(.39,.37,.38),"7d887a",9,4)
		m.ellipsoid(Vector3(side*1.02,.52,-.64),Vector3(.27,.08,.25),"84936e",10,4)

	lift_overhead(m,1.12,2.31,1.23)

static func steam(m) -> void:
	feet(m,1.24,.83,.76)
	plank(m,Vector3(0,.82,-.23),Vector3(1.68,.15,1.07),"937951")
	bowl(m,Vector3(0,.90,-.17),.43,.30,"a0b8a4")
	m.use(A.Finish.GLAZE)
	m.ellipsoid(Vector3(0,1.15,-.18),Vector3(.34,.035,.34),"93a88a",16,5)
	for side in [-1.,1.]:
		var x: float = side*.63
		m.turned(Vector3(x,.89,-.33),Vector2.ONE*.146,[Vector2(.67,0),Vector2(1,.11),Vector2(.83,.34),Vector2(.56,.38)],"7d9c92",12)
		m.use(A.Finish.LEAF)
		for j in 5:
			var a := TAU*j/5.
			m.leaf(Vector3(x,1.23,-.33),Vector3(x+cos(a)*.19,1.42+sin(a)*.09,-.33+sin(a)*.13),.052,.035,"789369")

static func bucket_frame(m) -> void:
	deck(m,2.33,2.24)
	for side in [-1.,1.]:
		plank(m,Vector3(side*.99,1.41,-.06),Vector3(.16,2.78,.18),"a2855d")
		m.beam(Vector3(side*.98,2.23,-.06),Vector3(side*.54,2.77,-.06),.09,.12,OAK)
	plank(m,Vector3(0,2.79,-.06),Vector3(2.25,.17,.19),"ad9063")
	m.use(A.Finish.METAL)
	m.rod(Vector3(-.99,2.49,-.06),Vector3(.99,2.49,-.06),.047,"7c8070")
	m.use(A.Finish.CLOTH)
	m.rod(Vector3(.74,2.76,-.06),Vector3(.77,1.29,.08),.021,"bca06a")
	m.use(A.Finish.WOOD)
	m.ellipsoid(Vector3(.77,1.25,.08),Vector3(.054,.092,.055),"9b7445")

	lift_overhead(m,1.40,2.40,1.51)

static func scrub(m) -> void:
	deck(m,1.97,1.93)
	m.use(A.Finish.STONE)
	m.bevel(Vector3(0,.19,-.49),Vector3(1.63,.25,.60),.068,"8c9a8c")
	pail(m,Vector3(-.19,.32,-.51),.34)
	m.use(A.Finish.WOOD)
	m.rod(Vector3(.19,.58,-.47),Vector3(.54,.72,-.57),.034,"c6a77b")
	m.ellipsoid(Vector3(.56,.73,-.56),Vector3(.115,.057,.096),"ccad80")
	slat_seat(m,Vector3(.0,.28,.25),.84,.66)
	for side in [-1.,1.]:
		plank(m,Vector3(side*.30,.18,.25),Vector3(.10,.27,.45),OAK)
	m.use(A.Finish.GLAZE)
	m.bevel(Vector3(.55,.337,-.49),Vector3(.27,.075,.21),.023,"f1d5b5")

static func bench(m) -> void:
	for side in [-1.,1.]:
		plank(m,Vector3(side*1.27,.27,0),Vector3(.18,.50,1.02),"937752")
		m.beam(Vector3(side*1.27,.47,-.36),Vector3(side*1.27,1.25,-.49),.11,.14,"9a7a57")
	slat_seat(m,Vector3(0,.47,.05),3.16,.90)
	for j in 3:
		plank(m,Vector3(0,.85+.18*j,-.44-j*.023),Vector3(3.06,.15,.095),["c6a775","cbb387","b89a70"][j])
	for side in [-1.,1.]:
		m.beam(Vector3(side*1.46,.48,.39),Vector3(side*1.46,.81,.37),.09,.10,OAK)
		plank(m,Vector3(side*1.46,.85,0),Vector3(.13,.078,.87),HINOKI)

static func moving(id: String,m) -> bool:
	match id:
		"bucket":
			pail(m,Vector3(0,-.48,0),.52)
			m.use(A.Finish.METAL)
			for side in [-1.,1.]:
				m.rod(Vector3(side*.48,-.09,0),Vector3(side*.49,.28,0),.024,"848977")
			m.rod(Vector3(-.49,.28,0),Vector3(.49,.28,0),.024,"848977")
		"vending":
			milk_bottle(m,Vector3.ZERO,.34)
		_:
			return false
	return true

static func water_stream(id: String,m) -> bool:
	m.use(A.Finish.GLAZE)
	match id:
		"shower":
			for i in 12:
				var t := TAU*i/12.
				var start := Vector3(.22*cos(t),3.64,.25+.22*sin(t))
				var target := Vector3(.39*cos(t),.09,.25+.39*sin(t))
				m.rod(target,start,.012,"d2eee8",.008,5)
		"waterfall":
			for i in 13:
				var x := (i-6)*.085
				m.face(Vector3(x-.052,.10,.25),Vector3(x+.052,.10,.25),
					Vector3(x+.044,3.58,.042),Vector3(x-.044,3.58,.042),Vector3.BACK,"bbdadd")
		"bucket":
			for i in 9:
				var t := TAU*i/9.
				var start := Vector3(cos(t)*.17,3.84,.31+sin(t)*.11)
				m.rod(Vector3(cos(t)*.33,.12,.44+sin(t)*.26),start,.023,"cfebe3",.034,6)
		"scrub":
			for i in 3:
				m.rod(Vector3(-.13+i*.08,.48,-.47),Vector3(-.03+i*.05,.71,-.40),.01,"b9d8cf",.018,5)
		_:
			return false
	return true
