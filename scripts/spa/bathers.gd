extends RefCounted
const Models = preload("res://scripts/spa/models.gd")
const Catalog = preload("res://scripts/spa/catalog.gd")

static func set_wet(actor: CharacterBody3D, wet: bool) -> void:
	var towel := actor.get_node_or_null("Visual/Head/SpaTowel")
	if wet == is_instance_valid(towel):
		return
	if wet:
		towel=Models.towel(actor.rig_profile.species_id)
		towel.name="SpaTowel"
		actor.head.add_child(towel)
		hide_outfit(actor)
		if not actor.wardrobe_changed.is_connected(refresh_wet.bind(actor)):
			actor.wardrobe_changed.connect(refresh_wet.bind(actor))
	else:
		towel.get_parent().remove_child(towel)
		towel.queue_free()
		if actor.wardrobe_changed.is_connected(refresh_wet.bind(actor)):
			actor.wardrobe_changed.disconnect(refresh_wet.bind(actor))
		for part:Node3D in actor.find_children("Wardrobe_*","Node3D",true,false):
			if part.has_meta("spa_dry_visibility"):
				part.visible=part.get_meta("spa_dry_visibility")
				part.remove_meta("spa_dry_visibility")

static func refresh_wet(actor:CharacterBody3D) -> void:
	if actor.has_node("Visual/Head/SpaTowel"):
		hide_outfit(actor)

static func hide_outfit(actor:CharacterBody3D) -> void:
	for part:Node3D in actor.find_children("Wardrobe_*","Node3D",true,false):
		if not part.has_meta("spa_dry_visibility"):
			part.set_meta("spa_dry_visibility",part.visible)
		part.hide()

static func start(actor: CharacterBody3D, row: Dictionary, slot: int, transform_: Transform3D) -> void:
	var kind: String=row.kind
	var points := Catalog.slots(kind)
	if slot<0 or slot>=points.size():return
	var seat := transform_*Transform3D(Basis(Vector3.UP,Catalog.slot_yaw(kind,slot)),points[slot])
	if Catalog.ITEMS[kind].group == "pool":
		var water_y := (transform_ * (Vector3.UP * Catalog.surface_height(kind))).y
		actor.sit_in_bath(seat,water_y)
		show_ripples(actor, seat.origin, water_y)
	elif kind in Catalog.SURFACE_SEATS:
		actor.sit_on_surface(seat)
	else:
		actor.sit_on(seat)
	show_activity(actor,kind)

# Navigation and motion snapshots own resident transforms. Only the pose, towel
# and handheld props belong to this presentation layer.
static func present_resident(actor:CharacterBody3D, row:Dictionary, slot:int, transform_:Transform3D) -> void:
	actor.seated = row.kind in Catalog.SURFACE_SEATS or Catalog.ITEMS[row.kind].group=="pool"
	if Catalog.ITEMS[row.kind].group=="pool":
		var seats:=Catalog.slots(row.kind)
		if slot>=0 and slot<seats.size():
			var anchor := transform_ * seats[slot]
			var water_y := (transform_ * (Vector3.UP * Catalog.surface_height(row.kind))).y
			actor.update_bath_depth(anchor.y, water_y)
			show_ripples(actor, anchor, water_y)
	show_activity(actor,row.kind)

static func show_ripples(actor:CharacterBody3D, anchor:Vector3, water_y:float) -> void:
	var ring := actor.get_node_or_null("BathRipples") as MeshInstance3D
	if ring == null:
		ring = Models.bather_ripples()
		actor.add_child(ring)
		ring.top_level = true
	ring.global_position = Vector3(anchor.x, water_y + .009, anchor.z)

static func show_activity(actor:CharacterBody3D, kind:String) -> void:
	var action: String=Catalog.ITEMS[kind].action
	if actor.action!="spa_"+action:actor.play_action("spa_"+action,INF)
	if action in ["drink","tea"] and not actor.right_arm.has_node("SpaDrink"):
		var cup := Models.drink("milk" if action=="drink" else "tea")
		cup.name="SpaDrink"
		actor.right_arm.add_child(cup)
		cup.position=actor.rig_profile.grip_offset

static func end_resident_use(actor:CharacterBody3D) -> void:
	remove_props(actor)
	actor.seated=false
	actor.bath_pose_offset=0.
	if actor.action.begins_with("spa_"):
		actor.action=""
		actor.action_time=0.

static func remove_props(actor:CharacterBody3D) -> void:
	for prop: Node3D in [actor.right_arm.get_node_or_null("SpaDrink"), actor.get_node_or_null("BathRipples")]:
		if prop:
			prop.get_parent().remove_child(prop)
			prop.queue_free()

static func finish(actor: CharacterBody3D, destination:Vector3) -> void:
	remove_props(actor)
	actor.stand_up(destination)
