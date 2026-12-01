extends RefCounted
## Four loops around the caldera. Positions are metres, features are (lap fraction, lane).
const ROUTES := [
	{
		"title":"白崖逐风", "note":"沿白崖外沿爬升，在海峡上方的高架弯看清下一段下坡。",
		"knots":[Vector2(-46,56),Vector2(-8,61),Vector2(33,51),Vector2(66,32),Vector2(77,5),Vector2(51,-5),Vector2(43,-27),Vector2(61,-48),Vector2(44,-65),Vector2(5,-77),Vector2(-27,-73),Vector2(-54,-58),Vector2(-75,-28),Vector2(-83,-4),Vector2(-72,9),Vector2(-64,24),Vector2(-74,39)],
		"pad":Vector2(.38,2.6), "markers":[Vector2(.22,-3.6),Vector2(.76,3.7)]
	},
	{
		"title":"风帆港环线", "note":"从晒帆场驶上防波堤，贴近水面的快弯接上港湾折返。",
		"knots":[Vector2(-48,57),Vector2(-8,57),Vector2(36,57),Vector2(69,43),Vector2(71,20),Vector2(43,14),Vector2(27,-3),Vector2(45,-22),Vector2(69,-35),Vector2(55,-57),Vector2(19,-63),Vector2(-1,-43),Vector2(-24,-31),Vector2(-52,-50),Vector2(-79,-44),Vector2(-88,-18),Vector2(-77,9),Vector2(-57,16),Vector2(-65,35)],
		"pad":Vector2(.075,-2.8), "markers":[Vector2(.46,3.8),Vector2(.82,-3.7)]
	},
	{
		"title":"蓝穹钟楼坡", "note":"绕礼堂台基连续换向，登到钟楼脚下，再顺长弯俯冲回城。",
		"knots":[Vector2(-37,59),Vector2(2,59),Vector2(37,45),Vector2(72,48),Vector2(88,27),Vector2(62,12),Vector2(37,3),Vector2(33,-18),Vector2(63,-26),Vector2(71,-48),Vector2(49,-69),Vector2(15,-65),Vector2(-10,-42),Vector2(-32,-51),Vector2(-63,-53),Vector2(-82,-28),Vector2(-76,0),Vector2(-50,10),Vector2(-60,32)],
		"pad":Vector2(.60,-2.7), "markers":[Vector2(.28,3.8),Vector2(.87,-3.6)]
	},
	{
		"title":"露台花巷", "note":"穿过盛放的三角梅与葡萄架，连续 S 弯后从露台外侧加速。",
		"knots":[Vector2(-47,50),Vector2(-18,61),Vector2(13,62),Vector2(41,46),Vector2(64,53),Vector2(82,32),Vector2(64,12),Vector2(37,13),Vector2(32,-7),Vector2(55,-20),Vector2(65,-43),Vector2(41,-61),Vector2(16,-52),Vector2(-3,-30),Vector2(-26,-39),Vector2(-43,-62),Vector2(-70,-50),Vector2(-76,-23),Vector2(-53,-9),Vector2(-51,10),Vector2(-72,25)],
		"pad":Vector2(.82,2.7), "markers":[Vector2(.25,-3.7),Vector2(.68,3.6)]
	},
]

static func elevation(p: Vector2, layout: int) -> float:
	match layout:
		0: return 9.5+18.0*(1.0-smoothstep(-74.,6.,p.x)) + 5.0*smoothstep(12.,68.,-p.y) + 1.2*sin(p.y*.047)
		1: return 2.4+9.8*smoothstep(-34.,56.,p.x) + 1.8*smoothstep(3.,52.,-p.y) + .6*sin(p.y*.055)
		2: return 5.8+18.5*smoothstep(-23.,66.,p.x) + 7.2*smoothstep(2.,67.,-p.y) + 1.4*sin((p.x+p.y)*.044)
	return 5.6+10.7*smoothstep(-48.,48.,-p.y)+6.2*smoothstep(-10.,71.,p.x)+1.2*sin(p.x*.065+p.y*.028)
