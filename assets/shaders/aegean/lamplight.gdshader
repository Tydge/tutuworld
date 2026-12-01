shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float lit=0.;
instance uniform float brightness=1.;
void fragment(){vec2 p=(UV-vec2(.5,.45))*vec2(2.15,1.65);float fall=max(0.,1.-dot(p,p));ALBEDO=vec3(1.,.48,.13)*fall*fall;ALPHA=lit*fall*.88*brightness;}
