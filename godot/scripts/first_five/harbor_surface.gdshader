shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;

uniform vec4 paint : source_color = vec4(0.71,0.65,0.56,1.0);
// 0 plaster, 1 timber, 2 pigment-coated metal, 3 glass, 4 fired tile,
// 5 quay and road, 6 cut-stone quay, 7 grass, 8 wet harbor cobbles.
uniform int finish = 0;
uniform float base_roughness = 0.82;
uniform float wetness = 0.0;
varying vec3 pos;
varying vec3 world;
varying vec3 geometric_normal;

float hash2(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031,0.11369,0.13787));
    q += dot(q,q.yzx+19.19);
    return fract((q.x+q.y)*q.z);
}

float noise2(vec2 p) {
    vec2 cell=floor(p), f=fract(p);
    f=f*f*(3.0-2.0*f);
    return mix(mix(hash2(cell),hash2(cell+vec2(1,0)),f.x),
               mix(hash2(cell+vec2(0,1)),hash2(cell+vec2(1,1)),f.x),f.y);
}

void vertex() {
    pos=VERTEX;
    world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    geometric_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

void fragment() {
    vec3 n=abs(geometric_normal);
    vec2 uv=n.y>0.65?pos.xz:(n.z>n.x?pos.xy:pos.zy);
    float fine_fade=1.0-smoothstep(0.035,0.15,max(length(dFdx(uv)),length(dFdy(uv))));
    float grain=(noise2(uv*21.0)-0.5)*fine_fade;
    float broad=noise2(uv*0.82+vec2(2.3,7.7));
    float detail=1.0+0.070*(broad-0.5)+grain*0.065;
    vec3 color=paint.rgb;
    float rough=base_roughness;
    float metal=0.0;
    if (finish==1) {
        float vein=noise2(vec2(uv.x*2.0,uv.y*15.0)+vec2(broad*0.52));
        detail+=0.18*(vein-0.5);
        rough=0.81;
    } else if (finish==2) {
        float salt=smoothstep(0.66,0.88,noise2(uv*6.0)*0.65+broad*0.35)*fine_fade;
        color=mix(color,vec3(0.36,0.26,0.16),salt*0.33);
        metal=0.18;
        rough=0.55;
    } else if (finish==3) {
        float stripe=smoothstep(.78,.89,fract(uv.x*.32+uv.y*.54));
        color=mix(color,vec3(.35,.56,.62),.18+stripe*.20);
        metal=.22;
        rough=.23;
    } else if (finish==4) {
        vec2 tile=floor(vec2(uv.x*2.5,uv.y*3.0));
        float shade=hash2(tile+vec2(9,1))-.5;
        detail+=shade*.13+grain*.07;
        rough=.72;
    } else if(finish==5 || finish==6 || finish==8) {
        vec2 paving_uv=uv;
        vec2 cell=vec2(1.13,.57);
        if(finish==6) {
            paving_uv=n.y>.7?world.xz:vec2(world.x+world.z,world.y);
            cell=vec2(1.42,.4);
        } else if(finish==8) {
            cell=vec2(.77,.40);
        }
        if(finish!=5) {
            vec2 grid=paving_uv/cell;
            grid.x+=mod(floor(grid.y),2.0)*0.5;
            vec2 seam=abs(fract(grid)-.5);
            float joint=smoothstep(.459,.502,max(seam.x,seam.y))*.65;
            color=mix(color, color*vec3(.52,.62,.61),joint);
            detail+=(hash2(floor(grid))-.5)*.26;
        }
        detail+=grain*.18;
        rough=.87;
    } else if(finish==7) {
        color=mix(color*.75,color*1.04,noise2(world.xz*.39)*.7+noise2(world.xz*2.17)*.3);
    }
    float tide_grime=(1.0-smoothstep(-.16,.52,world.y+broad*.12)) * float(finish==6 || finish==1);
    color=mix(color,vec3(.14,.24,.18),tide_grime*.33);
    float wet=wetness * smoothstep(.05,.9,n.y) * smoothstep(.32,.66,noise2(world.xz*.31));
    color*=1.0-wet*.17;
    ROUGHNESS=mix(rough,.36,wet*.70);
    METALLIC=metal;
    ALBEDO=color*detail;
}
