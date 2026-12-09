extends RefCounted
## Stage directions are in the dancer's frame. Arm keys give elevation, elbow
## flexion and horizontal sweep. The last contact always resolves to the first.
const L := preload("res://scripts/jade/dance_lessons.gd")
const LOW := Vector3(-62, 18, 20)
const GATHER := Vector3(-34, 74, 61)
const OFFER := Vector3(-12, 21, 67)
const WING := Vector3(7, -12, -9)
const ARCH := Vector3(27, -3, 15)
const TRAIL := Vector3(-28, 10, -42)
const CREST := Vector3(14, 36, 15)
const Z := Vector3.ZERO

# Long breath: cast each cuff separately, both cuffs fly on the pivot,
# descend in opposite planes, then retrieve the silk one hand at a time.
const SLEEVE := [
	[0,GATHER,LOW,Vector3(7,4,12),Vector3(3,-3,12)],
	[2.5,LOW,OFFER,Vector3(16,12,-25),Vector3(6,-8,-24)],
	[4,TRAIL,ARCH,Vector3(-8,17,-31),Vector3(-15,-8,-26)],
	[5.7,OFFER,WING,Vector3(8,-7,12),Vector3(-3,7,9)],
	[7.4,ARCH,TRAIL,Vector3(-11,-18,32),Vector3(-15,12,28)],
	[9,GATHER,GATHER,Vector3(14,3,-12),Vector3(8,-4,-10)],
	[10.6,WING,CREST,Vector3(-11,10,-16),Vector3(-16,-6,-24)],
	[12.1,ARCH,WING,Vector3(-5,-11,18),Vector3(-10,7,21)],
	[13.5,OFFER,TRAIL,Vector3(15,-16,26),Vector3(6,11,19)],
	[15,LOW,OFFER,Vector3(19,13,-24),Vector3(9,-8,-22)],
	[16.5,WING,ARCH,Vector3(-10,14,-26),Vector3(-16,-8,-29)],
	[18.7,CREST,GATHER,Vector3(-6,-13,19),Vector3(-9,6,23)],
	[20,TRAIL,LOW,Vector3(15,-6,13),Vector3(8,6,11)],
	[22,OFFER,GATHER,Vector3(3,-8,20),Vector3(-4,8,15)],
	[24,GATHER,LOW,Vector3(7,4,12),Vector3(3,-3,12)]
]
const SLEEVE_FEET := [
	[0,Z,Z,-.1,.91],[2.5,Z,Vector3(.46,0,.39),-.8,.64],
	[4,Z,Vector3(.46,0,.39),.85,.96],[5.7,Vector3(-.41,0,.23),Vector3(.46,0,.39),.64,.74],
	[7.4,Vector3(-.41,0,.23),Vector3(.24,.42,-.29),-.9,.94],
	[9,Vector3(-.41,0,.23),Z,-.6,.60],[10.6,Vector3(-.18,.55,-.36),Z,1,.97],
	[12.1,Vector3(-.18,.55,-.36),Z,1,.93],[13.5,Vector3(-.64,0,.25),Z,.5,.63],
	[15,Vector3(-.64,0,.25),Vector3(.4,0,.38),-.68,.68],[16.5,Vector3(-.31,.28,-.48),Vector3(.4,0,.38),.98,.96],
	[18.7,Z,Vector3(.4,0,.38),.6,.83],[20,Z,Vector3(.18,0,-.35),-.82,.66],[22,Z,Z,.23,.90],[24,Z,Z,-.1,.91]
]
# Percussion is sampled separately on an authored sequence of alternating
# blows, flams and rests. The trunk and legs phrase across the drum accents.
const DRUM := [
	[0,ARCH,GATHER,Vector3(2,-9,16),Vector3(-8,3,6)],
	[2,WING,CREST,Vector3(11,16,-28),Vector3(2,-9,-20)],[4,CREST,WING,Vector3(-5,-16,28),Vector3(-10,8,18)],
	[6,ARCH,LOW,Vector3(17,-9,-20),Vector3(5,7,-17)],[8,WING,CREST,Vector3(-10,15,26),Vector3(-13,-9,15)],
	[10,CREST,ARCH,Vector3(16,-11,-23),Vector3(7,7,-15)],[11.5,ARCH,WING,Vector3(-11,-12,32),Vector3(-16,7,22)],
	[13,GATHER,GATHER,Vector3(20,8,-20),Vector3(8,-5,-9)],[15,WING,ARCH,Vector3(-14,12,-33),Vector3(-16,-8,-26)],
	[16,LOW,GATHER,Vector3(18,-7,14),Vector3(9,7,16)],[18,CREST,LOW,Vector3(4,13,-29),Vector3(-7,-8,-20)],
	[20,LOW,ARCH,Vector3(11,-14,28),Vector3(2,8,18)],[22,ARCH,ARCH,Vector3(-11,0,0),Vector3(-14,0,0)],
	[23,LOW,OFFER,Vector3(16,-11,20),Vector3(6,6,18)],[24,ARCH,GATHER,Vector3(2,-9,16),Vector3(-8,3,6)]
]
const DRUM_FEET := [
	[0,Z,Z,-.6,.75],[1,Z,Vector3(.18,.78,.45),-.95,.90],[2,Z,Vector3(.42,0,.44),.72,.55],
	[3,Vector3(-.20,.78,.51),Vector3(.42,0,.44),.96,.93],[4,Vector3(-.42,0,.5),Vector3(.42,0,.44),-.67,.57],
	[5,Vector3(-.42,0,.5),Vector3(.25,.56,-.35),-.87,.87],[6,Vector3(-.42,0,.5),Z,.74,.60],
	[7,Vector3(-.28,.62,-.39),Z,.97,.95],[8,Z,Z,-.5,.62],[9,Z,Vector3(.5,.64,.21),-.96,.89],
	[10,Z,Vector3(.48,0,.31),.8,.54],[11.5,Vector3(-.52,.42,.48),Vector3(.23,.30,-.41),-.1,.91],
	[13,Vector3(-.45,0,.27),Vector3(.35,0,-.15),-.65,.54],[15,Vector3(-.25,.33,-.34),Vector3(.52,.48,.45),.1,.92],
	[16,Vector3(-.38,0,-.12),Vector3(.4,0,.34),.65,.54],[17,Z,Vector3(.4,0,.34),-.63,.78],
	[18,Z,Vector3(.28,.81,.48),-.98,.89],[19,Z,Vector3(.34,0,-.23),.72,.64],
	[20,Vector3(-.23,.71,.45),Vector3(.34,0,-.23),.93,.86],[21,Vector3(-.46,0,.23),Vector3(.34,0,-.23),-.6,.57],
	[22,Vector3(-.46,0,.23),Vector3(.52,.61,-.24),-.9,.94],[23,Vector3(-.46,0,.23),Z,.71,.65],[24,Z,Z,-.6,.75]
]
const BEHIND := Vector3(-3,24,-75)
const PLUCK := Vector3(-32,54,-60)
const PIPA := [
	[0,OFFER,GATHER,Vector3(5,-8,17),Vector3(3,6,20)],[2,GATHER,OFFER,Vector3(11,12,-23),Vector3(8,-6,-20)],
	[4,WING,GATHER,Vector3(-9,-18,29),Vector3(-14,11,26)],[5.5,ARCH,TRAIL,Vector3(-13,-19,35),Vector3(-16,13,28)],
	[7,BEHIND,OFFER,Vector3(9,13,-22),Vector3(-8,-9,-31)],[8.5,BEHIND,PLUCK,Vector3(-11,-22,36),Vector3(-14,15,-32)],
	[10.5,BEHIND,PLUCK,Vector3(-12,-22,36),Vector3(-15,15,-32)],
	[12,TRAIL,ARCH,Vector3(12,14,-23),Vector3(-6,-12,-22)],
	[14,BEHIND,PLUCK,Vector3(-13,21,-32),Vector3(-16,-15,30)],[16,BEHIND,PLUCK,Vector3(-13,21,-32),Vector3(-16,-15,30)],
	[18,WING,OFFER,Vector3(14,7,18),Vector3(7,-8,13)],[19.5,ARCH,WING,Vector3(-8,-18,34),Vector3(-12,12,28)],
	[21,GATHER,LOW,Vector3(19,10,-24),Vector3(13,-6,-18)],[22.5,OFFER,TRAIL,Vector3(-5,-11,20),Vector3(-10,8,25)],
	[24,OFFER,GATHER,Vector3(5,-8,17),Vector3(3,6,20)]
]
const PIPA_FEET := [
	[0,Z,Z,.35,.83],[2,Vector3(-.34,0,.24),Z,-.7,.71],[4,Vector3(-.34,0,.24),Vector3(.25,.54,-.52),-.95,.96],
	[5.5,Vector3(-.34,0,.24),Vector3(.25,.67,-.54),-.95,.97],[7,Vector3(-.34,0,.24),Vector3(.32,0,.34),.7,.62],
	[8.5,Vector3(-.45,.83,-.49),Vector3(.32,0,.34),1,.92],[10.5,Vector3(-.45,.83,-.49),Vector3(.32,0,.34),1,.92],
	[12,Vector3(-.42,0,-.32),Vector3(.32,0,.34),-.73,.62],[14,Vector3(-.42,0,-.32),Vector3(.45,.76,.51),-1,.96],
	[16,Vector3(-.42,0,-.32),Vector3(.45,.76,.51),-1,.96],[18,Vector3(-.42,0,-.32),Z,.62,.72],
	[19.5,Vector3(-.33,.46,.53),Z,.92,.94],[21,Vector3(-.19,0,.41),Z,-.72,.63],[22.5,Vector3(-.19,0,.41),Vector3(.21,.32,-.41),-.88,.91],[24,Z,Z,.35,.83]
]
# Flower handkerchiefs cross a square of four steps, hitch on the offbeat
# and unwind to the other side. The handkerchief rotation follows the wrists.
const YANGGE := [
	[0,LOW,CREST,Vector3(2,13,-18),Vector3(-4,-10,-17)],[1.5,ARCH,GATHER,Vector3(-5,-17,24),Vector3(-12,11,20)],
	[3,GATHER,WING,Vector3(14,16,-26),Vector3(6,-12,-21)],[4,TRAIL,ARCH,Vector3(-5,18,-29),Vector3(-11,-12,-24)],
	[5.5,CREST,LOW,Vector3(-5,-16,27),Vector3(-11,10,22)],[7,OFFER,GATHER,Vector3(14,11,-23),Vector3(6,-9,-20)],
	[8,ARCH,TRAIL,Vector3(-7,-18,29),Vector3(-13,12,25)],[9.5,GATHER,CREST,Vector3(10,16,-24),Vector3(2,-11,-23)],
	[11,WING,WING,Vector3(-10,0,0),Vector3(-14,0,0)],[12,LOW,LOW,Vector3(18,0,0),Vector3(10,0,0)],
	[13,ARCH,LOW,Vector3(-4,-19,30),Vector3(-11,12,23)],[14,LOW,ARCH,Vector3(-4,19,-30),Vector3(-11,-12,-23)],
	[15,ARCH,CREST,Vector3(-9,-11,22),Vector3(-13,8,22)],[16,LOW,CREST,Vector3(2,13,-18),Vector3(-4,-10,-17)]
]
const YANGGE_FEET := [
	[0,Z,Z,-.68,.73],[.75,Z,Vector3(.22,.48,-.33),-.87,.87],[1.5,Z,Vector3(.20,0,.46),.72,.69],
	[2.5,Vector3(.38,0,.76),Vector3(.20,0,.46),-.67,.74],[3,Vector3(.38,0,.76),Vector3(.47,.52,.27),-.94,.95],
	[4,Vector3(.38,0,.76),Vector3(.73,0,.14),.73,.69],[5,Vector3(.12,0,-.14),Vector3(.73,0,.14),-.73,.68],
	[6,Vector3(.12,0,-.14),Vector3(.28,0,-.48),.74,.70],[7,Vector3(-.36,.54,-.16),Vector3(.28,0,-.48),.96,.93],
	[8,Vector3(-.48,0,.21),Vector3(.28,0,-.48),-.75,.67],[9,Vector3(-.48,0,.21),Vector3(-.21,0,.44),.74,.69],
	[10,Vector3(-.73,0,.74),Vector3(-.21,0,.44),-.75,.70],[11,Vector3(-.73,0,.74),Vector3(-.30,.48,.28),-.95,.94],
	[12,Vector3(-.73,0,.74),Z,.73,.61],[13,Vector3(-.55,.47,.15),Z,.95,.92],[14,Vector3(-.29,0,.13),Vector3(.53,.49,.26),-.95,.92],
	[15,Vector3(-.29,0,.13),Z,.72,.69],[16,Z,Z,-.68,.73]
]
# The parasol is tilted across the shoulder, swept down to skim the street,
# then carried outward while the free heel draws up behind the standing knee.
const SHELTER := Vector3(12,5,3)
const DIP := Vector3(-21,12,8)
const TURN := Vector3(-7,22,3)
const PARASOL := [
	[0,TRAIL,DIP,Vector3(10,12,-23),Vector3(5,-11,-24)],
	[2.4,OFFER,SHELTER,Vector3(-9,18,-31),Vector3(-12,-12,28)],
	[4.1,WING,SHELTER,Vector3(-13,20,-37),Vector3(-18,-14,34)],
	[5.4,GATHER,DIP,Vector3(22,-13,30),Vector3(18,12,-28)],
	[6.3,ARCH,TRAIL,Vector3(10,-17,36),Vector3(2,12,-29)],
	[8.2,OFFER,TURN,Vector3(-12,14,-28),Vector3(-9,-11,30)],
	[9.1,TRAIL,SHELTER,Vector3(-6,17,-30),Vector3(-13,-12,30)],
	[11.4,ARCH,TURN,Vector3(-7,13,-22),Vector3(-16,-10,-28)],
	[12.5,LOW,DIP,Vector3(21,-11,32),Vector3(11,10,26)],
	[14.1,GATHER,DIP,Vector3(17,-18,36),Vector3(7,13,-34)],
	[15.4,OFFER,TURN,Vector3(-5,14,-28),Vector3(-12,-11,26)],
	[17.3,WING,SHELTER,Vector3(-11,16,-30),Vector3(-12,-11,35)],
	[19.0,CREST,TURN,Vector3(-9,12,-20),Vector3(-15,-8,-26)],
	[20.1,TRAIL,OFFER,Vector3(13,-12,34),Vector3(8,10,31)],
	[21.1,LOW,DIP,Vector3(23,-18,38),Vector3(15,12,36)],
	[22.5,OFFER,TURN,Vector3(-7,18,-28),Vector3(-10,-12,25)],
	[24,TRAIL,DIP,Vector3(10,12,-23),Vector3(5,-11,-24)]
]
const PARASOL_FEET := [
	[0,Z,Z,-.5,.74],[1.2,Z,Vector3(.55,0,.52),.76,.67],
	[2.4,Vector3(-.32,.55,-.54),Vector3(.55,0,.52),1,.96],
	[4.1,Vector3(-.32,.55,-.54),Vector3(.55,0,.52),1,.94],
	[5.4,Vector3(-.55,0,.33),Vector3(.55,0,.52),-.8,.54],
	[6.3,Vector3(-.55,0,.33),Z,-.84,.72],[7.3,Vector3(-.55,0,.33),Vector3(.51,0,-.22),.75,.65],
	[8.2,Vector3(-.34,.60,-.48),Vector3(.51,0,-.22),1,.96],
	[11.4,Vector3(-.34,.60,-.48),Vector3(.51,0,-.22),1,.96],
	[12.5,Vector3(-.40,0,.45),Vector3(.51,0,-.22),-.86,.52],
	[14.1,Vector3(-.40,0,.45),Vector3(.34,0,.57),.77,.70],
	[15.4,Z,Vector3(.34,0,.57),-.7,.84],
	[16.2,Z,Vector3(.30,.57,-.43),-.98,.93],[19,Z,Vector3(.30,.57,-.43),-.98,.94],
	[20.1,Z,Vector3(.51,0,.35),.77,.74],[21.1,Vector3(-.31,0,.49),Vector3(.51,0,.35),-.74,.59],
	[22.5,Vector3(-.31,0,.49),Z,.76,.82],[24,Z,Z,-.5,.74]
]
# A solo lion's three tests of the greens: sniff, retreat, pounce. Gestures
# switch from short asymmetrical head checks to a held airborne extension.
const PAWS := Vector3(-19,65,54)
const PROWL := Vector3(-48,47,48)
const LION := [
	[0,PROWL,PROWL,Vector3(19,2,0),Vector3(12,0,0)],
	[1,PAWS,PROWL,Vector3(-8,12,-25),Vector3(-12,-6,-34)],
	[2.4,PROWL,PAWS,Vector3(-6,-13,28),Vector3(-9,7,36)],
	[3.2,PAWS,PAWS,Vector3(7,0,0),Vector3(-12,0,0)],
	[4.1,PROWL,PROWL,Vector3(24,8,-15),Vector3(19,-5,-18)],
	[5.5,TRAIL,PAWS,Vector3(22,17,-31),Vector3(17,-8,-24)],
	[7,PAWS,PROWL,Vector3(10,-15,33),Vector3(-5,8,38)],
	[8.3,PROWL,PROWL,Vector3(27,0,0),Vector3(19,0,0)],
	[9.1,WING,ARCH,Vector3(-14,-12,24),Vector3(-18,8,26)],
	[10.5,PAWS,PAWS,Vector3(22,2,0),Vector3(15,0,0)],
	[12,PROWL,PAWS,Vector3(-12,-15,34),Vector3(-16,10,34)],
	[13,PAWS,PROWL,Vector3(-6,16,-32),Vector3(-13,-10,-37)],
	[14.2,PROWL,PROWL,Vector3(28,0,0),Vector3(22,0,0)],
	[15.4,ARCH,WING,Vector3(-17,10,-18),Vector3(-20,-6,-20)],
	[17.1,PAWS,PAWS,Vector3(24,-6,9),Vector3(15,4,12)],
	[18.4,PROWL,PROWL,Vector3(30,0,0),Vector3(22,0,0)],
	[19.2,PAWS,PAWS,Vector3(-18,0,0),Vector3(-18,0,0)],
	[20.2,ARCH,TRAIL,Vector3(-8,16,-28),Vector3(-14,-9,-32)],
	[21.1,TRAIL,ARCH,Vector3(-8,-16,28),Vector3(-14,9,32)],
	[22.7,PAWS,PAWS,Vector3(-13,0,0),Vector3(-18,0,0)],
	[24,PROWL,PROWL,Vector3(19,2,0),Vector3(12,0,0)]
]
const LION_FEET := [
	[0,Z,Z,0,.57],[1,Z,Vector3(.34,.75,.46),-.95,.92],[2,Z,Vector3(.34,0,.46),.75,.59],
	[2.4,Vector3(-.25,.67,.42),Vector3(.34,0,.46),.98,.90],[3.2,Vector3(-.47,0,.49),Vector3(.34,0,.46),-.68,.63],
	[4.1,Vector3(-.47,0,.49),Vector3(.47,0,-.19),.70,.54],[5.5,Vector3(-.33,.36,-.49),Vector3(.47,0,-.19),.96,.73],
	[6.4,Z,Vector3(.47,0,-.19),-.72,.59],[7,Z,Vector3(.3,.65,.5),-.97,.87],[8.3,Z,Vector3(.37,0,.41),.45,.52],
	[9.1,Vector3(-.47,.27,-.38),Vector3(.48,.43,.46),0,.91],
	[10.5,Vector3(-.53,0,.41),Vector3(.46,0,.49),-.6,.52],[12,Vector3(-.53,0,.41),Vector3(.4,.72,-.19),-.98,.92],
	[13,Vector3(-.53,0,.41),Vector3(.43,0,-.26),.72,.66],[14.2,Vector3(-.36,0,-.31),Vector3(.43,0,-.26),0,.52],
	[15.4,Vector3(-.50,.36,.47),Vector3(.53,.30,-.47),0,.95],[17.1,Vector3(-.52,0,.46),Vector3(.48,0,.37),.63,.53],
	[18.4,Z,Vector3(.48,0,.37),-.76,.50],[19.2,Z,Vector3(.30,.71,.55),-.97,.94],
	[20.2,Z,Vector3(.41,0,.24),.78,.65],[21.1,Vector3(-.38,.61,-.41),Vector3(.41,0,.24),.96,.89],
	[22.0,Vector3(-.37,0,.25),Vector3(.41,0,.24),-.75,.69],[22.7,Vector3(-.37,0,.25),Z,.72,.91],[24,Z,Z,0,.57]
]
const ARMS := {L.SLEEVE:SLEEVE,L.DRUM:DRUM,L.PIPA:PIPA,L.YANGGE:YANGGE,L.PARASOL:PARASOL,L.LION:LION}
const FEET := {L.SLEEVE:SLEEVE_FEET,L.DRUM:DRUM_FEET,L.PIPA:PIPA_FEET,L.YANGGE:YANGGE_FEET,L.PARASOL:PARASOL_FEET,L.LION:LION_FEET}
const DRUM_LEFT := [1.,3.,4.5,6.,7.5,9.,10.5,13.,14.,16.,17.,18.5,19.5,20.5,21.5,23.]
const DRUM_RIGHT := [.5,2.,4.,5.5,7.,8.,10.,12.75,13.5,15.75,16.5,18.,19.,20.,21.,21.75,23.]

static func strike(beat: float, hits: Array) -> float:
	var accent := 0.
	for hit: float in hits:
		# Fast downstroke and slower recoil, with the tip on the skin at hit.
		accent = maxf(accent, smoothstep(hit-.32,hit,beat)*(1.-smoothstep(hit,hit+.46,beat)))
	return accent

static func detail(p, id: String, beat: float) -> void:
	match id:
		L.SLEEVE:
			p.spin = -TAU*smoothstep(10.,12.55,beat)
			# Dip the elbow before the throw; the upper arm opens before the wrist unfolds.
			var l := sleeve_flick(beat,0.)
			var r := sleeve_flick(beat,1.)
			p.left_arm.x += 15.*minf(l,0.)
			p.left_arm.y -= 4.*l
			p.right_arm.x += 15.*minf(r,0.)
			p.right_arm.y -= 4.*r
			p.left_arm.z += 8.*sin(beat*PI/3.)
			p.right_arm.y -= 9.*sin(beat*PI/3.)
		L.DRUM:
			p.left_arm = p.left_arm.lerp(Vector3(-29,36,63),strike(beat,DRUM_LEFT))
			p.right_arm = p.right_arm.lerp(Vector3(-29,36,63),strike(beat,DRUM_RIGHT))
			p.flight = jump(beat,10.75,12.25,.48)+jump(beat,14.2,15.8,.57)
			p.spin = deg_to_rad(56.)*(smoothstep(10.,12.,beat)-smoothstep(14.,16.,beat))
		L.PIPA:
			p.spin = deg_to_rad(-174.)*(smoothstep(7.1,8.45,beat)-smoothstep(10.55,11.9,beat))+deg_to_rad(138.)*(smoothstep(12.1,13.95,beat)-smoothstep(16.05,17.9,beat))
			var behind := smoothstep(6.,8.,beat)*(1.-smoothstep(16.,18.,beat))
			p.right_arm.y += behind*9.*sin(beat*TAU*1.5)
		L.YANGGE:
			p.torso.y += 5.*sin(beat*PI)
			p.extension -= .07*pow(sin(beat*PI),2.)
			p.torso.z = p.torso.z*.75+8.*sin(beat*PI/4.)
		L.PARASOL:
			p.spin = TAU*(smoothstep(8.35,11.25,beat)-smoothstep(16.35,18.85,beat))
			p.gaze.z -= 19.*sin(p.spin)
		L.LION:
			p.left_step *= Vector3(.80,.88,.80)
			p.right_step *= Vector3(.80,.88,.80)
			p.extension = maxf(.63,p.extension)
			p.torso *= Vector3(.81,.84,.87)
			p.flight = jump(beat,8.55,9.95,.53)+jump(beat,14.55,16.5,.84)
			p.gaze.y += 8.*sin(beat*TAU)*(smoothstep(4.,5.,beat)-smoothstep(6.5,7.5,beat))

static func jump(beat: float, start: float, end: float, height: float) -> float:
	var t := clampf((beat-start)/(end-start),0.,1.)
	return 4.*t*(1.-t)*height


const SLEEVE_CASTS := [[1.9,0],[3.45,1],[5.1,0],[6.85,0],[7.15,1],[9.9,0],[10.65,1],[11.6,0],[13.3,1],[14.6,0],[15.9,1],[16.65,0],[18.1,1],[20.7,0],[22.1,1]]
static func sleeve_flick(beat: float, side: float) -> float:
	var amount := 0.
	for key in SLEEVE_CASTS:
		if key[1] != side: continue
		var t := fposmod(beat-float(key[0])+12.,24.)-12.
		amount += exp(-pow((t-.02)/.30,2.))-.57*exp(-pow((t+.38)/.23,2.))
	return amount
