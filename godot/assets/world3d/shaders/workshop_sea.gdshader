shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D shore_depth : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 map_min;
uniform vec2 map_size;
uniform float sea_state=1.0;
uniform float cloud_cover=0.3;
uniform float chart_view=0.0;
uniform float hide_deep_seabed=1.0;
varying vec2 metres;
void vertex(){metres=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;}
void fragment(){
	vec2 uv=(metres-map_min)/map_size;
	float depth=texture(shore_depth,uv).r;
	// The baked coastal patch joins the open sea over a world-space margin.
	vec2 edge_m=min(uv,vec2(1.0)-uv)*map_size;
	float coast_weight=smoothstep(0.0,105.0,min(edge_m.x,edge_m.y));
	depth=mix(1.0,depth,coast_weight);
	float t=TIME;
	float a=dot(metres,vec2(.105,.055)) + t*1.12;
	float b=dot(metres,vec2(-.036,.135)) - t*.83;
	float fine=texture(grain,metres*vec2(.024,.048)+vec2(-.015,.006)*t).r;
	float broad=texture(grain,metres*.006+vec2(.003,.001)*t).r;
	a+=broad*5.0+sin(dot(metres,vec2(.013,-.017)))*1.8;
	b+=fine*2.0+broad*2.1;
	vec2 gradient=vec2(.13,.065)*cos(a)+vec2(-.055,.14)*cos(b);
	vec3 normal=normalize(vec3(gradient.x,1.0,gradient.y));
	vec3 look=normalize((INV_VIEW_MATRIX*vec4(VIEW,0.0)).xyz);
	float fresnel=pow(1.0-clamp(dot(normal,look),0.0,1.0),2.5);
	vec3 shallows=mix(vec3(.27,.70,.49),vec3(.038,.46,.42),smoothstep(.006,.10,depth));
	vec3 water=mix(shallows,vec3(.019,.153,.237),smoothstep(.052,.35,depth));
	float glint=pow(max(dot(normal,normalize(look+vec3(-.43,.81,.27))),0.0),95.0);
	float shore=1.0-smoothstep(.014,.084,depth);
	float surge=sin(depth*197.-t*1.65+fine*2.0+broad*1.6);
	float foam=shore*smoothstep(.56,.85,surge)*smoothstep(.28,.60,fine);
	float wash=shore*smoothstep(.18,.64,surge)*(1.-smoothstep(.64,.86,surge));
	water=mix(water,vec3(.38,.71,.62),wash*(.20+.18*broad));
	float lip=1.-smoothstep(.005,.018,depth);
	foam=max(foam,lip*(.25+.50*smoothstep(.29,.56,fine)));
	float chop=smoothstep(.88,.99,sin(a+fine*3.5)) * smoothstep(.68,.89,fine)*smoothstep(.47,.72,broad);
	water=mix(water,vec3(.29,.52,.60),.45*fresnel)+vec3(.6,.69,.64)*glint*.14*(1.0-.4*cloud_cover);
	water*=.985+.026*broad+.006*cos(b);
	ALBEDO=mix(water,vec3(.88,.96,.85),clamp(.79*foam+.11*chop*clamp(sea_state,.25,1.5),0.0,1.0));
	ALPHA=mix(.77,.997,smoothstep(.0,.095,depth));
}
