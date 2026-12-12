shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/plateau_surface_common.gdshaderinc"

void fragment(){
	if(cutout_at(land_pos))discard;
	// Metres along the contour and above sea level. A vertical rock wall
	// retains vertical detail even when its world X or Z coordinate is constant.
	vec2 p=UV;
	float broad=texture(grain,p*vec2(.0018,.0049)+vec2(.21,.51)).r;
	float broken=texture(grain,p*vec2(.013,.027)+vec2(.29,.81)).r;
	float grit=texture(grain,p*vec2(.082,.060)).r;
	float layers=p.y*.22+broad*4.2+broken*.82;
	float groove=1.-smoothstep(.04,.21,abs(fract(layers)-.5));
	float wedge=smoothstep(.15,.64,broken+broad*.19)*groove;
	float column=texture(grain,vec2(p.x*.047+broken*.015,p.y*.0019)).r;
	float joints=smoothstep(.55,.72,column)*smoothstep(.32,.65,broken);
	vec3 dark=vec3(.186,.182,.143);
	vec3 light=vec3(.418,.416,.331);
	if(climate==1){dark=vec3(.181,.206,.220);light=vec3(.51,.544,.56);}
	if(climate==2){dark=vec3(.292,.192,.135);light=vec3(.69,.505,.331);}
	vec3 rock=mix(dark,light,clamp(.14+.72*broad+.31*broken,0.,1.));
	float pale_bed=texture(grain,vec2(p.x*.00076,p.y*.013+broken*.014)).r;
	rock=mix(rock,light,smoothstep(.43,.72,pale_bed)*.33);
	rock*=max(.58,.97+.14*grit-.21*wedge-.13*joints);
	float cap=(1.-smoothstep(.0,.48+1.05*broken,UV2.x))*(.40+.35*grit);
	if(climate==1){rock=mix(rock,vec3(.70,.75,.78),cap);}
	else{rock=mix(rock,light,cap*.48);}
	ALBEDO=rock;
	ROUGHNESS=.96;
}
