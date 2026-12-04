extends RefCounted
## Derive protected people from their original game services, independently of the baths scheduler.
const CourtAndMarket=preload("res://scripts/jade/street_life.gd")
const JadePeople=preload("res://scripts/jade/residents.gd")
const Registration=preload("res://scripts/kart/registration.gd")

static func duty(world:Node3D,id:String) -> String:
	var target:Dictionary=world.targets.get(id,{})
	if target.get("kind","")=="shop":return "shop/"+str(target.shop)
	if target.get("name","")==Registration.MARSHALS[world.map_id].name:return "race_marshal_identity"
	match world.map_id:
		"city":
			if id=="CatTeacher":return "town_mentor"
		"icefield":
			if id=="SnowBaker":return "bakery"
		"valley":
			if id=="Panda":return "resident_cottage"
		"jade":
			if id=="JadeEmperor":return "throne_audience"
			if JadePeople.AFTER_WORK.has(id):return "workshop_story"
			if id in ["JadeCitizen_0","JadeCitizen_8"]:return "district_decree"
			if id.begins_with("JadeCitizen_"):
				var i:=int(id.trim_prefix("JadeCitizen_"))
				if CourtAndMarket.MORNING_COURT.has(i):return "morning_court"
				if i in CourtAndMarket.CUSTOMERS or i in CourtAndMarket.DELIVERIES:return "market_scene"
	return ""

static func split(world:Node3D) -> Dictionary:
	var residents:=PackedStringArray()
	var protected:Dictionary={}
	for actor:CharacterBody3D in world.npcs:
		var id:=str(actor.name)
		var role:=duty(world,id)
		if role.is_empty():residents.append(id)
		else:protected[id]=role
	return {"residents":residents,"protected":protected}
