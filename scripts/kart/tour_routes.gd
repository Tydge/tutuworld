extends RefCounted
## The three additional circuits in each regional draw, ordered by layout number.
## Feature pairs store lap fraction and lateral offset in metres.
const ROUTES := {
	"coast": [
		{
			"title": "帆影港湾", "note": "卸货码头的双折弯，绕过信标后沿港口直道加速。",
			"knots": [
				Vector2(-40, 49), Vector2(10, 49), Vector2(46, 51), Vector2(68, 35), Vector2(62, 11),
				Vector2(28, 8), Vector2(25, -13), Vector2(61, -20), Vector2(71, -48), Vector2(41, -66),
				Vector2(12, -53), Vector2(-15, -54), Vector2(-38, -72), Vector2(-70, -59), Vector2(-79, -32),
				Vector2(-50, -8), Vector2(-62, 10), Vector2(-76, 26), Vector2(-65, 45),
			],
			"pad": Vector2(0.13, -3.2),
			"markers": [Vector2(0.4, 3.6), Vector2(0.72, -3.7)],
		},
		{
			"title": "风车岬角", "note": "风车高台接下坡长弯，选好落点后冲出岬角。",
			"knots": [
				Vector2(-44, 53), Vector2(-9, 54), Vector2(28, 46), Vector2(58, 54), Vector2(83, 30),
				Vector2(67, 1), Vector2(46, -13), Vector2(56, -36), Vector2(39, -60), Vector2(12, -71),
				Vector2(-5, -42), Vector2(-27, -32), Vector2(-53, -44), Vector2(-80, -33), Vector2(-86, -4),
				Vector2(-62, 11), Vector2(-69, 31),
			],
			"pad": Vector2(0.38, 2.8),
			"markers": [Vector2(0.19, -3.8), Vector2(0.78, 3.6)],
		},
		{
			"title": "白沙月牙湾", "note": "沿沙洲过连续 S 弯，艇阵外侧留有宽阔的超车线。",
			"knots": [
				Vector2(-43, 43), Vector2(-11, 56), Vector2(26, 65), Vector2(53, 49), Vector2(41, 26),
				Vector2(19, 16), Vector2(26, -8), Vector2(63, -13), Vector2(81, -34), Vector2(64, -58),
				Vector2(31, -70), Vector2(6, -58), Vector2(-4, -31), Vector2(-28, -21), Vector2(-51, -36),
				Vector2(-73, -24), Vector2(-85, 4), Vector2(-71, 30),
			],
			"pad": Vector2(0.52, -2.8),
			"markers": [Vector2(0.31, 3.5), Vector2(0.84, -3.6)],
		},
	],
	"valley": [
		{
			"title": "松岭盘山", "note": "沿松坡爬上林脊，过山屋再接下山的回头弯。",
			"knots": [
				Vector2(-47, 49), Vector2(-12, 49), Vector2(21, 57), Vector2(48, 51), Vector2(74, 65),
				Vector2(93, 43), Vector2(72, 22), Vector2(38, 18), Vector2(33, -5), Vector2(67, -17),
				Vector2(72, -43), Vector2(47, -65), Vector2(14, -73), Vector2(-6, -50), Vector2(-34, -40),
				Vector2(-61, -54), Vector2(-86, -37), Vector2(-77, -11), Vector2(-55, 5), Vector2(-70, 26),
			],
			"pad": Vector2(0.55, 2.8),
			"markers": [Vector2(0.28, -3.6), Vector2(0.81, 3.6)],
		},
		{
			"title": "花溪双桥", "note": "穿过花田，两次过溪，在宽弯外侧争取加速。",
			"knots": [
				Vector2(-48, 38), Vector2(-18, 49), Vector2(15, 58), Vector2(48, 48), Vector2(69, 21),
				Vector2(52, 0), Vector2(27, -8), Vector2(23, -31), Vector2(49, -50), Vector2(35, -70),
				Vector2(4, -76), Vector2(-22, -56), Vector2(-37, -31), Vector2(-68, -28), Vector2(-89, -5),
				Vector2(-80, 21),
			],
			"pad": Vector2(0.14, -3.0),
			"markers": [Vector2(0.46, 3.7), Vector2(0.72, -3.6)],
		},
		{
			"title": "杉林伐木道", "note": "木料堆旁依次换线，出弯就是穿过高杉的长直道。",
			"knots": [
				Vector2(-42, 60), Vector2(0, 60), Vector2(44, 60), Vector2(71, 43), Vector2(67, 17),
				Vector2(45, 3), Vector2(58, -21), Vector2(82, -36), Vector2(64, -61), Vector2(28, -66),
				Vector2(3, -41), Vector2(-23, -53), Vector2(-54, -68), Vector2(-81, -47), Vector2(-84, -16),
				Vector2(-62, -2), Vector2(-47, 15), Vector2(-64, 36),
			],
			"pad": Vector2(0.07, -3.0),
			"markers": [Vector2(0.68, -3.8), Vector2(0.76, 3.8)],
		},
	],
	"icefield": [
		{
			"title": "冰晶回廊", "note": "晶簇外的冰面大弯容易推头，出冰后可借加速带回速。",
			"knots": [
				Vector2(-55, 46), Vector2(-24, 59), Vector2(11, 59), Vector2(40, 43), Vector2(70, 41),
				Vector2(91, 18), Vector2(84, -13), Vector2(65, -33), Vector2(68, -58), Vector2(47, -76),
				Vector2(13, -65), Vector2(5, -39), Vector2(-14, -20), Vector2(-42, -37), Vector2(-70, -30),
				Vector2(-84, -4), Vector2(-67, 18),
			],
			"pad": Vector2(0.57, -2.8),
			"markers": [Vector2(0.18, 3.7), Vector2(0.77, -3.7)],
		},
		{
			"title": "雪松邮路", "note": "从雪镇的邮路进松林，快直道之后是连续收紧的弯。",
			"knots": [
				Vector2(-55, 48), Vector2(-23, 50), Vector2(8, 59), Vector2(41, 66), Vector2(65, 47),
				Vector2(63, 23), Vector2(39, 4), Vector2(57, -12), Vector2(78, -31), Vector2(64, -58),
				Vector2(32, -64), Vector2(5, -50), Vector2(-17, -63), Vector2(-44, -59), Vector2(-60, -36),
				Vector2(-45, -14), Vector2(-60, 3), Vector2(-83, 20), Vector2(-80, 40),
			],
			"pad": Vector2(0.1, 2.9),
			"markers": [Vector2(0.61, -3.7), Vector2(0.84, 3.6)],
		},
		{
			"title": "霜钟环湖", "note": "沿湖岸寻找教堂钟楼，在冰弯前完成减速。",
			"knots": [
				Vector2(-52, 51), Vector2(-14, 57), Vector2(22, 55), Vector2(62, 61), Vector2(87, 40),
				Vector2(92, 7), Vector2(88, -29), Vector2(63, -55), Vector2(34, -45), Vector2(15, -24),
				Vector2(-7, -32), Vector2(-22, -58), Vector2(-56, -68), Vector2(-82, -44), Vector2(-73, -16),
				Vector2(-49, 2), Vector2(-63, 24),
			],
			"pad": Vector2(0.78, -3.0),
			"markers": [Vector2(0.14, -3.8), Vector2(0.62, 3.6)],
		},
	],
	"jade": [
		{
			"title": "南市穿街", "note": "穿行在布棚和铺面之间，从连续街角切入集市直街。",
			"knots": [
				Vector2(-43, 62), Vector2(-6, 62), Vector2(35, 62), Vector2(68, 59), Vector2(75, 35),
				Vector2(48, 20), Vector2(26, 14), Vector2(23, -6), Vector2(52, -14), Vector2(71, -34),
				Vector2(62, -63), Vector2(31, -67), Vector2(4, -53), Vector2(-23, -59), Vector2(-54, -61),
				Vector2(-69, -40), Vector2(-49, -16), Vector2(-70, 3), Vector2(-76, 36),
			],
			"pad": Vector2(0.12, 2.8),
			"markers": [Vector2(0.3, -3.8), Vector2(0.83, 3.8)],
		},
		{
			"title": "御苑花径", "note": "绕月洞门与园林松石，反向连续弯之后是跨渠桥。",
			"knots": [
				Vector2(-42, 43), Vector2(-16, 58), Vector2(15, 62), Vector2(42, 47), Vector2(65, 48),
				Vector2(81, 28), Vector2(64, 5), Vector2(37, 3), Vector2(28, -19), Vector2(44, -44),
				Vector2(24, -66), Vector2(-8, -71), Vector2(-28, -48), Vector2(-43, -23), Vector2(-68, -22),
				Vector2(-86, 0), Vector2(-69, 21),
			],
			"pad": Vector2(0.72, -2.8),
			"markers": [Vector2(0.22, -3.7), Vector2(0.53, 3.7)],
		},
		{
			"title": "鼓楼三折", "note": "绕鼓楼与宫墙做三次换向，最后一段桥面可以并排冲线。",
			"knots": [
				Vector2(-46, 58), Vector2(-8, 58), Vector2(30, 57), Vector2(69, 49), Vector2(79, 24),
				Vector2(60, 4), Vector2(48, -14), Vector2(71, -36), Vector2(51, -64), Vector2(20, -67),
				Vector2(-1, -48), Vector2(-17, -21), Vector2(-41, -26), Vector2(-59, -50), Vector2(-82, -37),
				Vector2(-85, -11), Vector2(-61, 10), Vector2(-68, 35),
			],
			"pad": Vector2(0.08, -2.8),
			"markers": [Vector2(0.4, 3.6), Vector2(0.79, -3.8)],
		},
	],
}
