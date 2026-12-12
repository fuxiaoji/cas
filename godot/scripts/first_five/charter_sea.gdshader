shader_type spatial;
render_mode cull_disabled,unshaded;
uniform float tide = 0.0;
uniform float rainfall = 0.0;
uniform vec2 coast_centers[4];
uniform int coast_count = 0;
uniform vec4 water_deep : source_color = vec4(.13,.42,.49,1.);
uniform vec4 water_light : source_color = vec4(.32,.59,.59,1.);
varying vec2 water_pos;

float eddy(vec2 p, float t) {
	return sin(p.x*.42+p.y*.51+t)*.45 + sin(p.x*.62-p.y*.79-t*.73)*.32
		+ sin(p.x*1.46+p.y*.36+sin(p.y*.51+t*.57))*.18;
}
void vertex() {
	water_pos = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment() {
	float wave=eddy(water_pos,tide);
	float basin=.5+.5*sin(water_pos.x*.076+cos(water_pos.y*.082));
	float drift=sin(water_pos.y*3.2+water_pos.x*.54+tide*1.1+sin(water_pos.x*.71));
	float streak=smoothstep(.89,.99,drift)*smoothstep(.32,.88,wave);
	float coast=99.;
	for(int i=0; i<4; i++) {
		if(i>=coast_count)break;
		coast=min(coast,length(water_pos-coast_centers[i]));
	}
	float shallows=(1.-smoothstep(6.8,12.,coast+wave*.34))*.43;
	ALBEDO=mix(water_deep.rgb,water_light.rgb,basin*.31+wave*.085+.11+shallows);
	float rain=sin(water_pos.y*7.+water_pos.x*3.8-tide*6.)+cos(water_pos.x*4.-tide*3.);
	ALBEDO=mix(ALBEDO,vec3(.51,.64,.60),streak*.32+smoothstep(1.92,2.,rain)*.14*rainfall);
}
