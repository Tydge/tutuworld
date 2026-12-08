extends SceneTree
const Rules = preload("res://scripts/spa/rules.gd")
const Baths = preload("res://scripts/spa/baths.gd")
const Catalog = preload("res://scripts/spa/catalog.gd")
const Sites = preload("res://scripts/spa/sites.gd")
const Maps = preload("res://scripts/services/map_routes.gd")
const Authority = preload("res://scripts/services/local_authority.gd")
const Session = preload("res://scripts/services/session.gd")
# Deliberately supply actual CharacterBody3D inhabitants; an unbound bath must
# never manufacture anonymous townspeople when its map has not entered the tree.
class Survey extends Node:
	var ready_for_paths := true
	func path_between(from: Vector3, to: Vector3) -> PackedVector3Array:
		return PackedVector3Array([from,to])

class Island extends Node3D:
	var map_id := "city"
	var navigation := Survey.new()
	var npcs: Array[CharacterBody3D] = []
	var targets := {}
	var talking_npc := ""
	func online_players() -> Array:return []
	func _ready() -> void:
		add_child(navigation)
		for i in 8:
			var actor: CharacterBody3D = preload("res://scripts/characters/animal_factory.gd").create()
			actor.name = "Islander%d" % i
			add_child(actor)
			actor.position = Sites.approach(map_id)+Vector3(i+2,0.,-6.)
			npcs.append(actor)
			var target:={"kind":"npc","name":"居民%d"%i,"node":actor}
			if i<4:target.resident_role="neighbor"
			elif i==4:target.resident_role="errand_contact"
			elif i==5:target.resident_role="imperial_court"
			elif i==6:target.kind="shop";target.resident_role="neighbor"
			# The eighth target intentionally has no declared role.
			targets[str(actor.name)] = target

var failures: Array[String] = []
var checked := 0

func check(condition: bool, label_: String) -> void:
	checked += 1
	if not condition:
		failures.append(label_)
		print("FAIL ",label_)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sim := Baths.new()
	var actor := Authority.new()
	var sites: Dictionary = actor.state.spa_sites
	for map_id: String in Maps.IDS:
		var base: Dictionary = sites[map_id]
		var starter := Rules.validate(map_id,base.elements)
		check(starter.ok,"Opening garden is navigable on "+map_id+": "+starter.get("message",""))
		check(base.elements.size()==7,"Compact starter leaves open building space")
		var entrance_direction := Sites.shore_direction(map_id)
		check(base.elements.all(func(row):return Vector3(row.x,0.,row.z).dot(entrance_direction)>0.),"The starter garden occupies the entrance side on "+map_id)
		check(Rules.normalize(JSON.parse_string(JSON.stringify(sites)))[map_id]==base,"Layout survives numeric JSON reload on "+map_id)
		check(Rules.validate(map_id,[]).ok,"A temporarily empty bath can be published")
		for kind: String in Catalog.ITEMS:
			if Catalog.ITEMS[kind].group=="service":continue
			for rot in 4:
				var item := {"id":"fixture","kind":kind,"x":.5,"z":.5,"rot":rot}
				var result := Rules.validate(map_id,[item])
				check(result.ok,kind+" reachable at rotation "+str(rot)+" from "+map_id+" "+str(result.message))
	verify_temperatures(sites.city)
	var start: Dictionary = sites.city
	var at := Sites.entrance("city")
	var original_coins := int(actor.state.coins)
	check(not sim.command(sites,actor,Vector3.ZERO,"spa_begin",{}).ok,"Remote building rejected")
	var lease := sim.command(sites,actor,at,"spa_begin",{})
	check(lease.ok,"Public building from the entrance")
	var draft: Array = start.elements.duplicate(true)
	draft.append({"id":"new","kind":"pool_moon","x":9.,"z":7.,"rot":0,"water":"yuzu"})
	var published := {"lease":lease.lease,"revision":0,"elements":draft}
	check(not sim.command(sites,actor,at,"spa_finish",published.merged({"revision":6},true)).ok,"Stale revision rejected")
	check(not sim.command(sites,actor,at,"spa_finish",published.merged({"lease":"other"},true)).ok,"Copied or expired token rejected")
	check(not sim.command(sites,actor,at,"spa_finish",published.merged({"elements":[null]},true)).ok,"Malformed row rejected atomically")
	check(not sim.command(sites,actor,at,"spa_finish",published.merged({"elements":[draft[-1],draft[-1]]},true)).ok,"Duplicate ID rejected")
	check(not Rules.validate("city",[draft[-1].merged({"x":20.},true)]).ok,"Footprint crossing the boundary rejected")
	check(not Rules.validate("city",[draft[-1].merged({"water":"other"},true)]).ok,"Unknown spring water rejected")
	check(not Rules.validate("city",[{"id":"pot","kind":"tip_box","x":0.,"z":0.,"rot":0}]).ok,"Cannot duplicate the permanent public tip box")
	check(not Rules.validate("city",[{"id":"wall","kind":"pool_cedar","x":0.,"z":-17.5,"rot":0}]).ok,"Cannot seal public entrance")
	actor.state.coins=1
	check(not sim.command(sites,actor,at,"spa_finish",published).ok and sim.builder("city")==actor.state.player_id and start.revision==0,"Insufficient funds preserve draft lease and public grounds")
	actor.state.coins=original_coins
	var result := sim.command(sites,actor,at,"spa_finish",published)
	check(result.ok and actor.state.coins==original_coins-Catalog.ITEMS.pool_moon.price,"Publishing charges exactly the catalog price")
	check(Rules.quote(start,draft).cost==0,"Moving the old pool is free")
	var stowed := Rules.quote(start,start.elements.slice(0,-1))
	check(stowed.stock.get("pool_moon",0)==1 and stowed.cost==0,"Removing a purchased object returns it to public storage")
	var restored := Rules.quote({"elements":start.elements.slice(0,-1),"stock":stowed.stock},draft)
	check(restored.cost==0 and restored.stock.is_empty(),"Placing a stored pool is free exactly once")
	check(not sim.command(sites,actor,Vector3.ZERO,"spa_use",{"id":"service"}).ok,"A distant player cannot use a spa facility")
	var vending := Rules.find(start,"service")
	var front: Vector3 = Sites.from_row("city",vending)*Catalog.approach(vending.kind)
	var balance := int(actor.state.coins)
	result=sim.command(sites,actor,front,"spa_use",{"id":"service"})
	check(result.ok and actor.state.coins==balance-3 and sim.live("city").uses.size()==1,"Vending consumes exactly three shells and reserves a real slot")
	check(not sim.command(sites,actor,front,"spa_use",{"id":"service"}).ok and actor.state.coins==balance-3,"Re-entering a drink action cannot spend twice")
	actor.state.stamina=40.
	sim.active_uses("city")[actor.state.player_id].seconds=5.
	check(sim.command(sites,actor,front,"spa_leave",{}).ok and actor.state.stamina>=43. and sim.live("city").uses.is_empty(),"Leaving releases seat, pays rest benefit and returns a landing")
	actor.state.stamina=actor.stamina_max()
	check(sim.command(sites,actor,front,"spa_use",{"id":"service"}).ok,"Full stamina does not prevent using a facility")
	sim.active_uses("city")[actor.state.player_id].seconds=5.
	var full:=sim.command(sites,actor,front,"spa_leave",{})
	check(full.ok and full.message.contains("耐力已满") and not full.message.contains("恢复") and actor.state.stamina==actor.stamina_max(),"Full-stamina receipt reports the actual limit")
	var moves := 0; var bathing := false; var using := false; var tip_amount := 0
	for i in 80:sim.step("city",start,.1)
	check(sim.live("city").guests.is_empty(),"A venue without real residents never creates substitute visitors")
	var island := Island.new()
	root.add_child(island)
	sim.bind_residents(island)
	var arrivals := {}
	var returned := {}
	sim.clock("city").rng.seed = 3197
	for i in 4800:
		if sim.step("city",start,.1):tip_amount = int(start.tips)
		var guest_data := sim.clock("city").guests
		for g: Dictionary in guest_data:
			arrivals[g.key] = g.actor
			if g.phase=="return":returned[g.key]=true
		for guest: Dictionary in guest_data:
			if guest.phase == "use":
				if guest.action == "bathe":bathing=true
				else:using=true
			elif float(guest.pos.distance_to(Rules.gate("city")))>2.:moves+=1
	check(bathing and using and moves>20 and start.visits>1 and tip_amount>0,"Random guests enter, navigate, use bath and services, exit, and leave tips")
	check(arrivals.size()==4 and returned.size()==4,"Each of the island's four original bodies visits and walks back home")
	check(island.npcs.slice(4).all(func(n):return not arrivals.has(str(n.name))),"The shop, story contact, courtier and unclassified target never enter the lottery")
	check(arrivals.values().all(func(n):return n in island.npcs),"All touring actors are the island's original nodes")
	sim.unbind_residents(island)
	check(island.npcs.all(func(n):return not n.has_meta("spa_visit")),"Detaching a map releases original resident routines")
	island.free()
	balance=actor.state.coins
	check(not sim.command(sites,actor,Vector3.ZERO,"spa_collect",{}).ok,"Tip box cannot be claimed across the map")
	check(sim.command(sites,actor,at,"spa_collect",{}).ok and start.tips==0 and actor.state.coins==balance+tip_amount,"Public jar moves its entire balance into the claimant wallet")
	check(not sim.command(sites,actor,at,"spa_collect",{}).ok and actor.state.coins==balance+tip_amount,"Empty jar never pays twice")
	check(Rules.normalize(null).size()==5,"Existing saves get five independent public gardens")
	await local_transactions()
	print("SPA_AUTHORITY_RULES_RESULT checks=",checked," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)

func verify_temperatures(site:Dictionary) -> void:
	var default_pool:Dictionary=Rules.find(site,"spring")
	for water:String in Catalog.WATERS:
		var old_row:=default_pool.duplicate()
		old_row.water=water
		old_row.erase("temperature")
		var migrated:Dictionary=Rules.normalize({"city":{"elements":[old_row],"tips":17,"revision":8}}).city
		var expected:="cold" if water=="soda" else "hot"
		check(migrated.elements[0].temperature==expected and migrated.tips==17 and migrated.revision==8,"Legacy "+water+" keeps its garden and takes its natural temperature")
		for temperature:String in ["cold","hot"]:
			var row:=old_row.duplicate()
			row.temperature=temperature
			var accepted:=Rules.validate("city",[row])
			var reloaded:Dictionary=Rules.normalize(JSON.parse_string(JSON.stringify({"city":{"elements":[row]}}))).city
			check(accepted.ok and accepted.elements[0].temperature==temperature and reloaded.elements[0].temperature==temperature,water+" can be saved and reloaded "+temperature)
			var edited:=Rules.quote(migrated,accepted.elements)
			check(edited.cost==0 and edited.stock.is_empty(),"Changing only "+water+" temperature preserves the wallet and stock")
	var invalid:=default_pool.duplicate()
	invalid.temperature="warmish"
	check(not Rules.validate("city",[invalid]).ok,"Invalid temperature cannot be published")

func local_transactions() -> void:
	var s := Session.new()
	root.add_child(s)
	s.create_character("汤屋账房","bunny","bow_rose")
	var path := ProjectSettings.globalize_path("res://.qa-artifacts/spa-economy-"+str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(path)
	s.save_path=path.path_join("world.json"); s.test_mode=false
	var at := Sites.entrance("city")
	s.set_player_position(at)
	s.spa_site("city").tips=37
	var balance := int(s.state().coins)
	var lease: Dictionary = await s.spa_request("spa_begin")
	check(lease.ok,"Real session opens a site")
	var draft: Array=s.spa_site("city").elements.duplicate(true)
	draft.append({"id":"extra","kind":"bench","x":12.,"z":12.,"rot":0})
	var args := {"lease":lease.lease,"revision":lease.revision,"elements":draft}
	s.save_path=path.path_join("missing/world.json")
	var failure: Dictionary=await s.spa_request("spa_finish",args)
	check(not failure.ok and s.spa_site("city").revision==0 and s.state().coins==balance and not s.spa_builder("city").is_empty(),"A failed disk commit preserves the lease, wallet and layout")
	s.save_path=path.path_join("world.json")
	var saved: Dictionary=await s.spa_request("spa_finish",args)
	check(saved.ok and s.state().coins==balance-Catalog.ITEMS.bench.price,"Safely retry the exact draft after storage recovers")
	var claimed: Dictionary=await s.spa_request("spa_collect")
	check(claimed.ok and claimed.amount==37,"Local player collects public tips")
	s.load_save()
	check(s.spa_site("city").tips==0 and s.spa_site("city").elements.size()==draft.size() and s.state().coins==balance-Catalog.ITEMS.bench.price+37,"True disk reload restores a matching wallet, public layout and jar")
	s.queue_free(); await process_frame
