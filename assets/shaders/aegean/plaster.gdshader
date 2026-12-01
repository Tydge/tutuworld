shader_type spatial;
uniform sampler2D lime_grain:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
varying vec3 wp;
varying vec3 reflected_light;
instance uniform float evening_accents=0.;
instance uniform int landmark_lights=0;
float pool(vec3 point,vec3 normal,vec3 lamp,float range){
	vec3 direction=lamp-point;
	float d=length(direction);
	return pow(max(1.-d/range,0.),2.)*(.24+.76*max(dot(normal,direction/max(d,.05)),0.));
}
float h(vec2 p){return fract(sin(dot(p,vec2(129.7,314.1)))*43259.354);}
float grain(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1.,0.)),f.x),mix(h(i+vec2(0.,1.)),h(i+1.),f.x),f.y);}
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	reflected_light=vec3(0.);
	if(evening_accents>.001){
		if(landmark_lights==1){
			float a=pool(wp,NORMAL,vec3(-11.,29.05,24.9),6.4)+pool(wp,NORMAL,vec3(-28.3,24.9,16.6),7.);
			float b=pool(wp,NORMAL,vec3(-41.5,21.2,8.5),6.4)+pool(wp,NORMAL,vec3(-49.5,19.1,2.6),6.7);
			reflected_light=(a+b)*vec3(.44,.208,.067)*evening_accents;
		}else if(landmark_lights==2){
			// Lamps at the drum's base graze the plaster. A cooler lantern picks out the curved blue roof.
			float a=pool(VERTEX,NORMAL,vec3(2.4,2.80,4.95),11.)+pool(VERTEX,NORMAL,vec3(-3.85,3.55,-2.5),9.);
			float b=pool(VERTEX,NORMAL,vec3(5.85,7.65,.48),11.);
			reflected_light=(a*vec3(.83,.405,.127)+b*vec3(.27,.42,.73))*evening_accents;
		}
	}
}
void fragment(){
	vec2 uv=vec2(wp.x*.73+wp.z*.85,wp.y);
	float chalk=grain(uv*3.6)*.45+grain(uv*13.5)*.31+grain(uv*44.)*.24;
	float fade=1.-smoothstep(12.,37.,length(wp-CAMERA_POSITION_WORLD));
	float light_wall=smoothstep(.29,.74,max(COLOR.r,max(COLOR.g,COLOR.b)));
	float fleck=texture(lime_grain,uv*.34).r;
	ALBEDO=COLOR.rgb*(1.+((chalk-.54)*.12+(fleck-.73)*.47)*fade*light_wall);
	vec3 du=cross(dFdy(VERTEX),NORMAL);vec3 dv=cross(NORMAL,dFdx(VERTEX));
	float det=dot(dFdx(VERTEX),du);float relief=(fleck*.006+chalk*.0015)*fade*light_wall;
	if(abs(det)>.000001){NORMAL=normalize(abs(det)*NORMAL-sign(det)*(dFdx(relief)*du+dFdy(relief)*dv));}
	EMISSION=COLOR.rgb*reflected_light;
	ROUGHNESS=.91;
}
