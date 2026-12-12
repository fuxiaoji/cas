shader_type spatial;
render_mode cull_disabled;

varying vec3 local_world;
uniform vec3 ground_tint = vec3(.49, .70, .34);
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float rock = 0.0;
uniform float cloud_cover = .3;
uniform int cutout_count = 0;
uniform vec4 cutouts[24];
uniform int survey_layer=0;
uniform int landscape=0;
uniform sampler2D color0 : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D color1 : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D relief0 : hint_normal,repeat_enable,filter_linear_mipmap;
uniform sampler2D relief1 : hint_normal,repeat_enable,filter_linear_mipmap;

void vertex() {
	local_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = local_world.xz;
	for (int i=0; i<cutout_count; i++) {
		vec2 d = p - cutouts[i].xy;
		if (dot(d,d) < cutouts[i].z * cutouts[i].z) discard;
	}
	float broad = texture(grain, p * .009).r;
	float detail = texture(grain, p * .073).r;
	float fine = texture(grain, p * .52).r;
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float near_detail = 1.0 - smoothstep(.35, 2.40, footprint);
	float mid_detail = 1.0 - smoothstep(2.0, 10.0, footprint);
	float cloud = smoothstep(.44, .72, texture(grain, p * .005 + vec2(TIME * .0007, TIME * .0003)).r);
	float stratum = sin(local_world.y * 1.12 + broad * 1.4) * .5 + .5;

	// Retain the native material/height colors; pull back the noisy, saturated
	// look by giving broad variation a lower frequency and fine grain its own LOD.
	vec3 tint = COLOR.rgb;
	float luminance = dot(tint, vec3(.2126, .7152, .0722));
	tint = mix(tint, vec3(luminance), .08);
	tint *= mix(.91, 1.07, broad);
	tint *= mix(1.0, mix(.96, 1.035, detail), mid_detail);
	tint *= mix(1.0, mix(.975, 1.025, fine), near_detail);
	tint *= mix(1.0, mix(.89, 1.07, stratum), rock * .55);
	ALBEDO = pow(max(tint, vec3(.001)), vec3(2.2)) * (1.0 - cloud * cloud_cover * .16);
	ROUGHNESS = mix(.79, .94, broad);
	if (survey_layer!=0) {
		vec2 soil_pos=p;
		if(survey_layer==1) {
			soil_pos+=vec2(sin(p.y*.031+p.x*.009),cos(p.x*.026-p.y*.014))*1.9;
		}
		vec2 uv0 = soil_pos / (survey_layer==2 ? 21.0 : 14.0);
		vec2 uv1 = soil_pos / 16.0 + vec2(.42,.19);
		float sand = smoothstep(.03,.18,COLOR.r - COLOR.g*.92);
		float blend = clamp(sand * .84 + smoothstep(.48,.72,broad) * .34,0.,1.);
		if (landscape==1) blend = .035+.12*smoothstep(.52,.76,broad);
		if (landscape==2) blend = .68+.29*smoothstep(.30,.75,broad);
		if (survey_layer==2) blend = smoothstep(.69,.99,abs(UV.x)+.10*(detail-.5));
		if (survey_layer==3) blend = .16+.15*broad;
		vec2 secondary=mat2(vec2(.78,.63),vec2(-.63,.78))*uv0*.71+vec2(.32,.89);
		float patch=smoothstep(.29,.70,texture(grain,p*.0017+vec2(.33,.67)).r);
		vec3 base=mix(texture(color0,uv0).rgb,texture(color0,secondary).rgb,patch*.74);
		vec3 alt=mix(texture(color1,uv1).rgb,texture(color1,secondary*1.23).rgb,patch*.61);
		vec3 survey = mix(base,alt,blend);
		vec3 normals = mix(texture(relief0,uv0).xyz,texture(relief1,uv1).xyz,blend)*2.-1.;
		float motor_tracks=1.;
		if (survey_layer==2) {
			float lane = abs(fract((UV.x+.99)*2.)-.5);
			motor_tracks -= .17*(1.-smoothstep(.03,.24,lane))*(.45+.55*detail);
			if (landscape==1) survey=mix(vec3(.69,.74,.76),survey,.33+.64*(1.-smoothstep(.09,.30,lane)));
			if (landscape==2) survey=mix(survey,vec3(.47,.33,.19),.45+.2*detail);
			if (landscape==0) {
				vec3 packed=mix(vec3(.285,.205,.13),vec3(.53,.405,.245),.55*broad+.45*detail);
				survey=mix(packed,mix(packed,vec3(.33,.39,.16),.6),smoothstep(.72,1.,abs(UV.x)));
			}
		}
		if (survey_layer==1 && landscape==0) {
			// Use the authored biome colors as the main shapes. The aerial
			// samples provide texture without burying the coast in grey gravel.
			float grain_value=dot(survey,vec3(.23,.65,.12));
			float meadow=smoothstep(.19,.82,patch*.76+broad*.24);
			vec3 greens=mix(vec3(.112,.277,.093),vec3(.24,.415,.11),meadow);
			float treeline=smoothstep(.11,.22,COLOR.g-COLOR.r);
			greens=mix(greens,vec3(.058,.235,.119),treeline*.35);
			vec3 limestone=mix(vec3(.28,.214,.14),vec3(.64,.52,.31),broad);
			float sand_height=1.-smoothstep(3.,10.,local_world.y);
			vec3 beach=mix(vec3(.63,.445,.225),vec3(.88,.72,.435),broad);
			vec3 ground=mix(greens,mix(limestone,beach,sand_height),sand);
			survey=ground*mix(.88,1.12,clamp(grain_value*1.8,0.,1.));
		}
		float relief_strength=.41;
		float macro_light=mix(.87,1.10,broad);
		if (survey_layer==1 && landscape==1) {
			float grain_luma=dot(survey,vec3(.23,.66,.11));
			float frost=smoothstep(.16,.65,grain_luma+.14*broad);
			survey=mix(vec3(.76,.80,.86),vec3(.94,.96,.98),frost);
			relief_strength=.18;
			macro_light=mix(.967,1.025,broad);
		}
		if (survey_layer==1 && landscape==2) {
			float sand_luma=dot(survey,vec3(.25,.65,.10));
			float dune=sin(dot(soil_pos,vec2(.13,.19))+sin(p.x*.047)*1.8)*.5+.5;
			survey=mix(vec3(.42,.29,.166),vec3(.84,.65,.40),clamp(sand_luma*.90+.15*dune,0.,1.));
			relief_strength=.22;
			macro_light=mix(.97,1.025,broad);
		}
		ALBEDO=survey*macro_light*motor_tracks;
		if (survey_layer==4) {
			vec2 tile=p*vec2(.78,1.13);
			tile.x+=mod(floor(tile.y),2.)*.5;
			vec2 seams=min(fract(tile),1.-fract(tile));
			float mortar=1.-smoothstep(.012,.045,min(seams.x,seams.y));
			float step_stone=fract(sin(dot(floor(tile),vec2(7.1,91.7)))*4281.2);
			vec3 concrete=mix(vec3(.38,.345,.295),vec3(.52,.51,.465),.35*step_stone+.5*detail);
			if (landscape==1) concrete=mix(concrete,vec3(.72,.76,.79),.65);
			ALBEDO=concrete*(1.-mortar*.23)*mix(.84,1.1,broad);
		}
		NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(-normals.x,0.,normals.y,0.)).xyz*relief_strength*mid_detail);
		ROUGHNESS=.96;
	}
}
