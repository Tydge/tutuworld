extends SceneTree
## Exhaustively check shop stations and the actual walk available to every
## original resident. The journey acceptance drives a randomly selected body.
const Session=preload("res://scripts/services/session.gd")
const Maps=preload("res://scripts/services/map_routes.gd")
const Sites=preload("res://scripts/spa/sites.gd")
const Streets=preload("res://scripts/spa/resident_routes.gd")
const Visitors=preload("res://scripts/spa/visitors.gd")
const Conversation=preload("res://scripts/city/conversation_access.gd")
var failures:Array[String]=[]
var report:={}
var checks:=0

func _initialize() -> void:run.call_deferred()

func check(value:bool, description:String) -> void:
	checks+=1
	if not value:
		failures.append(description)
		print("FAIL ",description)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):quit(2);return
	var session:=Session.new();session.name="Session";root.add_child(session)
	session.create_character("街坊寻路","bunny","")
	session.settings.sound=false;session.set_testing_time(14,0)
	for map_id:String in Maps.IDS:
		session.state().map_id=map_id
		change_scene_to_file(Maps.scene(map_id));await scene_changed
		var city:=current_scene
		while city.preparing or not is_instance_valid(city.navigation) or not city.navigation.ready_for_paths:await physics_frame
		var covered:=0;var merchants:=0;var longest:=0.;var worst_grade:=0.
		var assigned:Dictionary={}
		var ordinary:Array[String]=[]
		var entrance:=Sites.entrance(map_id)
		var garden_entry:=Sites.garden_entry(map_id)
		for actor:CharacterBody3D in city.npcs:
			var identity:=map_id+"/"+str(actor.name)
			var at:Vector3=actor.position
			var target:Dictionary=city.targets[str(actor.name)]
			if target.get("kind","")=="shop":
				# A regular customer must still be able to reach the counter from
				# the door, speak to this actual vendor, and open the store.
				var customer:Vector3=at+Vector3(0,0,1.15)
				city.bunny.position=customer
				check(Conversation.can_trade(city,city.bunny,target.shop),identity+" still accepts an ordinary customer inside its store")
				merchants+=1
			if not Visitors.is_ordinary(target):
				assigned[str(actor.name)]=target.get("resident_role",target.kind)
				check(not session.local_baths.clock(map_id).can_depart(city,actor),identity+" keeps the original gameplay role")
				continue
			ordinary.append(str(actor.name))
			var path:=Streets.street(city,at)
			check(not path.is_empty(),identity+" can walk from its actual station to the garden")
			if path.is_empty():continue
			check(path.size()>=3 and path[0].distance_to(at)<.025 and path[-2].distance_to(entrance)<.025 and path[-1].distance_to(garden_entry)<.025,identity+" passes the public porch before joining the first walkable garden tile")
			var distance:=0.;var bypass:=true;var grade:=0.
			for i in range(1,path.size()):
				var step:=path[i]-path[i-1]
				var flat:=Vector2(step.x,step.z).length()
				distance+=step.length()
				if flat>.35:grade=maxf(grade,absf(step.y)/flat)
				if i<path.size()-3 and Sites.within(map_id,path[i],.9):bypass=false
			check(bypass,identity+" stays outside the editable garden until it reaches the entrance")
			worst_grade=maxf(worst_grade,grade)
			longest=maxf(longest,distance)
			covered+=1
		report[map_id]={"residents":city.npcs.size(),"ordinary_ids":ordinary,"on_duty":assigned,"reachable":covered,"shopkeepers":merchants,"longest_walk_m":snappedf(longest,.1),"steepest_sample_rise_per_m":snappedf(worst_grade,.01)}
		print("SPA_RESIDENT_ROSTER ",map_id," ",JSON.stringify(report[map_id]))
		for type_name:String in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
			for player:Node in root.find_children("*",type_name,true,false):player.stop()
		current_scene.queue_free();await process_frame;await process_frame
	session.queue_free();await process_frame;await process_frame
	var audio_drained:=Time.get_ticks_msec()+250
	while Time.get_ticks_msec()<audio_drained:await process_frame
	print("SPA_RESIDENT_ROSTER_RESULT ",JSON.stringify({"checks":checks,"maps":report,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
