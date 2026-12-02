extends RefCounted
const M=preload("res://scripts/aegean/masonry.gd")
const P=preload("res://scripts/city/prop_collisions.gd")
const G=preload("res://scripts/geometry.gd")
# Prompts, observations at the working counter and the details left after closing.
const USES={
"chart":["展读航图","羊皮纸上的赭线绕过暗礁，折到北湾避风处。","灯下那些针孔透出光来，连成领航人夜航的星路。"],
"clothes":["摸摸织样","细麻迎光能看见一格格经纬。折起的布边保留着深蓝染槽的味道。","木架上留了一匹还未裁开的亚麻，布边缝着试色的小样。"],
"bread":["看看石炉","面包师把面团放在炉膛边慢慢醒发，橄榄木只剩暗红的火心。","陶盘留着余温，炉门上用粉笔记了明早第一炉的时辰。"],
"fish":["辨认今日渔获","银腹鱼放在沥水的陶盘里，盘边压着今日的潮汐木签。","鱼摊已经洗净。明天出海的麻绳泡在木盆里。"],
"inn":["翻开住客簿","一页画着白色屋顶和两只海鸟，落款只有一个蓝色拇指印。","晚归的船员在空白处轻轻添了一颗星。"],
"oil":["转动榨油石","圆石缓缓转过，压裂橄榄果皮，空气里多了一股青香。","石槽已经洗过，沟底仍留着一线琥珀色的油。"],
"pot":["敲敲陶坯","窑工把干坯按回声分开。轻叩杯口，音色清脆的明天就能入窑。","架上新釉的陶罐在灯下泛青，明早才会完全凉透。"],
"glass":["看玻璃色板","举起钴蓝的薄片，窗外的白房子一下染成深海的颜色。","薄玻璃把桌边的灯影错开，映出两层摇晃的火焰。"],
"bells":["拉动钟绳","铜钟在石灰穹顶下回响，第二声才传到港湾。","屋外沉静下来，钟的尾音沿着崖壁传得很远。"],
"music":["拨一段里拉琴弦","七根弦的音高沿海风往上走。琴腹是用一块橄榄木慢慢挖成的。","夜里听得清弦尾的一点颤音。琴匣里压着主人手写的谱。"],
"post":["查看邮袋标签","港北、上崖、东坡，三只邮袋各结着不同颜色的绳。","最后一封信上画了一艘船。明早第一趟船会捎走它。"],
"tea":["闻一闻茶罐","百里香混了柠檬皮，扬起一点清凉的草香。","陶壶盖还温着，草木的香气在狭小的茶间久久不散。"],
"books":["读窗边的短诗","“海没有门，风却记得每个回家的名字。”页角夹着晒白的叶片。","书页上留着一张便条：夜读的人，请给后来者留一盏灯。"],
"herbs":["翻看草木标本","叶背的小绒毛能锁住晨雾。一张纸上记着它从火山灰里冒芽的日子。","干花已经收进暗柜，薄薄的柑橘香从木缝里透出来。"],
"honey":["观察蜂蜜的颜色","浅金色的是春花蜜。夏末采的百里香蜜更深，在窗边透着红。","封口的蜡还软，蜂农把盛蜜的罐子挪到最避风的那一面。"],
"weave":["拉动织机梭子","木梭滑过一片靛蓝，张紧的经线振出轻轻一声。","白日未织完的波浪纹停在半格，线轴上绑着主人的记号。"],
"sculpt":["触摸凿痕","石屑落在指间，粗凿留下的小沟与细砂磨过的地方手感分明。","石膏模边沿有一笔炭线，是石匠决定明早再修的地方。"],
"bath":["掬一捧温泉水","陶盆里冒着细泡，水底的一片浮石慢慢打转。","水面的灯影碎成两圈，又在池边合拢。"],
"paint":["展开写生册","一页海面试了七种蓝，画家在最亮的那片旁边写着“正午”。","画夹停在未画完的屋顶，留白处已经别上一枚调过色的纸片。"],
"stars":["转动观星仪","黄铜指针划过刻线。从这道小缝看出去，正好对准西边的山口。","星盘的指针指向港湾。沿着它向西看，天际第一颗星已经亮起。"]}
static func anchor(parent: Node3D,id: String,p: Vector3) -> void:
	var n:=Marker3D.new();n.name=id;n.position=p;parent.add_child(n)
static func vase(m: RefCounted,p: Vector3,s: float,col: String) -> void:
	m.turned(p,Vector2.ONE*s,[Vector2(.22,0),Vector2(.43,.10*s),Vector2(.50,.50*s),Vector2(.35,.82*s),Vector2(.20,.90*s),Vector2(.20,1.02*s),Vector2(.26,1.05*s),Vector2(.15,1.05*s)],col,14)
static func furnish(root: Node3D,use: String,w: float,d: float,idx: int) -> void:
	var m:=M.new();var x:float=w*.23;var z:float=-d*.30
	var desk:=Vector3(x,0,z)
	m.box(desk+Vector3(0,.85,0),Vector3(3.,.18,1.20),"b49067")
	for side in [-1,1]:m.box(desk+Vector3(side*1.19,.48,0),Vector3(.18,.76,.92),"927259")
	P.box(root,"TableCollision",desk+Vector3(0,.51,0),Vector3(3.,1.,1.2))
	var work:=Node3D.new();work.name="Work";work.position=desk+Vector3.UP*.95;root.add_child(work);var items:=M.new()
	if use in ["pot","tea","honey","oil","fish","herbs","glass","bread"]:
		for i in 5:
			var p:=Vector3(-1.+i*.49,0,cos(i*2.)*.20)
			if use=="bread":items.ellipsoid(p+Vector3.UP*.17,Vector3(.27,.20,.22),["daaa61","b5814f"][i%2])
			elif use=="fish":items.ellipsoid(p+Vector3.UP*.09,Vector3(.32,.09,.12),"8dadaf")
			else:vase(items,p,.35+(i%3)*.18,["d69c70","af7859","6f9c9e","e4c9a0","458397"][i])
		if use=="oil":items.turned(Vector3(0,0,-.12),Vector2(.52,.46),[Vector2(1,0),Vector2(1,.32),Vector2(.06,.32)],"999080")
	elif use in ["clothes","weave"]:
		for side in [-1,1]:items.box(Vector3(side*.85,.6,0),Vector3(.10,1.25,.12),"916b46")
		for i in 15:items.box(Vector3((i-7)*.095,.58,0),Vector3(.091,.86,.06),["4c7293","e7d9b8","89999a"][i%3])
		items.box(Vector3(0,1.13,0),Vector3(1.84,.1,.16),"9d764f")
	elif use in ["music","bells"]:
		for side in [-1,1]:items.box(Vector3(side*.51,.66,0),Vector3(.13,1.18,.14),"99724c")
		items.box(Vector3(0,1.21,0),Vector3(1.22,.13,.16),"b38c59")
		if use=="music":
			items.ellipsoid(Vector3(0,.22,0),Vector3(.55,.24,.22),"b78050")
			for i in 7:items.box(Vector3((i-3)*.105,.72,.05),Vector3(.015,.90,.017),"d8b773")
		else:
			for i in 3:items.turned(Vector3((i-1)*.34,.47,.02),Vector2.ONE*.2,[Vector2(1,0),Vector2(.72,.08),Vector2(.54,.31),Vector2(.18,.37)],"c59d61")
	elif use in ["bath","sculpt","stars"]:
		items.turned(Vector3(0,.05,0),Vector2(.70,.55),[Vector2(.45,0),Vector2(1,.35),Vector2(.89,.37),Vector2(.72,.22)],"a3b9aa" if use=="bath" else "c5ab7b")
		if use=="stars":items.box(Vector3(0,.47,.04),Vector3(1.1,.07,.08),"a18048")
	else:
		for i in range(5):items.box(Vector3(-.68+i*.16,.10+i*.05,-.12),Vector3(.76,.050,.51),["527d89","c7aa86","c9c8a4"][i%3])
		items.box(Vector3(.64,.03,.14),Vector3(.67,.045,.64),"f5e5bc")
	items.build(work,"Display")
	for i in range(3):vase(m,Vector3(-w*.38+i*.43,.14,-d*.38),.60+i*.16,["ceab7d","bc8765","6a97a7"][i])
	m.build(root,"RoomFittings")
	var seat:=Node3D.new();seat.name="Seat";root.add_child(seat);seat.position=Vector3(-w*.32,.13,d*.03)
	var chair:=M.new();chair.box(Vector3(0,.5,0),Vector3(1,.14,.85),"ac8c62");chair.box(Vector3(0,.87,-.34),Vector3(.95,.57,.12),"497ca0")
	for side in [-1,1]:chair.box(Vector3(side*.38,.26,0),Vector3(.11,.48,.64),"937757")
	chair.build(seat,"Chair");P.box(seat,"SeatCollision",Vector3(0,.48,0),Vector3(1.,.92,.8))
	anchor(seat,"SeatAnchor",Vector3(0,.56,.07));anchor(seat,"ExitAnchor",Vector3(0,0,1.18))
	if use=="inn":
		var bed:=Node3D.new();bed.name="Bed";bed.position=Vector3(w*.30,.13,d*.23);root.add_child(bed)
		var mattress:=M.new();mattress.box(Vector3(0,.31,0),Vector3(1.5,.43,2.35),"b49a75");mattress.box(Vector3(0,.59,0),Vector3(1.46,.23,2.30),"e6ddc4");mattress.box(Vector3(0,.74,-.71),Vector3(1.13,.15,.53),"f4ebd6");mattress.box(Vector3(0,.74,.52),Vector3(1.48,.08,.93),"60879d");mattress.build(bed,"LinenBed")
		P.box(bed,"BedFrame",Vector3(0,.36,0),Vector3(1.5,.70,2.35))
		for pair in [["SleepAnchor",Vector3(0,.77,0)],["SleepExit",Vector3(-1.45,0,0)],["ActionAnchor",Vector3(-1.03,0,0)]]:anchor(bed,pair[0],pair[1])
