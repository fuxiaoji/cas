shader_type spatial;
render_mode cull_disabled, depth_draw_never;
uniform sampler2D soil: source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform int palette=0;
uniform int cutout_count=0;
uniform vec4 cutouts[24];
varying vec2 metres;
void vertex() {
	metres=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment() {
	for (int i=0; i<cutout_count; i++) {
		if(distance(metres,cutouts[i].xy)<cutouts[i].z) discard;
	}
	vec3 sand=texture(soil,metres/9.6).rgb;
	float grain=dot(sand,vec3(.26,.59,.15));
	vec3 tint=palette==1?vec3(.40,.36,.30):palette==2?vec3(.55,.39,.24):vec3(.37,.28,.17);
	ALBEDO=tint*(.58+.89*grain);
	ROUGHNESS=1.;
	ALPHA=(1.-smoothstep(.34,1.,abs(UV.x)+.28*(grain-.35)))*(.48+.34*grain);
}
