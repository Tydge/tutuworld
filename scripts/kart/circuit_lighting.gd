extends Node3D
## Race and ceremony share the island's clock and palette. Roadside light pools are
## painted into the static road ribbon; the kart uses one shadowless headlamp.
const Courses=preload("res://scripts/kart/courses.gd")
const Palette = preload("res://scripts/city/sky_palette.gd")
const Water = preload("res://scripts/city/water_materials.gd")
const DAY_SECONDS = preload("res://scripts/services/local_authority.gd").DAY_SECONDS
var day := 1.0
var sky_material := ShaderMaterial.new()
var ocean := ShaderMaterial.new()
var lantern: ShaderMaterial
var road: ShaderMaterial
var sun := DirectionalLight3D.new()
var env := Environment.new()
var last_time := -INF

var region:Node
var course: String

func build(id:String="coast") -> void:
	course=id
	sky_material.shader = preload("res://assets/shaders/island_sky.gdshader")
	if course=="icefield":
		sky_material.shader=load(Courses.ICE_ASSETS.sky)
		sky_material.set_shader_parameter("mountain_panorama",load(Courses.ICE_ASSETS.panorama))
	elif course=="aegean":
		sky_material.shader=preload("res://assets/shaders/aegean/sky.gdshader")
	elif course=="jade":
		sky_material.set_shader_parameter("star_focus",3.8)
		sky_material.set_shader_parameter("cloud_detail",1.)
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.sky_material = sky_material
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_density = .00165
	env.fog_sky_affect = .12
	var atmosphere := WorldEnvironment.new()
	atmosphere.environment = env
	add_child(atmosphere)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 42.
	sun.shadow_normal_bias = .6
	add_child(sun)
	ocean.shader = preload("res://assets/shaders/kart_open_sea.gdshader")
	ocean.set_shader_parameter("ripple_normal", Water.NORMALS)
	ocean.set_shader_parameter("flow", Vector2(.015,.008))
	ocean.set_shader_parameter("ripple_strength", .45)
	ocean.set_shader_parameter("coastal_bay", true)
	if course=="aegean":
		ocean.shader=preload("res://assets/shaders/aegean/sea.gdshader")
		ocean.set_shader_parameter("ripples",Water.NORMALS)
	lantern = preload("res://scenes/coastal/lantern.res").surface_get_material(0).duplicate()

func sync(world_time: float) -> void:
	if absf(world_time-last_time) < .4: return
	last_time = world_time
	var t := fposmod(world_time, DAY_SECONDS) / DAY_SECONDS
	var palette := Palette.at_time(t)
	day = palette.day
	if course=="icefield":
		var dusk:=1.-smoothstep(.04,.52,absf(float(palette.height)))
		palette.horizon=Color("192c50").lerp(Color("8bb9d5"),day).lerp(Color("f7a284"),dusk*.86)
		palette.zenith=Color("07172f").lerp(Color("1e699e"),day).lerp(Color("647bb9"),dusk*.55)
		palette.cloud=Color("263950").lerp(Color("eef1ed"),day).lerp(Color("ffc18c"),dusk*.95)
		var sky_positions:=preload("res://scripts/icefield/polar_celestial.gd").at_time(t)
		sky_material.set_shader_parameter("sun_direction",sky_positions.sun_direction)
		sky_material.set_shader_parameter("moon_direction",sky_positions.moon_direction)
		sky_material.set_shader_parameter("solar_visibility",sky_positions.solar)
		env.fog_density=.00055
	elif course=="aegean":
		var angle:=(t-.25)*TAU
		var height:=sin(angle)
		var solar:=Vector3(cos(angle),height*.85,.44*maxf(0.,height)+.045).normalized()
		var evening:=smoothstep(-.12,.02,height)*(1.-smoothstep(.13,.63,height))
		var blue_hour:=1.-smoothstep(.02,.29,absf(height+.14))
		var night:=1.-smoothstep(-.32,-.05,height)
		palette.horizon=Color("a8d5e7").lerp(Color("fbb07e"),evening).lerp(Color("bd9cae"),blue_hour).lerp(Color("363e6b"),night)
		palette.zenith=Color("338fcb").lerp(Color("6b95c3"),evening).lerp(Color("53588f"),blue_hour).lerp(Color("142949"),night)
		palette.sea=Color("126386").lerp(Color("535e78"),evening).lerp(Color("304966"),blue_hour).lerp(Color("152942"),night)
		for material:ShaderMaterial in [sky_material,ocean]:
			material.set_shader_parameter("solar_direction",solar)
			material.set_shader_parameter("evening",evening)
		env.fog_density=.00083
	elif course=="valley":palette.sea=Color("193747").lerp(Color("437e85"),day)
	elif course=="jade":palette.sea=Color("1a3844").lerp(Color("527e77"),day)
	sky_material.set_shader_parameter("zenith_color", palette.zenith)
	sky_material.set_shader_parameter("horizon_color", palette.horizon)
	sky_material.set_shader_parameter("cloud_color", palette.cloud)
	sky_material.set_shader_parameter("daylight", day)
	sky_material.set_shader_parameter("night_amount", palette.night)
	sky_material.set_shader_parameter("drift", fposmod(world_time, 86400.))
	env.ambient_light_color = Color("b6cbea").lerp(Color("f5efde"),day)
	env.ambient_light_energy = lerpf(.72,.78,day)
	env.fog_light_color = palette.horizon
	sun.rotation_degrees = Vector3(-lerpf(38.,maxf(24.,palette.height*67.),day),lerpf(-36.,-80.+t*160.,day),0.)
	sun.light_color = Color("b5ceff").lerp(Color("fff1d9"),day)
	sun.light_energy = lerpf(.52,1.33,day)
	if course=="aegean":
		var solar:Vector3=sky_material.get_shader_parameter("solar_direction")
		# The sea and sky share a real sunset. Once the sun is below the rim,
		# its remaining blue fill no longer projects hard daylight shadows.
		sun.shadow_opacity=smoothstep(-.065,.12,solar.y)
		sun.shadow_enabled=sun.shadow_opacity>.002
		if solar.y>.02:sun.look_at_from_position(solar*150.,Vector3.ZERO)
		sun.light_color=Color("afc4e8").lerp(Color("fff0d9"),day)
		sun.light_energy=lerpf(.45,1.17,day)
	ocean.set_shader_parameter("sea_color",palette.sea)
	ocean.set_shader_parameter("horizon_color",palette.horizon)
	ocean.set_shader_parameter("daylight",day)
	ocean.set_shader_parameter("solar_day",day)
	ocean.set_shader_parameter("sun_direction",sun.global_basis.z)
	var warmth := 1.-smoothstep(.20,.70,day)
	lantern.set_shader_parameter("warmth",warmth)
	if road:
		road.set_shader_parameter("lamps",warmth)
		if course=="icefield":road.set_shader_parameter("daylight",day)
	if region:
		for m in region.daylight_materials:m.set_shader_parameter("daylight",day)
		for m in region.warm_materials:m.set_shader_parameter("warmth",warmth)
		for m in region.lamp_glass:m.emission_energy_multiplier=lerpf(.08,1.2,warmth)

