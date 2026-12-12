shader_type spatial;
render_mode diffuse_burley,cull_disabled,specular_schlick_ggx;

varying vec2 sea_pos;
uniform float animation_time = 0.0;
uniform float storm = 0.0;
uniform vec2 moored_tug = vec2(-5.7,-4.7);
uniform vec4 deep_tint : source_color = vec4(0.13,0.45,0.52,1.0);
uniform vec4 shoal_tint : source_color = vec4(0.31,0.66,0.63,1.0);
uniform vec4 crest_tint : source_color = vec4(0.77,0.87,0.83,1.0);

float hash2(vec2 cell) {
    vec3 p=fract(vec3(cell.xyx)*.1031);
    p+=dot(p,p.yzx+26.53);
    return fract((p.x+p.y)*p.z);
}

float swell(vec2 p, float t) {
    return sin(dot(p,vec2(.59,.73))+t*1.05)*.067
         + sin(dot(p,vec2(-1.12,.43))-t*1.23)*.034
         + sin(dot(p,vec2(.26,2.41))+t*1.66+sin(p.x*.72))*.014;
}

void vertex() {
    sea_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
    VERTEX.y+=swell(sea_pos,animation_time)*(0.65+storm*.50);
}

void fragment() {
    vec2 p=sea_pos;
    float t=animation_time;
    float w=swell(p,t), w2=swell(p+vec2(.055,0),t), w3=swell(p+vec2(0,.055),t);
    vec3 surface_normal=normalize(vec3((w-w2)/.055,1.0,(w-w3)/.055));
    NORMAL=normalize((VIEW_MATRIX*vec4(surface_normal,0.0)).xyz);
    float near_wall=smoothstep(-13.0,.5,p.y);
    float caustic=sin(p.x*.84+sin(p.y*1.58+t*.40))*
                   sin(p.y*1.03+sin(p.x*1.32-t*.28));
    float tidal_line=-.24-.24*sin(t*.64+p.x*.34)-w*.75;
    float foam=(1.0-smoothstep(.016,.14,abs(p.y-tidal_line))) * smoothstep(-.8,.8,sin(p.x*1.12+t*.33));
    float quay_shadow=(1.0-smoothstep(0.0,2.7,-p.y))*.16;
    vec2 hull=p-moored_tug;
    hull.x+=hull.y*.12;
    float hull_dist=length(hull/vec2(1.9,4.64));
    float hull_water=(1.0-smoothstep(.015,.095,abs(hull_dist-1.03-.02*sin(t*1.8))))*
                     smoothstep(-.5,.75,sin(hull.y*1.2+hull.x*2.0-t*.8));
    float shadow_hull=(1.0-smoothstep(.93,1.42,hull_dist))*.22;
    vec2 stones=vec2(abs(p.x)-14.55,p.y+5.12);
    float reef=length(vec2(stones.x*.38,(stones.y+stones.x*.67)*1.21));
    float reef_froth=(1.0-smoothstep(.05,.23,abs(reef-.94-w*1.48)))*
                    smoothstep(-.36,.65,sin(p.x*2.94+p.y*4.35+t));
    float crest=smoothstep(.078,.105,w)*smoothstep(-.1,.62,sin(p.x*1.6+p.y*.9-t*.63));
    vec3 color=mix(deep_tint.rgb,shoal_tint.rgb,near_wall*.71+caustic*.06);
    color*=1.0-quay_shadow-shadow_hull;
    color+=shoal_tint.rgb * near_wall * (.06+.09*smoothstep(.7,.96,caustic));
    float ripples=0.0;
    if(storm>.1) {
        vec2 cell=floor(p*1.24);
        float seed=hash2(cell);
        vec2 center=vec2(.25+.50*seed,.22+.52*hash2(cell+7.3));
        float d=length(fract(p*1.24)-center);
        float age=fract(t*.75+seed);
        ripples=(1.0-smoothstep(.007,.037,abs(d-age*.31)))*(1.0-age)*smoothstep(.0,.13,age)*storm;
    }
    ALBEDO=mix(color,crest_tint.rgb,clamp(foam*.66+hull_water*.32+reef_froth*(.23+storm*.12)+crest*(.13+storm*.13)+ripples*.36,0.0,.82));
    ROUGHNESS=mix(.45,.56,storm);
    SPECULAR=.34;
}
