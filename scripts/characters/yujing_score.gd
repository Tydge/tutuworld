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
const NECK := Vector3(15,32,30)
const FOLDED := Vector3(-49,61,-31)
const PEACOCK := [
	[0,FOLDED,NECK,Vector3(3,14,-16),Vector3(-9,-16,21)],[2,FOLDED,OFFER,Vector3(16,19,-29),Vector3(16,-18,-24)],
	[3.2,TRAIL,Vector3(-31,19,58),Vector3(25,20,-33),Vector3(22,-21,-27)],
	[4,TRAIL,OFFER,Vector3(19,18,-29),Vector3(-4,-16,21)],[5.5,WING,NECK,Vector3(-8,17,-26),Vector3(-18,-19,30)],
	[7,ARCH,WING,Vector3(-12,-18,24),Vector3(-12,20,-27)],[8.5,FOLDED,FOLDED,Vector3(12,-10,18),Vector3(5,15,25)],
	[10,NECK,FOLDED,Vector3(4,-19,29),Vector3(-16,21,-27)],[11.3,OFFER,TRAIL,Vector3(23,-17,29),Vector3(19,16,26)],
	[12,NECK,TRAIL,Vector3(10,-18,23),Vector3(-13,17,-28)],[14,ARCH,ARCH,Vector3(-11,4,4),Vector3(-16,-4,15)],
	[16,WING,WING,Vector3(-7,-10,7),Vector3(-10,12,-20)],[17.5,TRAIL,NECK,Vector3(11,15,-24),Vector3(-11,-17,24)],
	[19,FOLDED,OFFER,Vector3(14,18,-21),Vector3(13,-15,-17)],[20,FOLDED,NECK,Vector3(3,14,-16),Vector3(-9,-16,21)]
]
const PEACOCK_FEET := [
	[0,Z,Z,-.55,.72],[2,Z,Vector3(.26,0,.52),-.7,.62],[3.2,Z,Vector3(.26,0,.52),.62,.52],
	[4,Z,Vector3(.26,0,.52),.8,.65],[5.5,Vector3(-.39,.66,-.5),Vector3(.26,0,.52),1,.89],
	[7,Vector3(-.60,.71,-.32),Vector3(.26,0,.52),1,.93],[8.5,Vector3(-.45,0,.14),Vector3(.26,0,.52),-.7,.61],
	[10,Vector3(-.45,0,.14),Vector3(.29,.47,-.43),-.9,.82],[11.3,Vector3(-.45,0,.14),Z,-.7,.52],
	[12,Vector3(-.45,0,.14),Z,-.9,.67],[14,Vector3(-.45,0,.14),Vector3(.53,.78,-.5),-1,.96],
	[16,Vector3(-.45,0,.14),Vector3(.57,.72,-.41),-1,.91],[17.5,Vector3(-.45,0,.14),Z,.68,.64],
	[19,Z,Z,.65,.57],[20,Z,Z,-.55,.72]
]
const FISH := [
	[0,TRAIL,OFFER,Vector3(8,8,-21),Vector3(2,-7,-24)],[2,GATHER,LOW,Vector3(23,16,-32),Vector3(17,-13,-29)],
	[3.5,WING,ARCH,Vector3(-12,-12,17),Vector3(-18,9,12)],[5,OFFER,WING,Vector3(7,-15,30),Vector3(-4,11,28)],
	[6.5,GATHER,OFFER,Vector3(17,16,-25),Vector3(10,-11,-28)],[8,TRAIL,CREST,Vector3(-9,12,-17),Vector3(-16,-8,-23)],
	[10,WING,WING,Vector3(-8,-13,21),Vector3(-12,10,25)],[12,GATHER,LOW,Vector3(19,14,-31),Vector3(15,-11,-27)],
	[13.5,TRAIL,ARCH,Vector3(-12,16,-24),Vector3(-18,-12,-28)],[15,OFFER,WING,Vector3(4,-11,32),Vector3(-5,9,31)],
	[17,LOW,OFFER,Vector3(13,14,-26),Vector3(6,-10,-29)],[18.5,ARCH,CREST,Vector3(-10,-7,11),Vector3(-15,5,17)],
	[20,TRAIL,OFFER,Vector3(8,8,-21),Vector3(2,-7,-24)]
]
# Alternating contacts trace a figure eight, with a pause where the lantern
# dives, short pursuit steps in the middle and a longer glide into the catch.
const FISH_CONTACTS := [
	[0,0,0,0],[1,-.37,.24,-17],[2,-.68,.64,-26],[3.5,-.88,.9,6],[4,-.58,1.13,34],[4.5,-.24,1.10,62],
	[5,.08,.92,86],[5.5,.35,.66,125],[6,.54,.35,165],[6.5,.66,.03,190],[7.5,.94,-.27,210],
	[8,1.13,-.49,235],[8.5,1.22,-.75,258],[9,1.05,-.98,279],[9.5,.73,-1.07,302],[10,.45,-.85,333],
	[11,.18,-.54,358],[12,-.12,-.16,383],[13.5,-.49,.16,402],[14,-.70,.36,379],[14.5,-.95,.25,354],
	[15,-1.06,-.06,326],[15.5,-.89,-.39,309],[16,-.59,-.56,302],[17,-.29,-.47,318],[18.5,-.14,-.23,341],[20,0,0,360]
]
const ARMS := {L.SLEEVE:SLEEVE,L.DRUM:DRUM,L.PIPA:PIPA,L.YANGGE:YANGGE,L.PEACOCK:PEACOCK,L.FISH:FISH}
const FEET := {L.SLEEVE:SLEEVE_FEET,L.DRUM:DRUM_FEET,L.PIPA:PIPA_FEET,L.YANGGE:YANGGE_FEET,L.PEACOCK:PEACOCK_FEET}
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
		L.PEACOCK:
			p.gaze.z += 7.*sin(beat*PI)
			p.left_arm.y += 5.*sin(beat*PI*.8)
			p.right_arm.y -= 5.*sin(beat*PI*.8)
			p.torso.z += 16.*(smoothstep(3.5,6.,beat)-smoothstep(8.,10.,beat))-14.*(smoothstep(11.,14.,beat)-smoothstep(17.,20.,beat))
		L.FISH:
			p.left_step *= Vector3(.82,1.,.82)
			p.right_step *= Vector3(.82,1.,.82)
			p.torso *= Vector3(.78,.78,.57)
			p.extension = .84+.11*pow(sin(beat*PI),2.)
			p.right_arm.z += 10.*sin(beat*PI/2.)

static func jump(beat: float, start: float, end: float, height: float) -> float:
	var t := clampf((beat-start)/(end-start),0.,1.)
	return 4.*t*(1.-t)*height

