shader_type spatial;
render_mode cull_disabled;

uniform sampler2D ribbon_atlas : repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D road_grit : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform int climate=0;
uniform int cutout_count=0;
uniform vec4 cutouts[24];
varying vec2 street_world;
varying float dry_clearance;

void vertex(){
	street_world=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
	dry_clearance=CUSTOM0.x;
}

void fragment(){
	vec3 bary=vec3(UV2,1.-UV2.x-UV2.y);
	float cover_type=bary.x>=bary.y && bary.x>=bary.z ? COLOR.r : (bary.y>=bary.z ? COLOR.g : COLOR.b);
	if (cover_type<.5 || dry_clearance<=.025) discard;
	for (int i=0;i<cutout_count;i++){
		vec2 delta=street_world-cutouts[i].xy;
		if(dot(delta,delta)<cutouts[i].z*cutouts[i].z)discard;
	}
	vec4 ribbon=texture(ribbon_atlas,UV);
	if(ribbon.r<.012)discard;
	float patch=texture(grain,street_world*.036+vec2(.27,.49)).r;
	float coarse=texture(grain,street_world*.011).r;
	float asphalt=dot(texture(road_grit,street_world*.173).rgb,vec3(.23,.67,.10));
	float grit=clamp(.32*coarse+.39*patch+.29*asphalt,0.,1.);
	float edge=smoothstep(.03,.94,ribbon.r+(patch-.5)*.22);
	float tracks=ribbon.g*(1.-.80*ribbon.a)*(.29+.55*patch);
	vec3 paving=mix(vec3(.32,.233,.152),vec3(.483,.345,.228),smoothstep(.22,.65,coarse));
	vec3 shoulder=mix(vec3(.283,.269,.155),vec3(.432,.364,.228),coarse);
	vec3 rubber=vec3(.155,.111,.071);
	float paint=.18;
	if(climate==1){
		paving=mix(vec3(.52,.57,.61),vec3(.81,.84,.87),grit);
		shoulder=mix(vec3(.71,.75,.79),vec3(.87,.89,.91),grit);
		rubber=vec3(.40,.44,.47);
		paint=.055;
	}else if(climate==2){
		paving=mix(vec3(.43,.296,.182),vec3(.71,.52,.33),grit);
		shoulder=mix(vec3(.54,.382,.224),vec3(.78,.61,.396),grit);
		rubber=vec3(.35,.255,.173);
		paint=.10;
	}
	vec3 stone=mix(shoulder,paving,smoothstep(.47,.97,ribbon.r));
	stone=mix(stone,rubber,tracks*(climate==1 ? .45 : .38));
	stone=mix(stone,vec3(.66,.62,.48),paint*ribbon.b*(1.-ribbon.a)*patch);
	ALBEDO=stone;
	ROUGHNESS=.89+.085*grit;
	ALPHA=edge*smoothstep(.025,.19,dry_clearance);
}
