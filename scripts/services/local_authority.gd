extends RefCounted
const Animals=preload("res://scripts/characters/animal_catalog.gd")
## All economic and world mutations live behind execute(). Remote authority can
## use the same command / snapshot schema without giving UI write access.
const Stats=preload("res://scripts/services/character_stats.gd")
const Valley=preload("res://scripts/valley/valley_layout.gd")
const DB = preload("res://scripts/services/game_data.gd")
const DAY_SECONDS := 3600.0
const ACTION_SECONDS := 2.0
var state: Dictionary
var job: Dictionary = {}
var facility_positions: Dictionary={}
var facility_kinds: Dictionary={}
var trade_access: Callable
var facility_access: Callable
var dining_access: Callable
var activity_access: Callable
var seen_commands: Dictionary = {}
var revision := 0
var running:=false
var sleeping:=false
var reward_random := RandomNumberGenerator.new()
const RECOVERY_POINT_SECONDS:=30.0

func _init() -> void:
	reward_random.randomize()
	state = {"schema":2,"player_id":"local_bunny","character_name":"兔兔","species":"bunny","map_id":"city","world_id":"peace_island_v1","time":DAY_SECONDS/3,"coins":650,"inventory":{"seed_carrot":3,"seed_lettuce":3,"seed_tomato":2,"seed_pumpkin":2},"equipment":{"head":"","body":"","neck":""},"plots":{},"resources":{},"player_position":[0,.1,9],"revision":0,"food_effect":{},"experience":0,"stamina":100.0,"attributes":Stats.defaults(),"skills":Stats.skill_defaults(),"skill_experience":Stats.skill_xp_defaults()}
	state["spa_sites"] = preload("res://scripts/spa/rules.gd").defaults()
	state["winter_outfits"]={}
	state["clothing_designs"]={}
	state["learned_dances"]=[]
	state["jade_visits"]=preload("res://scripts/jade/play_board.gd").normalize({})
	state["snow_trail"]=preload("res://scripts/icefield/snow_trail.gd").normalize({})
	state["hearth_ready_at"]=0.
	state["land_parcels"]=preload("res://scripts/building/parcels.gd").empty()
	state["build_layout"]=preload("res://scripts/building/layout.gd").empty()
	state["icefield_build_layout"]=preload("res://scripts/building/layout.gd").empty("icefield")
	state["aegean_build_layout"]=preload("res://scripts/building/layout.gd").empty("aegean")
	state["jade_build_layout"]=preload("res://scripts/building/layout.gd").empty("jade")
	for p in DB.plots()+DB.plots("jade"): state.plots[p.id] = empty_plot()
	for r in DB.all_resources(): state.resources[r.id] = {"available":true,"respawn_at":0.0,"generation":0}
	state.stamina_run_elapsed=0.0
	state.stamina_recovery_elapsed=0.0
	state.rest_mode=""
	state.rest_bed=""
	state.skill_rules_version=Stats.PROGRESSION_VERSION
	state.watering_water={}
	for id in preload("res://scripts/city/production_facilities.gd").defaults():
		facility_kinds[id]=preload("res://scripts/city/production_facilities.gd").defaults()[id].kind
func built_station(id: String) -> Dictionary:
	if not id.begins_with("build:"):return {}
	var row:=preload("res://scripts/building/layout.gd").find(preload("res://scripts/building/parcels.gd").layout_for(state,state.map_id),id.trim_prefix("build:"))
	return row if row.get("type","")=="object" and preload("res://scripts/building/catalog.gd").OBJECTS.get(row.get("kind",""),{}).has("facility") else {}
func build_base() -> float:return preload("res://scripts/building/parcels.gd").base_height(state.map_id)
func facility_position(id: String) -> Vector2:
	var row:=built_station(id)
	if not row.is_empty():return Vector2(row.position[0],row.position[1])+preload("res://scripts/building/catalog.gd").rotate_xz(Vector2(0,1.8),row.yaw)
	return facility_positions.get(id,DB.facilities().get(id,Vector2(INF,INF)))
func facility_kind(id: String) -> String:
	if id.begins_with("jade_") and state.map_id!="jade":return ""
	if id.begins_with("build:"):
		return preload("res://scripts/building/catalog.gd").OBJECTS.get(built_station(id).get("kind",""),{}).get("facility","")
	return facility_kinds.get(id,"kitchen" if id=="kitchen" else "")
func near_dining(target: String,chair_id: String="") -> bool:
	if target=="dining":return state.map_id=="city" and near_position(DB.facilities().dining,3.8)
	if not target.begins_with("build:"):return false
	var layout: Dictionary=preload("res://scripts/building/parcels.gd").layout_for(state,state.map_id);var dining=preload("res://scripts/building/dining.gd");var table_id:=target.trim_prefix("build:")
	if chair_id=="" or dining.links(layout).get(chair_id,"")!=table_id:return false
	var chair:=preload("res://scripts/building/layout.gd").find(layout,chair_id);var p: Array=state.player_position
	var local_y:=float(p[1])-build_base()
	if preload("res://scripts/building/storeys.gd").at_height(local_y)!=int(chair.get("storey",0)) or absf(local_y-(.18+preload("res://scripts/building/storeys.gd").elevation(chair)))>1.7:return false
	return near_position(dining.position(chair),3.8) and (not dining_access.is_valid() or dining_access.call(target,chair_id))
func watering_can_id() -> String:
	for id in ["copper_watering_can","watering_can"]:
		if count(id)>0: return id
	return ""
func water_left(id: String="") -> int:
	if id=="": id=watering_can_id()
	return clampi(int(state.get("watering_water",{}).get(id,0)),0,DB.water_capacity(id)) if count(id)>0 else 0
func normalize_production_state() -> void:
	state.clothing_designs=preload("res://scripts/appearance/clothing_designs.gd").normalize(state.get("clothing_designs",{}),state.inventory)
	state.jade_visits=preload("res://scripts/jade/play_board.gd").normalize(state.get("jade_visits",{}))
	state.snow_trail=preload("res://scripts/icefield/snow_trail.gd").normalize(state.get("snow_trail",{}))
	if not state.get("watering_water",{}) is Dictionary: state.watering_water={}
	var clean: Dictionary={}
	for id in ["watering_can","copper_watering_can"]:
		if count(id)>0: clean[id]=water_left(id)
	state.watering_water=clean
	for row in Stats.SKILLS:
		if not state.skill_experience.has(row[0]): state.skill_experience[row[0]]=0
		state.skills[row[0]]=skill_level(row[0])
	for row in Stats.ROWS:
		if not state.attributes.has(row[0]): state.attributes[row[0]]=0.0

func empty_plot() -> Dictionary:
	return {"crop":"","growth":0.0,"water_stage":-1,"weed_stage":-1,"quality":0}
func actor_name() -> String:
	var name_: String=str(state.get("character_name","")).strip_edges()
	return name_ if name_!="" else Animals.display_name(str(state.get("species","bunny")))
func count(id: String) -> int: return int(state.inventory.get(id,0))
func add(id: String, amount: int) -> void:
	state.inventory[id] = maxi(0,count(id)+amount)
	if state.inventory[id]==0: state.inventory.erase(id)
func needs(plot: Dictionary) -> Dictionary:
	if plot.crop=="": return {"water":false,"weed":false,"ready":false}
	var ratio := float(plot.growth)/(float(DB.crop(plot.crop).days)*DAY_SECONDS)
	var stages := DB.care_stages(plot.crop)
	var index := mini(stages.size()-1,int(floor(ratio*stages.size()+.00001)))
	return {"water":ratio<1 and stages[index].get("water",false) and int(plot.water_stage)<index,"weed":ratio<1 and stages[index].get("weed",false) and int(plot.weed_stage)<index,"ready":ratio>=1}
func skill_level(id: String) -> int:
	return int(Stats.skill_progress(int(state.get("skill_experience",{}).get(id,0))).level)
func bonus_sources(kind: String) -> Array:
	var sources: Array=[]
	var base := float(state.get("attributes",{}).get(kind,0))
	if not is_zero_approx(base): sources.append({"name":"基础属性","value":base})
	for id in state.equipment.values():
		var value := float(DB.item(id).get("attributes",{}).get(kind,0))
		if not is_zero_approx(value): sources.append({"name":DB.item(id).name,"value":value})
	var effect: Dictionary=state.get("food_effect",{})
	if not effect.is_empty() and float(effect.get("expires_at",0))>float(state.time):
		var food := DB.item(str(effect.get("item","")))
		var modifiers: Dictionary=food.get("effect",{})
		var value := float(modifiers.get(kind,modifiers.get(Stats.food_key(kind),0)))
		if not is_zero_approx(value): sources.append({"name":food.name,"value":value})
	var skill := Stats.attribute_skill(kind)
	if skill!="": sources.append({"name":Stats.skill_name(skill).replace("技能","等级"),"value":skill_level(skill)*.01})
	return sources
func bonus(kind: String) -> float:
	var value := 0.0
	for source in bonus_sources(kind): value+=float(source.value)
	return value
func crop_lock_reason(id: String) -> String:
	var required := int(DB.crop(id).get("required_level",1))
	return "需要种植 Lv.%d"%required if skill_level("planting")<required else ""
func resource_required(id: String) -> int:
	var item := DB.item(id)
	return maxi(int(item.get("required_level",1)),int(DB.item(str(item.get("tool",""))).get("required_level",1)))
func resource_lock_reason(id: String) -> String:
	var skill := Stats.work_skill("gather",id)
	var required := resource_required(id)
	return "需要%s Lv.%d"%[Stats.skill_name(skill).replace("技能",""),required] if skill_level(skill)<required else ""
func recipe_lock_reason(id: String) -> String:
	var required := int(DB.recipe(id).get("required_level",1))
	var skill:=DB.recipe_skill(id)
	return "需要%s Lv.%d"%[Stats.skill_name(skill).replace("技能",""),required] if skill_level(skill)<required else ""
func critical_chance(skill: String,required: int,minimum: float,maximum: float) -> float:
	return lerpf(minimum,maximum,clampf((skill_level(skill)-required)/10.0,0,1))
func roll_critical(chance: float) -> bool:
	return reward_random.randf()<chance
func crop_yield(plot: Dictionary) -> int:
	var definition := DB.crop(plot.crop)
	var quality := clampi(int(plot.get("quality",0)),0,DB.crop_quality_max(plot.crop))
	return roundi(int(definition.get("yield",3))*(1.0+.5*quality/float(DB.crop_quality_max(plot.crop))))
func multiplier(kind: String) -> float: return maxf(.2,1.0+bonus(kind))
func stamina_max() -> float: return maxf(1,floor(100.0*multiplier("stamina_capacity")))
func tick_stamina(delta: float) -> void:
	if delta<=0: return
	state.stamina=clampf(floor(float(state.stamina)+.000001),0,stamina_max())
	# Legacy remainder stays readable in old saves but never creates running debt.
	state.stamina_run_elapsed=0.0
	# Natural recovery uses real elapsed seconds, including while moving.
	if state.stamina<stamina_max():
		var elapsed: float=float(state.get("stamina_recovery_elapsed",0))+delta*multiplier("stamina_regen")*(2.0 if sleeping else 1.0)
		var points:=int(floor((elapsed+.0000001)/RECOVERY_POINT_SECONDS))
		state.stamina=minf(stamina_max(),state.stamina+points)
		state.stamina_recovery_elapsed=maxf(0,elapsed-points*RECOVERY_POINT_SECONDS) if state.stamina<stamina_max() else 0.0
	else: state.stamina_recovery_elapsed=0.0
func reserve_work_stamina(cost: int=1) -> bool:
	if state.stamina<cost: return false
	state.stamina-=cost
	return true
func reserved_work_stamina(work: Dictionary) -> int:
	return int(work.get("stamina_cost",1)) if work.get("stamina_reserved",false) else 0
func refund_work_stamina(work: Dictionary) -> void:
	state.stamina=minf(stamina_max(),float(state.stamina)+reserved_work_stamina(work))
func rejected_work(work: Dictionary,message: String) -> Dictionary:
	refund_work_stamina(work)
	return {"type":"rejected","message":message}
func action_duration(verb: String,item: String="") -> float:
	var kind: String=verb if verb in ["water","plant","weed","harvest"] else ({"cedar":"wood","nephrite":"stone","silver_ore":"mining","limestone":"stone","copper":"mining","branch":"wood","orange":"harvest","apple":"harvest","birch":"wood","iron":"mining","sandstone":"stone"}.get(item,"") if verb=="gather" else "")
	return (7. if Stats.work_tier(item)==3 else 5.0 if item in ["birch","iron","sandstone"] else ACTION_SECONDS)/multiplier(kind)
func fail(message: String) -> Dictionary: return {"ok":false,"message":message,"revision":revision}
func execute(command: Dictionary) -> Dictionary:
	var token: String = command.get("id","")
	if token!="" and seen_commands.has(token): return seen_commands[token].duplicate(true)
	if int(command.get("protocol",1))!=1 or command.get("player_id",state.player_id)!=state.player_id: return fail("会话协议或角色身份不匹配。")
	var result := _apply(command)
	if result.ok:
		revision += 1
		state.revision = revision
		result.revision = revision
		if token!="": seen_commands[token] = result.duplicate(true)
		if seen_commands.size()>512: seen_commands.erase(seen_commands.keys()[0])
	return result
func _apply(c: Dictionary) -> Dictionary:
	var verb: String = c.get("verb","")
	var item: String = c.get("item","")
	var map_id: String=state.get("map_id","city")
	if verb=="learn_dance":return preload("res://scripts/jade/dance_lessons.gd").learn(self,c.get("dance"))
	if verb=="jade_visit":return preload("res://scripts/jade/play_board.gd").finish(self,c)
	if verb=="make_furniture":return preload("res://scripts/building/warehouse.gd").make(self,c)
	if verb=="buy_land":
		var land=preload("res://scripts/building/parcels.gd");var parcel: Variant=c.get("parcel_id","")
		if not parcel is String or map_id!=land.map_for(parcel) or not land.at_sign(Vector3(state.player_position[0],state.player_position[1],state.player_position[2]),parcel):return fail("请先走到想购买的地皮立板旁边。")
		if not job.is_empty() or state.get("rest_mode","")!="":return fail("请先结束当前互动。")
		if not land.owner(state,parcel).is_empty():return fail("这块地皮已经被购买了。")
		if state.coins<land.PRICE:return fail("购买地皮需要100贝壳币，当前余额不足。")
		state.coins-=land.PRICE
		state.land_parcels.plots[parcel]={"owner_id":state.player_id,"purchased_at":int(floor(state.time)),"revision":0}
		return {"ok":true,"message":"已购入"+land.title(parcel)+"，可以开始建造啦。","parcel_id":parcel}
	if verb=="travel":
		if not job.is_empty() or state.get("rest_mode","")!="": return fail("先完成手上的事情，再坐船吧。")
		var destination: String=c.get("destination","")
		var routes=preload("res://scripts/services/map_routes.gd")
		var p: Array=state.player_position
		if not routes.allowed(map_id,destination) or routes.boarding_distance(map_id,Vector3(p[0],p[1],p[2]))>3.6: return fail("请来到码头，再和小船一起出发。")
		var fare:=10 if map_id=="city" else 0
		if state.coins<fare: return fail("船票需要 10 贝壳币。")
		state.coins-=fare;state.map_id=destination;state.player_position=routes.arrival(destination)
		return {"ok":true,"message":"出发，前往"+routes.title(destination)+"。"}
	if map_id not in ["city","jade"] and verb in ["plant","water","weed","harvest","refill"]:return fail("这件事要回海岛城才能做哦。")
	if map_id=="valley" and verb in ["craft","eat","rest"]:return fail("这件事要回海岛城才能做哦。")
	if map_id=="icefield" and verb in ["craft","eat"] and not str(c.get("target","")).begins_with("build:"):return fail("请找岛上可使用的料理台或餐桌。")
	if map_id not in ["city","icefield","jade","aegean"] and verb in ["buy","sell"]:return fail("请来到有商店的镇上。")
	var definition := DB.item(item)
	var quantity := int(c.get("quantity",1))
	if verb in ["buy","sell"]:
		var shop: String=c.get("shop","")
		if not DB.shops(map_id).has(shop) or not near_position(DB.shops(map_id)[shop],4.8): return fail("请先来到对应商店，再进行交易。")
		if trade_access.is_valid() and not trade_access.call(shop):return fail("请走进店里，来到商人面前再交易。")
		if quantity<1 or quantity>99 or definition.is_empty(): return fail("物品或数量不正确。")
		if not job.is_empty(): return fail("先完成手上的事情吧。")
		if verb=="buy":
			if definition.get("shop_map",map_id)!=map_id:return fail("请到玉京城的店铺购买。" if definition.shop_map=="jade" else "请到蓝穹海城购买。" if definition.shop_map=="aegean" else "这件冬装在绒雪裁缝店出售。")
			if not DB.sold_here(definition,shop,map_id): return fail("这家店没有这件物品。")
			if definition.kind=="clothing":
				if DB.Clothes.stock(definition.style).item!=item:return fail("店里按款式出售，配色可以到试衣镜调整。")
				if DB.Clothes.shop_garment(definition.style,state.inventory)!=item:return fail("这款衣服已经拥有啦。")
			if definition.kind in ["tool","clothing"] and (count(item)>0 or quantity!=1): return fail("这件已经拥有啦。")
			var cost := int(definition.price)*quantity
			if state.coins<cost: return fail("贝壳币还不够。")
			state.coins -= cost
			add(item,quantity)
			return {"ok":true,"message":"买到了 %s × %d"%[DB.Clothes.stock(definition.style).name if definition.kind=="clothing" else definition.name,quantity]}
		if c.get("shop","")!="farm" or int(definition.get("sell",0))<=0 or count(item)<quantity: return fail("这件物品暂时不能卖出。")
		add(item,-quantity)
		state.coins += int(definition.sell)*quantity
		return {"ok":true,"message":"卖出 %s，获得 %d 贝壳币。"%[definition.name,int(definition.sell)*quantity]}
	if verb=="dress_resident":
		if map_id!="icefield" or not near_position(DB.shops(map_id).clothes,4.8) or (trade_access.is_valid() and not trade_access.call("clothes")):return fail("请到绒雪裁缝店找绒绒搭配。")
		var resident:=str(c.get("target",""))
		if not preload("res://scripts/icefield/winter_neighbors.gd").DIALOGUE.has(resident):return fail("请选择雪镇居民。")
		var changed: Variant=c.get("outfit")
		if not changed is Dictionary or changed.size()>3 or not job.is_empty():return fail("这套搭配暂时不能使用。")
		var outfits: Dictionary=state.get("winter_outfits",{})
		for slot in changed:
			var id:=str(changed[slot])
			if slot not in ["head","neck","body"] or DB.item(id).get("slot","")!=slot or count(id)<1:return fail("请先买下要让居民穿上的服装。")
		if changed.is_empty():outfits.erase(resident)
		else:outfits[resident]=outfits.get(resident,{}).merged(changed,true)
		state.winter_outfits=outfits
		return {"ok":true,"message":"居民的搭配已保存。"}
	if verb=="tailor":
		if not job.is_empty() or state.get("rest_mode","")!="":return fail("先结束手上的事情吧。")
		if not activity_access.is_valid() or not activity_access.call(str(c.get("target","")),"tailor"):return fail("请走到裁缝试衣架旁边。")
		if definition.get("kind","")!="clothing" or count(item)<1:return fail("带一件自己的衣服来试染吧。")
		if c.get("restore",false)==true:
			state.clothing_designs.erase(item)
			return {"ok":true,"message":"%s恢复原样啦。"%definition.name}
		var design: Dictionary=preload("res://scripts/appearance/clothing_designs.gd").validate(c.get("design"))
		if design.is_empty():return fail("请选好可用的纹样和颜色。")
		state.clothing_designs[item]=design
		return {"ok":true,"message":"%s染好啦。"%definition.name}
	if verb=="equip":
		var slot: String = c.get("slot","")
		if slot not in ["head","body","neck"]: return fail("装饰位置不正确。")
		if item!="" and (count(item)<1 or definition.get("slot","")!=slot): return fail("背包中没有这件装饰。")
		state.equipment[slot] = item
		return {"ok":true,"message":"换好啦。"}
	if verb=="cancel":
		refund_work_stamina(job)
		job.clear()
		return {"ok":true,"message":"动作已取消，物品没有消耗。"}
	if verb=="wake":
		state.rest_mode="";state.rest_bed="";sleeping=false
		return {"ok":true,"message":""}
	if verb=="rest":
		var bed_id:=str(c.get("target",""))
		if (map_id=="aegean" and bed_id in ["aegean:inn:bed","aegean:guest:bed"]) or (map_id=="jade" and bed_id.begins_with("jade:")) or (map_id=="icefield" and bed_id in preload("res://scripts/icefield/snow_trail.gd").LODGE_BEDS):
			if not job.is_empty() or not preload("res://scripts/icefield/winter_activities.gd").reachable(self,bed_id,"bed"):return fail("请来到旅舍里，走近一张床。")
			state.rest_mode="sleep";state.rest_bed=bed_id;sleeping=true;running=false
			return {"ok":true,"message":""}
		var point: Vector2=DB.facilities().home_bed if bed_id=="home_bed" and map_id=="city" else Vector2(INF,INF)
		var yaw:=0.;var bed_height:=.18;var bed_story:=-1
		if bed_id.begins_with("build:"):
			var row:=preload("res://scripts/building/layout.gd").find(preload("res://scripts/building/parcels.gd").layout_for(state,state.map_id),bed_id.trim_prefix("build:"))
			if row.get("type","")=="object" and preload("res://scripts/building/catalog.gd").OBJECTS[row.kind].get("bed",false):point=Vector2(row.position[0],row.position[1]);yaw=float(row.yaw);bed_height=preload("res://scripts/building/storeys.gd").elevation(row)+.18+build_base();bed_story=int(row.get("storey",0))
		var player: Array=state.player_position;var local: Vector2=(Vector2(player[0],player[2])-point).rotated(deg_to_rad(yaw))
		if not point.is_finite() or (bed_story>=0 and preload("res://scripts/building/storeys.gd").at_height(float(player[1])-build_base())!=bed_story) or absf(float(player[1])-bed_height)>1.7 or not job.is_empty() or preload("res://scripts/city/furniture_access.gd").bed_distance(local)>2.0:return fail("先来到床边，再好好睡一觉吧。")
		state.rest_mode="sleep";state.rest_bed=bed_id;sleeping=true;running=false
		return {"ok":true,"message":""}
	if state.get("rest_mode","")=="sleep": return fail("先起床，伸个懒腰吧。")
	if not job.is_empty(): return fail("%s一次只能认真做一件事情。"%actor_name())
	var target: String = c.get("target","")
	if verb in ["stamp","claim_trail"] or preload("res://scripts/icefield/winter_activities.gd").JOBS.has(verb):return preload("res://scripts/icefield/winter_activities.gd").begin(self,verb,target)
	if verb=="craft":
		if not target.begins_with("build:") and target.begins_with("jade_")!=(map_id=="jade"):return fail("请走到当前地图的工作台前。")
		var recipe_id: String=c.get("recipe","")
		var recipe:=DB.recipe(recipe_id)
		if recipe.is_empty() or facility_kind(target)!=recipe.station or not near_position(facility_position(target),3.8): return fail("请来到对应的料理台或工坊工作台。")
		var built:=built_station(target)
		if not built.is_empty() and (preload("res://scripts/building/storeys.gd").at_height(float(state.player_position[1])-build_base())!=int(built.get("storey",0)) or absf(float(state.player_position[1])-(preload("res://scripts/building/storeys.gd").elevation(built)+.18+build_base()))>1.25 or (facility_access.is_valid() and not facility_access.call(target))):return fail("请来到料理台前，留出操作空间。")
		if DB.item(recipe.output).kind in ["tool","clothing"] and count(recipe.output)>0: return fail("已经有这件成品了。")
		var locked := recipe_lock_reason(recipe_id)
		if locked!="": return fail(locked)
		for ingredient in recipe.ingredients:
			if count(ingredient)<int(recipe.ingredients[ingredient]): return fail("还缺少%s。"%DB.item(ingredient).name)
		if not reserve_work_stamina(): return fail("%s耐力不够啦，歇一会儿再做吧。"%actor_name())
		job={"verb":verb,"target":target,"recipe":recipe_id,"item":recipe.output,"elapsed":0.0,"duration":float(recipe.seconds)/multiplier(DB.recipe_speed(recipe_id)),"station":recipe.station}
		job.stamina_reserved=true
		return {"ok":true,"message":"正在%s%s，完成后才会使用材料。"%["制造" if recipe.station=="workshop" else "烹饪",recipe.name]}
	if verb=="refill":
		if not target.begins_with("build:") and (target=="jade_well")!=(map_id=="jade"):return fail("请靠近本地的水井。")
		var can:=watering_can_id()
		if facility_kind(target)!="well" or not near_position(facility_position(target),3.0): return fail("请来到菜园水井旁打水。")
		if target.begins_with("build:") and facility_access.is_valid() and not facility_access.call(target):return fail("请走到这口井旁的打水位置。")
		if can=="": return fail("需要先拥有一把水壶，木水壶可以在工具店购买。")
		if water_left(can)>=DB.water_capacity(can): return fail("水壶已经装满啦。")
		job={"verb":verb,"target":target,"item":can,"elapsed":0.0,"duration":2.0}
		return {"ok":true,"message":"正在打水，2秒后装满水壶。"}
	if verb=="snack":
		if definition.get("edible",{}).is_empty() or count(item)<1: return fail("口袋里没有这份路粮。")
		if state.stamina>=stamina_max(): return fail("耐力已满，留着一会儿吃吧。")
		job={"verb":verb,"target":"","item":item,"elapsed":0.0,"duration":float(definition.edible.seconds)}
		return {"ok":true,"message":""}
	if verb=="eat":
		if not near_dining(target,str(c.get("seat",""))): return fail("请来到有可用餐椅的餐桌旁。")
		if definition.get("kind","")!="food" or count(item)<1: return fail("背包里没有这份料理。")
		if definition.get("effect",{}).is_empty() and int(definition.get("stamina_restore",0))>0 and state.stamina>=stamina_max(): return fail("耐力已满，留着一会儿吃吧。")
		job={"verb":verb,"target":target,"item":item,"elapsed":0.0,"duration":6.0}
		if target!="dining":job.seat=str(c.get("seat",""))
		return {"ok":true,"message":"坐下来，慢慢享用%s。"%definition.name}
	if verb=="gather":
		var source: Dictionary = {}
		for r in DB.all_resources():
			if r.id==target: source=r; break
		if source.is_empty() or source.get("map","city")!=map_id or not near_position(Vector2(source.x,source.z),3.5) or not state.resources[target].available: return fail("这里已经采集过了，过会儿再来吧。")
		var resource_item := DB.item(source.item)
		if count(resource_item.get("tool",""))<1 and resource_item.has("tool"): return fail(("需要%s，请到工坊制造。" if resource_item.get("tier",1)==3 else "需要%s，工具店可以买到。")%DB.item(resource_item.tool).name)
		var locked := resource_lock_reason(source.item)
		if locked!="": return fail(locked)
		var cost:=Stats.work_tier(source.item)
		if not reserve_work_stamina(cost): return fail("耐力不足，需要 %d 点。"%cost)
		job={"verb":verb,"target":target,"item":source.item,"elapsed":0.0,"duration":action_duration(verb,source.item)}
		job.stamina_reserved=true
		job.stamina_cost=cost
		return {"ok":true,"message":"正在采集…"}
	if not state.plots.has(target): return fail("这块土地不属于菜园。")
	var position_:=Vector2(INF,INF)
	for plot in DB.plots(map_id):
		if plot.id==target: position_=Vector2(plot.x,plot.z); break
	if not near_position(position_,3.5): return fail("请靠近这块菜地。")
	var p: Dictionary = state.plots[target]
	var need := needs(p)
	var crop_id: String=definition.get("crop","") if verb=="plant" else str(p.crop)
	if crop_id!="":
		var locked := crop_lock_reason(crop_id)
		if locked!="": return fail(locked)
	match verb:
		"plant":
			if p.crop!="" or definition.get("kind","")!="seed" or count(item)<1: return fail("需要空地和背包里的种子。")
		"water":
			if p.crop=="" or not need.water: return fail("这株作物现在不缺水。")
			if watering_can_id()=="": return fail("需要水壶，木水壶可以在工具店购买。")
			if water_left()<1: return fail("水壶没水啦，先到菜园水井打水。")
		"weed":
			if p.crop=="" or not need.weed: return fail("这里现在没有杂草。")
			if count("herbicide")<1: return fail("需要除草剂，种子商店可以买到。")
		"harvest":
			if not need.ready: return fail("作物还没成熟，先照料它吧。")
		_: return fail("暂时不支持这个动作。")
	if not reserve_work_stamina(): return fail("%s耐力不够啦，歇一会儿再照料吧。"%actor_name())
	job={"verb":verb,"target":target,"item":item,"elapsed":0.0,"duration":action_duration(verb,item),"stamina_reserved":true}
	if verb=="water": job.can=watering_can_id()
	return {"ok":true,"message":"%s开始认真干活了。"%actor_name()}

func tick(delta: float) -> Array:
	var events: Array = []
	if delta<=0: return events
	tick_stamina(delta)
	state.time += delta
	if not state.food_effect.is_empty() and float(state.food_effect.expires_at)<=float(state.time):
		state.food_effect={}
		state.stamina=minf(state.stamina,stamina_max())
		events.append({"type":"effect_expired","message":"这一餐的美味记忆结束啦。"})
	for id in state.plots:
		var p: Dictionary = state.plots[id]
		if p.crop=="": continue
		# Stop precisely at the next care threshold, even after a long save interval.
		var remaining := delta
		while remaining>.00001:
			var need := needs(p)
			if need.water or need.weed or need.ready: break
			var total := float(DB.crop(p.crop).days)*DAY_SECONDS
			var stages := DB.care_stages(p.crop).size()
			var gate := minf(total,(floor(float(p.growth)/total*stages+.00001)+1)*total/stages)
			var advance := minf(remaining,maxf(0,gate-float(p.growth)))
			if advance<.00001: break
			p.growth += advance
			remaining -= advance
	for id in state.resources:
		var r: Dictionary = state.resources[id]
		if not r.available and state.time>=r.respawn_at:
			r.available=true
			r.generation+=1
			events.append({"type":"respawn","target":id})
	if not job.is_empty():
		job.elapsed += delta
		if job.elapsed>=job.duration:
			var done := job.duplicate(true)
			job.clear()
			events.append(complete(done))
	return events

func complete(j: Dictionary) -> Dictionary:
	var target: String = j.target
	var message := ""
	var amount := 0
	var critical := false
	var quality_gain := false
	var quality := 0
	if preload("res://scripts/icefield/winter_activities.gd").JOBS.has(j.verb):return preload("res://scripts/icefield/winter_activities.gd").complete(self,j)
	if j.verb=="craft":
		var recipe:=DB.recipe(j.recipe)
		if recipe.is_empty() or facility_kind(target)!=recipe.get("station","") or not near_position(facility_position(target),3.8): return rejected_work(j,"离开了工作台，材料没有消耗。")
		if recipe_lock_reason(j.recipe)!="": return rejected_work(j,"配方等级条件发生变化。")
		if DB.item(recipe.output).kind in ["tool","clothing"] and count(recipe.output)>0: return rejected_work(j,"已经拥有这件成品，材料没有消耗。")
		for ingredient in recipe.ingredients:
			if count(ingredient)<int(recipe.ingredients[ingredient]): return rejected_work(j,"材料不足，制作已取消。")
		for ingredient in recipe.ingredients: add(ingredient,-int(recipe.ingredients[ingredient]))
		add(recipe.output,1)
		amount=1
		message="做好了 %s × 1"%recipe.name
	elif j.verb=="refill":
		if facility_kind(target)!="well" or not near_position(facility_position(target),3.0) or count(j.item)<1: return rejected_work(j,"离开了水井，打水已取消。")
		state.watering_water[j.item]=DB.water_capacity(j.item)
		message="%s装满啦，可以浇水%d次。"%[DB.item(j.item).name,water_left(j.item)]
	elif j.verb=="snack":
		var edible: Dictionary=DB.item(j.item).get("edible",{})
		if edible.is_empty() or count(j.item)<1: return rejected_work(j,"这份点心已经不在口袋里了。")
		add(j.item,-1)
		var before := float(state.stamina)
		state.stamina=minf(stamina_max(),before+int(edible.stamina))
		message="吃了%s，耐力 +%d"%[DB.item(j.item).name,int(state.stamina-before)]
	elif j.verb=="eat":
		if not near_dining(target,str(j.get("seat",""))) or count(j.item)<1: return rejected_work(j,"用餐已取消，食物没有消耗。")
		add(j.item,-1)
		var food:=DB.item(j.item)
		if not food.get("effect",{}).is_empty(): state.food_effect={"item":j.item,"expires_at":float(state.time)+DAY_SECONDS}
		state.stamina=minf(state.stamina,stamina_max())
		if int(food.get("stamina_restore",0))>0: state.stamina=minf(stamina_max(),state.stamina+int(food.stamina_restore))
		message="吃饱啦！%s"%DB.effect_summary(j.item)
	elif j.verb=="gather":
		if not state.resources[target].available: return rejected_work(j,"资源已经被采集。")
		state.resources[target].available=false
		state.resources[target].respawn_at=state.time+DB.refresh_delay(target,int(state.resources[target].generation))
		amount=3+int(state.resources[target].generation)%3 if DB.is_tree_fruit(j.item) else int(DB.item(j.item).get("gather_yield",1))
		if not DB.is_tree_fruit(j.item):
			critical=roll_critical(critical_chance(Stats.work_skill("gather",j.item),resource_required(j.item),.05,.25))
			if critical: amount*=2
		add(j.item,amount)
		message="摘到了%d个%s"%[amount,DB.item(j.item).name] if DB.is_tree_fruit(j.item) else ("双倍收获！%s × %d" if critical else "获得 %s × %d")%[DB.item(j.item).name,amount]
	else:
		var p: Dictionary = state.plots[target]
		match j.verb:
			"plant":
				if count(j.item)<1 or p.crop!="": return rejected_work(j,"播种条件发生变化。")
				add(j.item,-1)
				p.crop=DB.item(j.item).crop
				p.quality=0
				message="种下了%s，记得先浇水。"%DB.crop(p.crop).name
			"water":
				var can: String=j.get("can",watering_can_id())
				if water_left(can)<1 or p.crop=="" or not needs(p).water: return rejected_work(j,"水量或作物需求发生变化，浇水已取消。")
				state.watering_water[can]=water_left(can)-1
				p.water_stage=mini(DB.care_stages(p.crop).size()-1,int(floor(float(p.growth)/(float(DB.crop(p.crop).days)*DAY_SECONDS)*DB.care_stages(p.crop).size()+.00001))); message="浇好水啦。"
			"weed":
				if count("herbicide")<1: return rejected_work(j,"除草剂不足。")
				add("herbicide",-1)
				p.weed_stage=mini(DB.care_stages(p.crop).size()-1,int(floor(float(p.growth)/(float(DB.crop(p.crop).days)*DAY_SECONDS)*DB.care_stages(p.crop).size()+.00001)))
				message="杂草清理干净啦。"
			"harvest":
				var crop_id: String = p.crop
				amount=crop_yield(p)
				add(crop_id,amount)
				state.plots[target]=empty_plot()
				message="收获了 %s × %d"%[DB.crop(crop_id).name,amount]
		if j.verb in ["plant","water","weed"]:
			quality_gain=roll_critical(critical_chance("planting",int(DB.crop(p.crop).get("required_level",1)),.10,.50))
			if quality_gain: p.quality=mini(DB.crop_quality_max(p.crop),int(p.get("quality",0))+1)
			quality=int(p.get("quality",0))
			if quality_gain: message="照料得真好！品质 +1"
	var skill: String=Stats.work_skill(j.verb,j.item,DB.recipe(j.get("recipe","")).get("station",""))
	var skill_gain:=0
	var previous_level:=skill_level(skill) if skill!="" else 1
	if skill!="":
		skill_gain=int(DB.recipe(j.recipe).get("skill_experience",1)) if j.verb=="craft" else Stats.work_tier(j.item)
		state.skill_experience[skill]=mini(Stats.skill_start(Stats.MAX_LEVEL),int(state.skill_experience.get(skill,0))+skill_gain)
		state.skills[skill]=Stats.skill_progress(state.skill_experience[skill]).level
		if int(state.skills[skill])>previous_level: message+="\n%s Lv.%d"%[Stats.skill_name(skill),int(state.skills[skill])]
	var earned:=skill_gain
	state.experience+=earned
	revision+=1
	state.revision=revision
	return {"experience":earned,"skill":skill,"skill_experience":skill_gain,"type":"completed","verb":j.verb,"target":target,"message":message,"amount":amount,"critical":critical,"quality_increased":quality_gain,"quality":quality}

func near_position(target: Vector2,radius: float) -> bool:
	var p: Array=state.player_position
	return Vector2(float(p[0]),float(p[2])).distance_to(target)<=radius
