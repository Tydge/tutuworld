extends SceneTree
## Walk both ends of the tiered street and every public threshold with the player's real capsule.
const Land=preload("res://scripts/aegean/layout.gd")
const Jade=preload("res://scripts/jade/layout.gd")
const Routes=preload("res://scripts/services/map_routes.gd")
const Templates=preload("res://scripts/building/templates.gd")
var failures:Array[String]=[]
var game:Node3D
var session:Node
func check(ok:bool,message:String) -> void:
	if not ok:failures.append(message);push_error(message)
func _initialize() -> void:run.call_deferred()
func run() -> void:
	if not OS.get_cmdline_user_args().has("--test"):quit(2);return
	var aegean:=0;var jade:=0
	for x in range(-252,416,2):
		for z in range(-242,220,2):
			var p:=Vector3(x,3.,z)
			if Land.can_walk(p):aegean+=4
			if Jade.can_walk(p):jade+=4
	var fraction:=float(aegean)/jade
	check(absf(fraction-.75)<.012,"岛屿可步行投影面积不符合目标")
	check(Routes.allowed("city","aegean") and Routes.allowed("aegean","city"),"轮渡往返")
	for id:String in ["aegean_dome","aegean_vault","aegean_terrace"]:
		var plan:=Templates.player_sample(id);check(not plan.is_empty(),"样板 "+id)
		if plan.is_empty():continue
		for row in plan.elements:
			if row.type=="roof":check(row.form==id,"样板屋顶")
			elif row.type=="wall":check(row.form=="aegean_lime","样板石灰墙")
	session=preload("res://scripts/services/session.gd").new();session.name="Session";root.add_child(session)
	session.create_character("海城游历","bunny","scarf_green");session.state().map_id="aegean";session.state().player_position=Land.arrival();session.settings.background_throttle=false
	change_scene_to_file(Routes.scene("aegean"));await scene_changed;game=current_scene
	while game.preparing or not game.navigation.ready_for_paths:await physics_frame
	check(game.npcs.size()>=26,"居民和商贩")
	var tower:=game.scenery.get_node_or_null("House_chapel/Roof/CampanileAndNave/CrossVaultAndBells") as MeshInstance3D
	check(tower!=null and tower.get_aabb().size.y>9.,"圣堂十字拱、主穹顶和双层钟楼应实例化")
	var spoken := 0
	var gestured := 0
	for i in 22:
		var walk:PackedVector3Array=game.scenery.get_meta("resident_walks")[i]
		check(walk.size()>=6,"居民独立巡游的街巷太短 "+str(i))
		var key:="CalderaCitizen%d"%i;var memory:={};var first:String=game.choose_line(key,session.state(),memory);var second:String=game.choose_line(key,session.state(),memory)
		check(first!=second,"同一居民重复对白 "+key)
		for line in [first,second]:
			spoken+=1
			if not game.dialogue_gesture(key,line).is_empty():gestured+=1
	for id: String in game.MERCHANTS:
		var key := "CalderaSeller_"+id
		var line: String=game.choose_line(key,session.state(),{})
		spoken+=1
		if not game.dialogue_gesture(key,line).is_empty():gestured+=1
	check(gestured*5>=spoken and gestured*4<=spoken,"居民与商贩说出的对白应有 20%–25% 配动作")
	print("AEGEAN_DIALOGUE lines=",spoken," gestured=",gestured)
	var panes:=game.scenery.get_node("House_chapel/TwilightWindows/AmberGlass") as MeshInstance3D
	check(panes!=null and panes.get_aabb().size.x>8. and panes.get_aabb().size.z>6.,"灯窗应按四面开口的真实坐标烘焙")
	var homes:=0
	for room in game.interiors:
		if not room.has_meta("house_id"):continue
		homes+=1;var at:=Vector2(room.position.x,room.position.z+room.floor_size.y*.5+5.)
		await place(at)
		var goal:=Vector2(room.position.x,room.position.z+room.floor_size.y*.5-.90)
		var entered:=await walk_towards(goal,210,.28)
		check(entered and room.contains_position(game.bunny.position),"正门步行受阻 "+str(room.get_meta("house_id")))
	check(homes>=24,"有室内陈设的建筑")
	var climb:=Land.harbour_walk()
	await place(Vector2(climb[0].x,climb[0].z))
	for i in range(1,climb.size()):
		var quay:Vector3=climb[i]
		check(await walk_towards(Vector2(quay.x,quay.z),490,.68),"码头上城通路中断，第 %d 段"%i)
	for i in range(Land.SACRED_WAY.size()-1,-1,-1):
		var plaza:Vector3=Land.SACRED_WAY[i]
		check(await walk_towards(Vector2(plaza.x,plaza.z),490,.72),"从港口上行至圣堂花街，第 %d 段"%i)
	for i in range(1,Land.RIDGE_WALK.size()):
		var east:Vector3=Land.RIDGE_WALK[i]
		check(await walk_towards(Vector2(east.x,east.z),490,.72),"从花街登临观景长廊，第 %d 段"%i)
	for i in range(Land.RIDGE_WALK.size()-2,-1,-1):
		var west:Vector3=Land.RIDGE_WALK[i]
		check(await walk_towards(Vector2(west.x,west.z),490,.72),"从观景长廊下行，第 %d 段"%i)
	for i in range(1,Land.SACRED_WAY.size()):
		var p:Vector3=Land.SACRED_WAY[i]
		check(await walk_towards(Vector2(p.x,p.z),490,.72),"三层圣堂街中断，第 %d 段"%i)
	print("AEGEAN_WORLD area_m2=",aegean," jade_m2=",jade," ratio=",fraction," doors=",homes," residents=",game.npcs.size()," failures=",failures)
	var result:=0 if failures.is_empty() else 1
	game.queue_free();await process_frame;await process_frame;quit(result)
func place(p:Vector2) -> void:
	Input.action_release("move_up");game.bunny.position=Land.point(p)+Vector3.UP*.31;game.bunny.velocity=Vector3.ZERO;game.bunny.reset_physics_interpolation()
	for settle in 15:await physics_frame
func walk_towards(goal:Vector2,max_ticks:int,margin:float) -> bool:
	Input.action_press("move_up")
	for i in max_ticks:
		var here:=Vector2(game.bunny.position.x,game.bunny.position.z);var delta:=goal-here
		if delta.length()<margin:Input.action_release("move_up");return true
		game.yaw=atan2(-delta.x,-delta.y)
		await physics_frame
	Input.action_release("move_up")
	for j in game.bunny.get_slide_collision_count():
		var hit:KinematicCollision3D=game.bunny.get_slide_collision(j)
		print("Walk stopped at ",game.bunny.position," towards ",goal," by ",hit.get_collider().get_path())
	return false
