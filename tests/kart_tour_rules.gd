extends SceneTree
const Heat = preload("res://scripts/kart/heat.gd")
const Courses = preload("res://scripts/kart/courses.gd")
const Checkpoint = preload("res://scripts/kart/race_checkpoint.gd")
const STEP := 1.0/60.0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ",label)

func run() -> void:
	var names := {}
	var draws := {}
	for region: String in Courses.IDS:
		var previous := -1
		for cycle in 6:
			var seen := {}
			for pick in 4:
				var layout := Courses.draw(region, draws)
				check(layout != previous and not seen.has(layout), region+" repeats a draw")
				seen[layout] = true
				previous = layout
		for layout in 4:
			var model := Heat.new(region,layout)
			var track := model.track
			check(not names.has(track.title), "Duplicate circuit name "+track.title)
			names[track.title] = true
			var road := load(Courses.road_path(region,layout)) as ArrayMesh
			check(road != null and road.get_aabb().size.x >= track.bounds.size.x, track.title+" road coverage")
			if (layout or region=="aegean") and region != "coast":
				check(not road.get_meta("placements",{}).is_empty(),track.title+" has no visible scenery")
			model.add_driver("player","巡回车手","bunny")
			model.start()
			if region=="aegean":check_caldera_landmark(track,road)
			if layout or region=="aegean":
				for hit in [true,false]:
					var lane := track.pad_lane if hit else -track.pad_lane
					var car := approach(model,track.pad_station,lane)
					model.drive(car,Heat.GAS,STEP)
					check((car.boost_kind=="pad")==hit, track.title+" pad lane "+str(lane))
					for marker in track.marker_stations:
						var axis := track.tangent_at(marker.x)
						car=approach(model,marker.x-2.1,marker.y if hit else 0.)
						car.p=track.at_distance(marker.x)+axis.orthogonal()*(marker.y if hit else 0.)-axis*2.0
						car.s=track.sample(car.p,marker.x).s
						car.heading=axis.angle()
						car.course=car.heading
						for tick in 9:model.drive(car,Heat.GAS,STEP)
						check((car.hit_seq>0)==hit,track.title+" marker bypass "+str(hit))
						check(car.get("marker_impact",false)==hit,track.title+" obstacle feedback "+str(hit))
			var snapshot := model.pack_state()
			var restored := Heat.new()
			restored.unpack_state(snapshot)
			check(restored.track.title==track.title and Checkpoint.valid_state(snapshot),track.title+" route survives a checkpoint")
			snapshot.erase("layout")
			restored.unpack_state(snapshot)
			check(restored.track.layout==0 and Checkpoint.valid_state(snapshot),"Legacy save opens the original route")
			for frame in 15200:
				var player: Dictionary = model.cars.player
				model.tick(STEP, {"player":model.bot_input(player)})
				if model.phase=="results":break
			var times := []
			for car in model.cars.values():
				times.append(snappedf(car.finished,.01))
				check(car.finished>=0 and car.lap==3,track.title+" unfinished "+str([car.slot,car.lap,car.s,car.speed]))
			print("TOUR_FINISH ",track.title," ",snappedf(track.length,.1),"m ",times)
	print("KART_TOUR_RESULT layouts=",names.size()," failures=",failures)
	quit(1 if failures else 0)

func approach(model: RefCounted, s: float, lane: float) -> Dictionary:
	var car: Dictionary = model.cars.player.duplicate(true)
	var before := s - .09
	var axis: Vector2 = model.track.tangent_at(before)
	car.s=before
	car.p=model.track.at_distance(before)+axis.orthogonal()*lane
	# On an offset curve the nearest centreline station can differ slightly at a bend.
	var line: Dictionary = model.track.sample(car.p,before)
	car.s = line.s
	car.heading=axis.angle()
	car.course=car.heading
	car.speed=16.
	return car

func check_caldera_landmark(track:RefCounted,road:ArrayMesh) -> void:
	var expected:String=["chapel","quay_beacon","chapel","flower_arcade"][track.layout]
	var count:=0
	var gardens:=0
	var walls:=0
	for block:Dictionary in road.get_meta("placements").values():
		count+=block.get(expected,[]).size()
		gardens+=block.get("terrace_court",[]).size()
		walls+=block.get("field_wall",[]).size()
	if track.layout in [1,2]:check(gardens>0 and walls>0,track.title+" missing hillside courts and walls")
	if track.layout==3:
		var kit:Resource=load("res://assets/kart/aegean.res")
		var arcade:Mesh=kit.get_meta("models").flower_arcade
		var blossoms:=false
		for i in arcade.get_surface_count():
			var material:=arcade.surface_get_material(i) as StandardMaterial3D
			if material and material.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and material.albedo_texture!=null:
				blossoms=material.albedo_texture.resource_path.ends_with("/bougainvillea.png")
				if blossoms:break
		check(blossoms,"Flower arcade contains the flowering stems from the island")
	check(count>0,track.title+" missing its main landmark")
	check(road.has_meta("terrain_mesh") and road.get_aabb().size.y>10.,track.title+" missing caldera terrain relief")
