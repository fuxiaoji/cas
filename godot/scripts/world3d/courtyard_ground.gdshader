shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley;
uniform vec2 metres=vec2(24.0,12.0);
uniform float gate_x=0.0;
uniform float variant=0.0;
uniform int climate=0;
uniform vec4 soil:source_color;
uniform vec4 worn:source_color;
uniform vec4 aggregate:source_color;

float noise_seed(vec2 v){
	vec3 p=fract(vec3(v.xyx)*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
float patch(vec2 v) {
	vec2 i=floor(v);vec2 f=fract(v);f=f*f*(3.0-2.0*f);
	return mix(mix(noise_seed(i),noise_seed(i+vec2(1,0)),f.x),mix(noise_seed(i+vec2(0,1)),noise_seed(i+vec2(1)),f.x),f.y);
}
void fragment(){
	vec2 p=UV*metres;
	vec2 xy=p+vec2(variant,variant*.71);
	float tide=patch(xy*.26);
	float grit=patch(xy*5.6);
	float fleck=patch(xy*21.0);
	float edge=min(min(p.x,metres.x-p.x),min(p.y,metres.y-p.y));
	float soft=smoothstep(.02,.63,edge+(patch(xy*1.2)-.5)*.78);
	float gate_line=metres.x*.50+mix(gate_x*.34,gate_x,UV.y);
	float bend=sin(UV.y*3.14159)*(.56+sin(variant)*.52);
	float sidle=abs(p.x-gate_line-bend);
	float walk=1.-smoothstep(.55,1.57,sidle+(grit-.5)*.40);
	float grit_edge=smoothstep(.56,.87,grit)*smoothstep(.40,.63,fleck);
	vec3 color=mix(soil.rgb,aggregate.rgb,.17+.40*tide+.13*grit_edge);
	color=mix(color,worn.rgb,walk*(.76+.19*grit));
	if(climate==1){
		float brush=smoothstep(.68,.86,patch(xy*vec2(2.7,.65)));
		color=mix(color,aggregate.rgb,brush*.18);
	}else if(climate==2){
		float remaining=smoothstep(.39,.70,tide+grit*.16)*(1.-walk*.83);
		color=mix(color,aggregate.rgb,remaining*.65);
	}else{
		color=mix(color,worn.rgb,smoothstep(.67,.83,tide)*.36);
	}
	ALBEDO=color*(.94+.09*fleck);
	ROUGHNESS=.90;
	ALPHA=soft;
}
