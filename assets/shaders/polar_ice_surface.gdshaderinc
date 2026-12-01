uniform float daylight = 1.;
uniform sampler2D reflection_texture : source_color,filter_linear,repeat_disable;
uniform bool reflection_ready=false;
uniform bool skip_clear_ice_cells=false;
uniform mat4 reflection_matrix;
float ice_hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
vec2 ice_rand2(vec2 p){return vec2(ice_hash(p),ice_hash(p+31.7));}
float ice_noise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(ice_hash(i),ice_hash(i+vec2(1,0)),f.x),mix(ice_hash(i+vec2(0,1)),ice_hash(i+vec2(1,1)),f.x),f.y);}
float ice_fracture(vec2 p,float footprint){
 vec2 cell=floor(p),f=fract(p),nearest=vec2(0.),delta=vec2(0.);float md=10.,second=10.;
 for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++){
  vec2 g=vec2(float(i),float(j));vec2 r=g+ice_rand2(cell+g)*.8-f;float d=dot(r,r);
  if(d<md){second=md;md=d;nearest=g;delta=r;}else{second=min(second,d);}
 }
 // Half the radial gap bounds the distance to any cell boundary from below.
 // Untested sites outside this 3x3 neighbourhood are at least one unit away.
 // Restrict the shortcut to close pixels whose AA footprint cannot reach a crack.
 if(skip_clear_ice_cells && footprint<.009 && min(1.,sqrt(second))-sqrt(md)>.14){return .07;}
 float edge=10.;
 for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++){
  vec2 g=nearest+vec2(float(i),float(j));vec2 r=g+ice_rand2(cell+g)*.8-f;
  if(dot(r-delta,r-delta)>.0001)edge=min(edge,dot(.5*(delta+r),normalize(r-delta)));
 }
 return edge;
}
void polar_ice(vec3 wp, float facing, out vec3 albedo, out vec3 normal_map, out vec3 emission, out float roughness, out float specular){
 vec2 p=wp.xz;float n=ice_noise(p*.083),fine=ice_noise(p*7.);
 vec2 bend=vec2(ice_noise(p*.32),ice_noise(p*.32+37.))*.17;
 vec2 fracture_uv=p*.095+bend;
 float edge=ice_fracture(fracture_uv,length(fwidth(fracture_uv)));
 float aa=max(fwidth(skip_clear_ice_cells?min(edge,.07):edge),.0007);
 float crack=1.-smoothstep(.0005,.0025+aa,edge);
 float halo=1.-smoothstep(.002,.018,edge);
 float snow= smoothstep(.68,.85,ice_noise(p*.045+ice_noise(p*.12)))*.85;
 float shore=-21.+7.*sin(p.y*.024)+3.*sin(p.y*.065);
 snow=max(snow,1.-smoothstep(4.,14.,p.x-shore));
 vec3 blue=mix(vec3(.008,.035,.07),vec3(.028,.11,.19),n);
 blue=mix(blue,vec3(.29,.51,.64),halo*.25);
 blue=mix(blue,vec3(.58,.83,.91),crack*.43);
 albedo=mix(blue,vec3(.76,.85,.94),snow);

 roughness=mix(.075+n*.045,.77,snow);
 specular=.68;
 // The lake samples the shared planar reflection in screen space.
 normal_map=normalize(vec3(sin(p.x*.9+sin(p.y*.7))*.016,(fine-.5)*.035,1.))*.5+.5;

 emission=vec3(.13,.34,.43)*halo*.035*daylight;
 if(reflection_ready){
  vec4 clip=reflection_matrix*vec4(wp,1.);
  vec2 uv=clip.xy/clip.w*.5+.5;uv.y=1.-uv.y;
  uv+=vec2(sin(p.x*.27+p.y*.17),sin(p.y*.36))*.00010;
  float border=smoothstep(.0,.004,min(min(uv.x,uv.y),min(1.-uv.x,1.-uv.y)));
  float fresnel=.10+.85*pow(1.-facing,3.);
  float strength=.78*fresnel*(1.-snow)*border*step(0.,clip.w);
  vec3 reflection=texture(reflection_texture,uv).rgb;
  albedo*=1.-strength;specular=mix(.68,.18,strength);
  emission+=reflection*strength;
 }
}
