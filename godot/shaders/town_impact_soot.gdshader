shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back;

uniform vec4 centers[4];
uniform int count = 0;
varying vec3 model_point;

float hash21(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7))) * 43758.5453);
}
float grain(vec2 p) {
	vec2 cell=floor(p);
	vec2 u=fract(p);
	u=u*u*(3.0-2.0*u);
	return mix(mix(hash21(cell),hash21(cell+vec2(1,0)),u.x),
		mix(hash21(cell+vec2(0,1)),hash21(cell+vec2(1,1)),u.x),u.y);
}
void vertex() {
	model_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	VERTEX+=NORMAL*.012;
}
void fragment() {
	float opacity=0.0;
	vec3 shade=vec3(.17,.15,.13);
	for (int i=0;i<4;i++) {
		if (i>=count) {break;}
		vec3 d=model_point-centers[i].xyz;
		float r=centers[i].w;
		vec2 grain_uv=d.xz+vec2(.51,.34)*d.y+centers[i].xz*.27;
		float irregular=grain(grain_uv*.95)*.22+grain(grain_uv*2.4)*.095;
		float distance_to_hit=length(vec3(d.x/r,d.y/(r*(d.y<0.0?1.26:.55)),d.z/r));
		float field=distance_to_hit-irregular;
		float outer=1.0-smoothstep(.52,1.06,field);
		float core=1.0-smoothstep(.20,.73,field);
		float grit=grain(grain_uv*15.0);
		float alpha=outer*(.42+.49*core)*(.75+.25*grit);
		if (alpha>opacity) {
			opacity=alpha;
			shade=mix(vec3(.25,.235,.21),vec3(.061,.055,.049),core);
			shade+=vec3(.07,.063,.052)*smoothstep(.64,.92,grit);
		}
	}
	if (opacity<.024) {discard;}
	ALBEDO=shade;
	ALPHA=opacity;
}
