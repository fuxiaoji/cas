shader_type spatial;
render_mode cull_disabled, depth_draw_never;
#include "res://shaders/plateau_surface_common.gdshaderinc"

float stone_hash(vec2 p){
	vec3 v=fract(p.xyx*vec3(.1031,.11369,.13787));
	v+=dot(v,v.yzx+19.19);
	return fract((v.x+v.y)*v.z);
}
float stone_field(vec2 p){
	vec2 c=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(stone_hash(c),stone_hash(c+vec2(1,0)),f.x),mix(stone_hash(c+vec2(0,1)),stone_hash(c+vec2(1,1)),f.x),f.y);
}

void fragment(){
	if(cutout_at(land_pos))discard;
	float large=texture(grain,land_pos*.0065+vec2(.28,.19)).r;
	float patches=texture(grain,land_pos*.028+vec2(.18,.59)).r;
	float pin=texture(grain,land_pos*.15+vec2(.33,.19)).r;
	float drift=smoothstep(.25,.74,large*.52+patches*.62);
	float sandstone=stone_field(land_pos*.145+vec2(12.4,1.7));
	float scatter=stone_field(land_pos*.73+vec2(4.9,17.2));
	float cluster=smoothstep(.23,.69,.60*sandstone+.40*scatter);
	float downslope=clamp(UV.y,0.,4.4);
	float width=.11+2.62*drift*cluster+.59*scatter;
	float coverage=1.-smoothstep(width*.23,width+.39,downslope);
	float stone=clamp(.16+.58*patches+.33*pin,0.,1.);
	vec3 dark=vec3(.213,.218,.164),light=vec3(.397,.381,.295);
	if(climate==2){
		dark=vec3(.308,.220,.147);light=vec3(.59,.423,.269);
	}else if(climate==1){
		dark=vec3(.284,.318,.328);light=vec3(.617,.655,.666);
	}
	vec3 rock=mix(dark,light,stone);
	float flakes=smoothstep(.38,.65,large*.61+pin*.50);
	if(climate==1){
		rock=mix(rock,vec3(.845,.871,.897),smoothstep(.36,.76,patches+downslope*.14)*.71);
	}else{
		rock=mix(rock,light,flakes*.23);
	}
	ALBEDO=rock;
	ROUGHNESS=.96;
	ALPHA=coverage*(.08+.74*cluster)*(.57+.32*drift+.13*flakes);
}
