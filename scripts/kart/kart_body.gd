extends RefCounted
## Fit the baked rider mesh and use a single low-poly caster for each kart.
const G = preload("res://scripts/geometry.gd")
static var shadows := {}

static func fit_shadow(parent: Node3D, species: String, rider_sphere:Mesh) -> void:
	for part in parent.find_children("*","GeometryInstance3D",true,false):
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part is MeshInstance3D and part.mesh is SphereMesh:
			var sphere:SphereMesh=part.mesh
			if sphere.radius==1. and sphere.height==2. and not sphere.is_hemisphere and not sphere.flip_faces:
				var material:Material=part.get_active_material(0)
				part.mesh=rider_sphere
				if material and not part.material_override:part.set_surface_override_material(0,material)
	if not shadows.has(species):
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var block:=BoxMesh.new()
		block.size=Vector3(1.60,.25,2.28)
		G.append_indexed(st,block,0,Transform3D(Basis.IDENTITY,Vector3(0,.45,0)))
		var dome:=SphereMesh.new()
		dome.radius=.5
		dome.height=1.
		dome.radial_segments=10
		dome.rings=4
		G.append_indexed(st,dome,0,Transform3D(Basis.from_scale(Vector3(.88,1.03,.84)),Vector3(0,1.20,-.30)))
		if species=="bunny":
			for sign_ in [-1.,1.]:
				G.append_indexed(st,dome,0,Transform3D(Basis(Vector3.FORWARD,sign_*.13).scaled_local(Vector3(.13,.58,.12)),Vector3(sign_*.23,1.90,-.33)))
		shadows[species]=st.commit()
	var caster:=G.mesh(parent,shadows[species],Vector3.ZERO,null,"KartShadow")
	caster.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

