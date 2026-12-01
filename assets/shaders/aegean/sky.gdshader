shader_type sky;
uniform vec3 zenith_color:source_color=vec3(.15,.57,.9);
uniform vec3 horizon_color:source_color=vec3(.68,.86,.93);
uniform vec3 cloud_color:source_color=vec3(1.,.97,.91);
uniform float daylight=1.;
uniform float night_amount=0.;
uniform float drift=0.;
uniform vec3 solar_direction=vec3(-1.,.1,.02);
uniform float evening=0.;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){vec2 i=floor(p), f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);}
void sky(){
	float h=max(EYEDIR.y,0.);float az=dot(normalize(EYEDIR.xz+vec2(.00001)),normalize(solar_direction.xz+vec2(.00001)));
	vec3 top=mix(zenith_color,vec3(.008,.30,.67),daylight*.45);
	vec3 c=mix(horizon_color,top,pow(clamp(h,0.,1.),.42));
	float sun=max(dot(EYEDIR,solar_direction),0.);
	c+=vec3(1.,.35,.085)*evening*pow(sun,9.)*.82;
	c=mix(c,vec3(1.,.83,.49),smoothstep(.99984,.99991,sun)*smoothstep(-.02,.01,solar_direction.y));
	vec2 cloud_uv=EYEDIR.xz/max(.11,h+.08)*vec2(1.8,5.)+vec2(drift*.001,0.);
	float n=noise2(cloud_uv)*.58+noise2(cloud_uv*2.6)*.29+noise2(cloud_uv*6.1)*.13;
	c=mix(c,mix(cloud_color,vec3(1.,.47,.23),evening*max(az,0.)*.6),smoothstep(.57,.80,n)*smoothstep(.015,.12,h)*(.18+.44*daylight));
	vec2 stars=vec2(atan(EYEDIR.z,EYEDIR.x),asin(clamp(EYEDIR.y,-1.,1.)))*200.;
	float dotstar=1.-smoothstep(.05,.20,length(fract(stars)-vec2(.5)));
	c+=vec3(.72,.8,1.)*step(.989,hash(floor(stars)))*dotstar*night_amount*smoothstep(.02,.20,h)*.68;
	COLOR=c;
}
