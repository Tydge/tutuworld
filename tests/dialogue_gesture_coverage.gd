extends SceneTree

const Profiles = preload("res://scripts/city/npc_profiles.gd")
const Jade = preload("res://scripts/jade/residents.gd")
const Aegean = preload("res://scripts/aegean/residents.gd")
const Winter = preload("res://scripts/icefield/winter_neighbors.gd")
const Gestures = preload("res://scripts/city/dialogue_gestures.gd")
const Emotes = preload("res://scripts/characters/emote_motion.gd")

func _initialize() -> void:
	var ids: Array = ["CatTeacher","Youmu","Panda","ValleyVisitor0","ValleyVisitor1","JadeEmperor"]
	ids.append_array(Profiles.MERCHANTS.keys())
	ids.append_array(Winter.DIALOGUE.keys())
	for i in Profiles.PEOPLE.size():ids.append("Passerby"+str(i))
	for i in Jade.PEOPLE.size():ids.append("JadeCitizen_"+str(i))
	for shop in Jade.SHOPS:ids.append("JadeVendor_"+shop)
	var lines := {}
	for id: String in ids:
		for row in Profiles.profile(id).lines: add_line(lines,id,row.text)
	for id: String in Jade.AFTER_WORK:
		add_line(lines,id,Jade.AFTER_WORK[id][1])
	for request in preload("res://scripts/jade/rounds/scholars.gd").REQUESTS:
		for id: String in Jade.DECREE_CONTACTS:
			var district := int(Jade.DECREE_CONTACTS[id])
			add_line(lines,id,request[district+4]+"。多亏殿里那道朱批。")
	for i in Aegean.PEOPLE.size():
		var neighbour: Array = Aegean.PEOPLE[i]
		for line: String in [neighbour[2],neighbour[3]]: add_line(lines,"CalderaCitizen"+str(i),line)
	for shop: String in Aegean.GREETINGS:
		add_line(lines,"CalderaSeller_"+shop,Aegean.GREETINGS[shop])
	var audit := OS.get_environment("TUTU_DIALOGUE_AUDIT")
	if not audit.is_empty():
		var file := FileAccess.open(audit,FileAccess.WRITE)
		for line in lines:
			file.store_line(JSON.stringify({"npc":lines[line],"text":line,"gesture":Gestures.BY_LINE.get(line,"")}))
	var matched := Gestures.BY_LINE.size()
	var ok := matched*5 >= lines.size() and matched*4 <= lines.size()
	for line in Gestures.BY_LINE:
		var action: String=Gestures.BY_LINE[line]
		if not lines.has(line) or not Emotes.is_known(action) or Emotes.is_dance(action):
			push_error("Unmatched dialogue or gesture: "+line)
			ok=false
	print("DIALOGUE_COVERAGE_RESULT ", "PASS" if ok else "FAIL", " lines=", lines.size(), " matched=", Gestures.BY_LINE.size())
	quit(0 if ok else 1)

func add_line(lines: Dictionary, speaker: String, line: String) -> void:
	if not lines.has(line):
		lines[line]=[]
	if not speaker in lines[line]:
		lines[line].append(speaker)
