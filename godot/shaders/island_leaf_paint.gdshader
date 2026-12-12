shader_type spatial;
render_mode cull_disabled,specular_disabled;
uniform sampler2D grain : filter_linear_mipmap,repeat_enable;
varying vec3 metres;
void vertex(){
	metres=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	vec2 uv=vec2(metres.x+.48*metres.y,metres.z-.74*metres.y);
	float mass=texture(grain,uv*.033).r;
	float leaves=texture(grain,uv*vec2(.30,.43)).r;
	float edge=smoothstep(.48,.59,mass*.37+leaves*.63);
	vec3 pigment=pow(max(COLOR.rgb,vec3(.001)),vec3(2.08));
	if(UV.x>.5){
		float fleck=smoothstep(.50,.68,leaves)*smoothstep(.45,.68,mass);
		pigment*=mix(.78,1.16,edge);
		pigment+=vec3(.098,.092,.026)*fleck;
	}else{
		pigment*=.80+.30*smoothstep(.36,.63,texture(grain,uv*vec2(.36,.042)).r);
	}
	ALBEDO=pigment;ROUGHNESS=1.;
}
void light(){
	float n=dot(NORMAL,LIGHT);
	float tone=.16+.43*smoothstep(-.27,.28,n)+.27*smoothstep(.32,.76,n);
	DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*tone/PI;
}