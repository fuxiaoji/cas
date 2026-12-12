shader_type spatial;
render_mode cull_disabled;
varying vec2 shore_pos;
void vertex() {
	shore_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
float grain(vec2 p) {
	vec2 cell=floor(p), f=fract(p); f=f*f*(3.-2.*f);
	vec4 h=fract(sin(vec4(dot(cell,vec2(21.71,57.81)))+vec4(0.,21.71,57.81,79.52))*19143.2);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
void fragment() {
	float gravel=grain(shore_pos*2.4)*.14+grain(shore_pos*.62)*.32+grain(shore_pos*6.)*.10;
	ALBEDO=COLOR.rgb*(.70+gravel);
	ROUGHNESS=.91;
}
