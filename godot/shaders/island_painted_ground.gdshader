shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D grove_map : filter_linear_mipmap,repeat_disable;
uniform vec4 grove_rect;
uniform bool has_groves=false;
uniform int landscape=0;
// A visual treatment only for the six named fictional coastlines.
uniform int coast=-1;
uniform int cutout_count=0;
uniform vec4 cutouts[24];
varying vec3 point;
varying float incline;

void vertex(){
	point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	incline=1.0-NORMAL.y;
}

void fragment(){
	for(int i=0;i<cutout_count;i++){
		vec2 offset=point.xz-cutouts[i].xy;
		if(dot(offset,offset)<cutouts[i].z*cutouts[i].z) discard;
	}
	vec2 p=point.xz;
	float field=texture(grain,p*.00060+vec2(.21,.42)).r;
	float brush=texture(grain,p*.0034+vec2(.31,.17)).r;
	float island=field*.81+brush*.19;
	float sunpatch=smoothstep(.18,.78,island);
	float band=smoothstep(.48,.68,island);
	float ledge=smoothstep(.09,.28,incline);
	float sand=smoothstep(.13,.77,UV.x+brush*.13);
	float rock=max(smoothstep(.27,.80,UV.y),ledge);
	float woodland=smoothstep(.22,.80,UV2.x);
	vec3 grass=mix(vec3(.105,.271,.114),vec3(.365,.575,.168),sunpatch);
	grass=mix(grass,vec3(.48,.61,.206),band*.52);
	grass=mix(grass,vec3(.050,.204,.128),woodland*.52);
	vec3 stone=mix(vec3(.293,.276,.238),vec3(.427,.378,.307),smoothstep(.23,.77,field));
	vec3 strand=mix(vec3(.57,.306,.153),vec3(.95,.714,.391),.34+.65*sunpatch);
	if(landscape==1){
		grass=mix(vec3(.62,.70,.75),vec3(.88,.89,.845),sunpatch);
		stone=mix(vec3(.29,.366,.422),vec3(.602,.666,.682),band);
		strand=mix(vec3(.48,.478,.415),vec3(.714,.714,.654),sunpatch);
	}else if(landscape==2){
		grass=mix(vec3(.33,.284,.150),vec3(.567,.472,.235),sunpatch);
		stone=mix(vec3(.319,.214,.147),vec3(.549,.393,.225),sunpatch);
		strand=mix(vec3(.63,.48,.30),vec3(.83,.69,.46),sunpatch);
	}
	// Elevation-space seams stay visible on near-vertical banks in the oblique view.
	float bedding=texture(grain,vec2((p.x+p.y)*.017,point.y*.084)+brush*.20).r;
	float seam=smoothstep(.50,.58,bedding);
	stone*=mix(.78,1.13,seam);
	if(landscape==0){
		// Wide ochre shelves and cool undersides read even when the island fits on screen.
		float tuft=texture(grain,p*.049+vec2(.25,.61)).r;
		grass*=.89+.15*smoothstep(.38,.65,tuft+.15*(brush-.5));
		strand=mix(strand,vec3(.78,.50,.263),.17*smoothstep(.48,.70,tuft));
		float courses=fract(point.y*.195+.52*bedding+.24*brush);
		float joint=(1.-smoothstep(.04,.24,courses))*smoothstep(.06,.28,point.y);
		vec3 bluff=mix(vec3(.245,.167,.132),vec3(.56,.393,.227),.27+.60*field+.13*seam);
		bluff=mix(bluff,vec3(.162,.134,.129),joint*(.23+.29*tuft));
		bluff+=vec3(.082,.060,.030)*smoothstep(.74,.98,courses);
		stone=mix(stone,bluff,smoothstep(.09,.33,incline));
		float moss=smoothstep(.40,.66,brush+.12*bedding)*(1.-smoothstep(.39,.88,incline));
		stone=mix(stone,vec3(.207,.361,.115),.55*moss);
	}
	if(coast==1){
		grass=mix(vec3(.37,.20,.079),vec3(.75,.435,.156),sunpatch);
		stone=mix(vec3(.275,.072,.035),vec3(.64,.242,.097),smoothstep(.28,.72,bedding));
		float vein=smoothstep(.74,.89,fract(point.y*.115+brush*.22));
		stone=mix(stone,vec3(.78,.414,.163),vein*.42);
	}else if(coast==2){
		stone=mix(vec3(.18,.255,.39),vec3(.61,.733,.83),seam*.38+sunpatch*.62);
		stone=mix(stone,grass,.62*(1.-smoothstep(.12,.35,incline)));
	}else if(coast==3){
		grass=mix(vec3(.089,.207,.135),vec3(.356,.483,.226),sunpatch);
		stone=mix(vec3(.075,.095,.155),vec3(.263,.306,.357),.52*seam+.48*field);
		strand=mix(vec3(.34,.278,.194),vec3(.75,.622,.451),sunpatch);
	}else if(coast==4){
		grass=mix(vec3(.056,.228,.178),vec3(.244,.524,.301),sunpatch);
		grass=mix(grass,vec3(.54,.517,.134),smoothstep(.57,.76,brush)*.43);
		stone=mix(vec3(.106,.153,.154),vec3(.289,.374,.339),seam);
	}else if(coast==5){
		grass=mix(vec3(.347,.167,.057),vec3(.733,.477,.116),sunpatch);
		grass=mix(grass,vec3(.50,.117,.028),woodland*(.26+brush*.37));
		stone=mix(vec3(.203,.127,.104),vec3(.477,.335,.236),.43*seam+.57*field);
	}
	vec3 ground=mix(mix(grass,stone,rock),strand,sand*(1.-.78*ledge));
	float sky_shadow=smoothstep(.59,.72,texture(grain,p*.0018+vec2(.74+TIME*.00014,.18)).r);
	if(has_groves && landscape==0){
		vec4 bank=texture(grove_map,(p-grove_rect.xy)/grove_rect.zw);
		float mottling=texture(grain,p*.080+vec2(.1,.31)).r;
		float shade=smoothstep(.09,.79,bank.r+(mottling-.5)*.24);
		vec3 undergrowth=coast==5 ? vec3(.218,.067,.027) : vec3(.046,.131,.12);
		ground=mix(ground,undergrowth,shade*.78);
		ground=mix(ground,vec3(.56,.345,.21),bank.a*(.72+.22*mottling)*(1.-ledge));
	}
	ALBEDO=ground*mix(vec3(1.),vec3(.86,.92,.96),sky_shadow*.65);
	// Preserve the broad survey slope; give cliffs a low-poly face at close range.
	vec3 face=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	if(dot(face,NORMAL)<0.)face=-face;
	NORMAL=normalize(mix(NORMAL,face,rock*.72));
	ROUGHNESS=1.;
}
void light(){
	float ndl=max(dot(NORMAL,LIGHT),0.);
	float illumination=.13+.42*smoothstep(.02,.30,ndl)+.39*smoothstep(.34,.66,ndl);
	DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*illumination/PI;
}
