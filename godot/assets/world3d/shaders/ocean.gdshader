shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley;
uniform sampler2D shore_depth : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 map_min=vec2(-500.0);
uniform vec2 map_size=vec2(1000.0);
uniform float sea_state=1.0;
uniform float cloud_cover=.3;
// Top-down naval charts need a readable sea at kilometre scale. The scenic
// camera keeps the approved shallow-water lighting and colour conversion.
uniform float chart_view=0.0;
uniform float hide_deep_seabed=0.0;
varying vec3 world_pos;
float waves(vec2 p,float t) {return (sin(dot(p,vec2(.14,.21))-t*1.35)*.33+sin(dot(p,vec2(-.29,.19))-t*1.85)*.17+sin(dot(p,vec2(.59,.43))+t*2.2)*.055)*sea_state;}
void vertex() {
    world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    vec2 uv=(world_pos.xz-map_min)/map_size;
    float depth=texture(shore_depth,uv).r*80.0;
    VERTEX.y+=waves(world_pos.xz,TIME)*smoothstep(.0,2.0,depth);
}
void fragment() {
    vec2 p=world_pos.xz;
    vec2 uv=(p-map_min)/map_size;
    float depth=texture(shore_depth,uv).r*80.0;
    float outside=step(1.0,max(max(uv.x,uv.y),max(1.0-uv.x,1.0-uv.y)));
    depth=mix(depth,80.0,outside);
    vec3 tint=mix(vec3(.19,.74,.70),vec3(.035,.33,.49),smoothstep(0.0,12.0,depth));
    float n=texture(grain,p*.028+vec2(TIME*.006,-TIME*.004)).r;
    tint*=mix(.92,1.09,n);
    float ripple=waves(p,TIME);
    float texel_metres=max(length(dFdx(p)),length(dFdy(p)));
    float shimmer=pow(1.0-abs(sin(p.x*.63+sin(p.y*.71+TIME)*.8+TIME*.65)),16.0)*pow(1.0-abs(sin(p.y*.61+sin(p.x*.44-TIME*.7))),8.0);
    tint+=shimmer*.18*(1.0-smoothstep(0.0,6.0,depth))*(1.0-smoothstep(.7,3.0,texel_metres));
    float foam=(1.0-smoothstep(.10,.60,abs(depth-.22-ripple*.32)))*step(.005,depth);
    float breaker=pow(max(0.0,sin(depth*1.65+TIME*1.42+n*.70)),14.0)*smoothstep(.2,.8,depth)*(1.0-smoothstep(4.0,8.0,depth));
    breaker*=smoothstep(.24,.65,n)*(.65+sea_state*.18);
    float crest=pow(max(0.0,sin(dot(p,vec2(.14,.21))-TIME*1.35+n*.6)),24.0)*smoothstep(4.0,10.0,depth)*.20*sea_state;
    // The thin periodic crests alias into diagonal hatching once each pixel
    // covers metres of water. Fade them before that scale, not after it.
    float near_detail=1.0-smoothstep(.45,1.5,texel_metres);
    tint=mix(tint,vec3(.92,.99,.96),clamp((foam*.76+breaker*.91+crest)*near_detail,0.0,.92));
    float glitter=pow(max(0.0,sin(p.x*2.8+TIME*1.9)*sin(p.y*3.2-TIME*2.1)),80.0);
    tint+=glitter*.07*near_detail;
    float cloud=smoothstep(.44,.72,texture(grain,p*.005+vec2(TIME*.0007,TIME*.0003)).r);
    vec3 chart_tint=mix(vec3(.065,.40,.56),vec3(.19,.74,.70),1.0-smoothstep(0.0,12.0,depth));
    tint=mix(tint,chart_tint,chart_view*.45);
    ALBEDO=mix(pow(tint,vec3(2.2)),tint,chart_view)*(1.0-cloud*cloud_cover*.14);
    EMISSION=tint*chart_view*.12;
    vec2 derivative=vec2(waves(p+vec2(.15,0),TIME)-waves(p-vec2(.15,0),TIME),waves(p+vec2(0,.15),TIME)-waves(p-vec2(0,.15),TIME))/.30;
    derivative*=near_detail;
    NORMAL=normalize((VIEW_MATRIX*vec4(-derivative.x,1.0,-derivative.y,0.0)).xyz);
    ROUGHNESS=.30;METALLIC=.05;SPECULAR=.025;
    ALPHA=mix(.52,mix(.98,1.0,hide_deep_seabed),smoothstep(0.0,5.0,depth));
}
