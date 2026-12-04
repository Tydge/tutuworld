extends "res://tests/spa_resident_journey.gd"
## The two real-world approaches with confirmed head-on contacts in build 24.
const DoubleMeeting=preload("res://tests/fixtures/spa_two_residents.gd")
const Meeting=preload("res://tests/fixtures/spa_street_meeting.gd")
func result_name() -> String:return "SPA_STREET_MEETINGS_RESULT"

func watch_island(map_id:String) -> void:
	if map_id not in Meeting.RANGES:return
	session.state().map_id=map_id;session.set_testing_time(14,15)
	var gate:=Sites.outside(map_id);session.state().player_position=[gate.x,gate.y,gate.z]
	change_scene_to_file(Maps.scene(map_id));await scene_changed
	var world:=current_scene
	while world.preparing or not world.navigation.ready_for_paths:await physics_frame
	var clock_=session.local_baths.clock(map_id)
	clock_.rng.seed=719
	if OS.get_cmdline_user_args().has("--ice-side-street") and map_id=="icefield":
		# Recreate a resort where this real resident is next in the least-visited group.
		for citizen:CharacterBody3D in world.npcs:
			clock_.trips[str(citizen.name)]=0 if citizen.name=="SnowCat" else 2
		clock_.next_guest=0.
	world.bunny.run_enabled=true
	var input:=func(direction:Vector3,_tick:int):
		if direction.is_zero_approx():Input.action_release("move_up")
		else:
			world.yaw=atan2(-direction.x,-direction.z);Input.action_press("move_up")
	if OS.get_cmdline_user_args().has("--two-residents"):
		results[map_id]=await DoubleMeeting.new().run(self,world,world.bunny,null,input,Meeting.new())
	else:
		results[map_id]=await Meeting.new().trial(world,world.bunny,null,input,self,OS.get_cmdline_user_args().has("--standing-player"))
