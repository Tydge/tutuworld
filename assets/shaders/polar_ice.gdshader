shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/polar_ice_surface.gdshaderinc"
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 polar_ice(wp,clamp(dot(NORMAL,VIEW),0.,1.),ALBEDO,NORMAL_MAP,EMISSION,ROUGHNESS,SPECULAR);
 METALLIC=.05;
 NORMAL_MAP_DEPTH=.34;
}
