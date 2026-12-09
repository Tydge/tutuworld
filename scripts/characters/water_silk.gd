extends Node3D
const Clip := preload("res://scripts/characters/sleeve_clip.gd")
const ROWS := Clip.ROWS
const LANES := 7
const G := preload("res://scripts/geometry.gd")
var clip: Clip
var strips: Array[MeshInstance3D] = []
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
static var silk: ShaderMaterial

func setup(species: String) -> void:
	# The baking tool runs on the same rig before these resource files exist.
	var path := "res://assets/dance/sleeves_%s.res"%species
	if not ResourceLoader.exists(path): return
	clip = load(path)
	if silk == null:
		silk = ShaderMaterial.new()
		silk.shader = preload("res://assets/dance/water_silk.gdshader")
	vertices.resize(ROWS*LANES)
	normals.resize(ROWS*LANES)
	for i in 2:
		strips.append(G.mesh(self,ImmediateMesh.new(),Vector3.ZERO,silk,"Silk"))
		strips[i].custom_aabb = AABB(Vector3(-2,-2,-2),Vector3(4,4,4))

func pose(beat: float, left: Vector3, right: Vector3) -> void:
	if clip == null: return
	var frame := fposmod(beat/24.,1.)*Clip.FRAMES
	var mix_ := frame-floorf(frame)
	for side in 2:
		strips[side].position = left if side==0 else right
		var start := (floori(frame)*2+side)*ROWS
		var next := (((floori(frame)+1)%Clip.FRAMES)*2+side)*ROWS
		for j in ROWS:
			var p := clip.centers[start+j].lerp(clip.centers[next+j],mix_)
			var across := clip.widths[start+j].lerp(clip.widths[next+j],mix_)
			var tangent := clip.centers[start+mini(j+1,ROWS-1)]-clip.centers[start+maxi(j-1,0)]
			var face := tangent.cross(across).normalized()
			var u := j/float(ROWS-1)
			for k in LANES:
				var v := 2.*k/(LANES-1.)-1.
				# The gathered cuff opens into broad silk with two shallow lengthwise folds.
				var pleat := cos(PI*(1.65*v+.18*sin(u*6.+beat*PI/6.)))*(.016+.029*u)
				vertices[j*LANES+k]=p+across*v+face*(pleat*(.45+.55*sin(PI*u))+.014*(1.-v*v))
		for j in ROWS:
			for k in LANES:
				var along := vertices[mini(j+1,ROWS-1)*LANES+k]-vertices[maxi(j-1,0)*LANES+k]
				var across := vertices[j*LANES+mini(k+1,LANES-1)]-vertices[j*LANES+maxi(k-1,0)]
				normals[j*LANES+k]=along.cross(across).normalized()
		var mesh := strips[side].mesh as ImmediateMesh
		mesh.clear_surfaces()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for j in range(ROWS-1):
			for k in LANES:
				for offset in 2:
					var ix := (j+offset)*LANES+k
					mesh.surface_set_uv(Vector2(k/float(LANES-1),(j+offset)/float(ROWS-1)))
					mesh.surface_set_normal(normals[ix])
					mesh.surface_add_vertex(vertices[ix])
			if j<ROWS-2:
				mesh.surface_add_vertex(vertices[(j+2)*LANES-1])
				mesh.surface_add_vertex(vertices[(j+1)*LANES])
		mesh.surface_end()
