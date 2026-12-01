extends RefCounted
## Copy the local residents’ identities and current outfits for the race.
static func roster(city:Node=null) -> Array:
	var drivers:Array=[]
	if is_instance_valid(city):
		for npc in city.npcs:
			var target:Dictionary=city.targets.get(str(npc.name),{})
			if target.get("name","")!="":
				drivers.append({"npc":str(npc.name),"name":target.name,"species":npc.rig_profile.species_id,"equipment":npc.get_meta("equipment",{}).duplicate(true)})
	if not drivers.is_empty():return drivers
	# Only detached, legacy heats without a world use the original island profiles.
	for i in 4:
		var p:Dictionary=preload("res://scripts/city/npc_profiles.gd").PEOPLE[i]
		drivers.append({"npc":"Passerby%d"%i,"name":p.name,"species":"bunny","equipment":{"head":p.head,"body":p.body}})
	return drivers

